# Platform operations

## Day-2 operations

- **Cluster health:** TBD (commands / dashboards you actually used)
- **GPU health:** `nvidia-smi`, `kubectl describe node` (GPU capacity /
  allocatable), DCGM metrics in Grafana
- **GitOps:** sync status, how a change is promoted, how to roll back
- **Common checks:** scheduling failures (`kubectl describe pod`), image
  pulls, resource pressure

## Investigated failure scenario

<!-- Requirement: one real failure or operational scenario you investigated.
     Write it up while it's fresh — symptom, how you found it, root cause,
     fix, what you'd add to prevent or detect it sooner. Do not manufacture
     one; the GPU bring-up almost always produces a genuine one. -->

- **Symptom:** The control plane initialized successfully — the API
  server was healthy at its private address — but every client of the
  cluster endpoint got `connection refused` dialing the endpoint
  (the proxy's public IP, port 6443): `kubectl` run on the control
  plane itself, and the kubelet trying to register the node. The
  cluster existed but nothing could talk to it through its published
  address.
- **Investigation:** Verified the API server directly at the control
  plane's private address (kubeadm's own post-init checks had passed
  against it, and `curl -k https://10.0.0.10:6443/version` answered),
  which cleared the API server and moved suspicion to the proxy hop.
  On the proxy instance: the HAProxy service was `active (running)`,
  and `/etc/haproxy/haproxy.cfg` on disk contained the correct
  passthrough frontend for 6443 — but `ss -ltnp` showed **nothing
  listening on 6443**, and the HAProxy process start time predated
  the write of that configuration file.
- **Root cause:** Ubuntu's `haproxy` package postinst starts the
  service with the stock configuration during `apt install`. The
  proxy's startup script then wrote the passthrough configuration
  and ran `systemctl enable --now haproxy` — and `--now` does not
  restart a service that is already running. HAProxy therefore kept
  serving the stock configuration (which has no 6443 frontend)
  indefinitely, while every surface check — service active, config
  file correct — said the proxy was fine. The identical trap had
  bitten containerd earlier the same evening: its package auto-start
  predated the configuration the install block wrote, so the CRI
  plugin never loaded and kubeadm's preflight failed with
  `unknown service runtime.v1.RuntimeService`.
- **Fix:** `systemctl restart haproxy` on the proxy. The endpoint
  answered immediately, the control plane reached its own API
  through the proxy's public address (confirming the platform
  hairpins in-network traffic to the endpoint), the node registered,
  and the worker joined. Durable fixes: the provider's proxy startup
  script now enables **and restarts** HAProxy
  (cluster-api-provider-verda `cc9dbf3`), and the node install blocks
  restart containerd after writing its configuration.
- **Prevention / detection:** Never pair a configuration write with
  `enable --now` for a daemon a package may have auto-started —
  restart (or reload) after writing configuration, unconditionally.
  Verify the *listener* (`ss -ltnp`) and an end-to-end probe of the
  endpoint, not the configuration file's contents: in this incident
  the file was correct the whole time. A scripted endpoint health
  check in the bring-up runbook would have caught this in minutes
  instead of at first use.

### Also investigated during bring-up

- **Scriptless control plane (provider bug, fixed `26c2f1e`).**
  KubeadmControlPlane creates infrastructure machines owned by the
  KubeadmControlPlane object; the Machine ownerReference arrives
  afterwards. The provider's bootstrap lookup keyed on the Machine
  owner, got "no owner yet," and treated the machine as standalone —
  creating the first control-plane instance with no startup script
  at all. Fix: a cluster-labeled machine whose owner chain has not
  linked yet waits (requeue) instead of creating; only a genuinely
  unaffiliated machine is standalone. The affected control plane was
  bootstrapped by hand-running the provider's own translation of
  its real CABPK bootstrap data once; the worker, created after the
  fix, bootstrapped fully hands-off.
- **Misleading SSH-key 400 (provider bug, fixed `de951ee`).** The
  first proxy creation failed with a Verda API 400 claiming SSH keys
  "may be omitted," while a keyless bisect failed identically. Root
  cause was two layers up: the manager's scheme never registered
  the control-plane types, so the controller's lookup of the
  control plane's SSH keys failed with a missing-kind error that a
  best-effort code path silently converted to "no keys" — the
  create went out keyless both times. Fixes: register the scheme;
  lookups that feed required API fields fail loud, never silent-nil.
  Platform fact established along the way: instance creates require
  `ssh_key_ids` in practice, whatever the validator message says.
- **Endpoint deadlock (design constraint, decision 20).** KCP and
  CABPK both refuse to proceed until the Cluster carries a valid
  control-plane endpoint, but the endpoint cannot be derived from
  an instance that cannot exist until they proceed — and Verda has
  no load balancer and no reservable public IPs to break the circle
  with. Resolution: the provider builds the endpoint itself — a
  private network plus a small HAProxy proxy instance whose public
  address is published as the endpoint before any machine exists.
