# Platform operations

## Day-2 operations

- **Cluster health:** from the management cluster — `clusterctl describe cluster <name>` (the whole object tree in one
  view), `kubectl get machines,verdamachines -A` (phase + "Instance is running"), and the CAPVE manager log for
  provisioning errors (capacity 503s surface there first). Inside the workload cluster: `kubectl get nodes`,
  `cilium status` (agent, KubeProxyReplacement, Hubble), and Grafana for everything below the node level. Cloud side,
  the Verda console/API is the ground truth for instance state — CAPI conditions are a view, not the fact.
- **GPU health:** `nvidia-smi`, `kubectl describe node` (GPU capacity / allocatable), DCGM metrics in Grafana
- **GitOps:** sync status, how a change is promoted, how to roll back
- **Common checks:** scheduling failures (`kubectl describe pod`), image pulls, resource pressure

## Investigated failure scenario

- **Symptom:** The control plane initialized successfully — the API server was healthy at its private address — but
  every client of the cluster endpoint got `connection refused` dialing the endpoint (the proxy's public IP, port 6443):
  `kubectl` run on the control plane itself, and the kubelet trying to register the node. The cluster existed but
  nothing could talk to it through its published address.
- **Investigation:** Verified the API server directly at the control plane's private address (kubeadm's own post-init
  checks had passed against it, and `curl -k https://10.0.0.10:6443/version` answered), which cleared the API server and
  moved suspicion to the proxy hop. On the proxy instance: the HAProxy service was `active (running)`, and
  `/etc/haproxy/haproxy.cfg` on disk contained the correct passthrough frontend for 6443 — but `ss -ltnp` showed
  **nothing listening on 6443**, and the HAProxy process start time predated the write of that configuration file.
- **Root cause:** Ubuntu's `haproxy` package postinst starts the service with the stock configuration during
  `apt install`. The proxy's startup script then wrote the passthrough configuration and ran
  `systemctl enable --now haproxy` — and `--now` does not restart a service that is already running. HAProxy therefore
  kept serving the stock configuration (which has no 6443 frontend) indefinitely, while every surface check — service
  active, config file correct — said the proxy was fine. The identical trap had bitten containerd earlier the same
  evening: its package auto-start predated the configuration the install block wrote, so the CRI plugin never loaded and
  kubeadm's preflight failed with `unknown service runtime.v1.RuntimeService`.
- **Fix:** `systemctl restart haproxy` on the proxy. The endpoint answered immediately, the control plane reached its
  own API through the proxy's public address (confirming the platform hairpins in-network traffic to the endpoint), the
  node registered, and the worker joined. Durable fixes: the provider's proxy startup script now enables **and
  restarts** HAProxy (cluster-api-provider-verda `cc9dbf3`), and the node install blocks restart containerd after
  writing its configuration.
- **Prevention / detection:** Never pair a configuration write with `enable --now` for a daemon a package may have
  auto-started — restart (or reload) after writing configuration, unconditionally. Verify the _listener_ (`ss -ltnp`)
  and an end-to-end probe of the endpoint, not the configuration file's contents: in this incident the file was correct
  the whole time. A scripted endpoint health check in the bring-up runbook would have caught this in minutes instead of
  at first use.

### Also investigated during bring-up

- **Scriptless control plane (provider bug, fixed `26c2f1e`).** KubeadmControlPlane creates infrastructure machines
  owned by the KubeadmControlPlane object; the Machine ownerReference arrives afterwards. The provider's bootstrap
  lookup keyed on the Machine owner, got "no owner yet," and treated the machine as standalone — creating the first
  control-plane instance with no startup script at all. Fix: a cluster-labeled machine whose owner chain has not linked
  yet waits (requeue) instead of creating; only a genuinely unaffiliated machine is standalone. The affected control
  plane was bootstrapped by hand-running the provider's own translation of its real CABPK bootstrap data once; the
  worker, created after the fix, bootstrapped fully hands-off.
- **Misleading SSH-key 400 (provider bug, fixed `de951ee`).** The first proxy creation failed with a Verda API 400
  claiming SSH keys "may be omitted," while a keyless bisect failed identically. Root cause was two layers up: the
  manager's scheme never registered the control-plane types, so the controller's lookup of the control plane's SSH keys
  failed with a missing-kind error that a best-effort code path silently converted to "no keys" — the create went out
  keyless both times. Fixes: register the scheme; lookups that feed required API fields fail loud, never silent-nil.
  Platform fact established along the way: instance creates require `ssh_key_ids` in practice, whatever the validator
  message says.
- **Endpoint deadlock (design constraint, decision 20).** KCP and CABPK both refuse to proceed until the Cluster carries
  a valid control-plane endpoint, but the endpoint cannot be derived from an instance that cannot exist until they
  proceed — and Verda has no load balancer and no reservable public IPs to break the circle with. Resolution: the
  provider builds the endpoint itself — a private network plus a small HAProxy proxy instance whose public address is
  published as the endpoint before any machine exists.

## Four more failures from the Nov 29 rebuild

**The worker that was never going to arrive.** The demo CPU worker's creates failed with Verda 503s (no private-network
capacity) for about 90 minutes, and then a create succeeded — and Verda discontinued the instance before it was placed.
It never got an IP, a network, or a volume. It was an on-demand instance, not a spot. The provider treats `discontinued`
as a terminal failure and never recreates the Machine, which is the designed behavior for spot preemption; so the
Machine sat failed while everyone assumed the retries were still running. Deleting the Machine let the MachineSet
replace it, and the replacement came up clean. Two lessons: check the Machine's conditions before assuming anything is
still retrying, and `discontinued` is not spot-only — Verda can hand it to an on-demand instance that never placed.

**The provider that could no longer log in.** While that delete was in flight, every CAPVE reconcile started failing
with "Refresh token is expired or invalid" from the token call. The same credentials worked interactively from a
workstation, so the credential was not dead; the manager's cached token state was. A rollout restart of the controller
manager forced a fresh client-credentials grant and reconciliation resumed, including the stuck delete. The working
hypothesis — not proven — is that Verda keeps a single live refresh chain per API client, so two consumers of one
credential can invalidate each other. The production shape either way: a dedicated API credential for the manager, and
an alert on sustained reconcile auth failures, because a frozen controller looks exactly like a quiet one.

It happened again the same evening, this time blocking the GPU node's scale-to-zero delete. The restart recovered it
again, and the SDK's auth code then settled the mechanism. The SDK renews an expired access token with its stored
refresh token. When Verda rejects that refresh, the SDK returns the error and never falls back to a fresh
client-credentials grant, even though it holds the credentials and the API accepts that grant at any time. One rejection
therefore poisons every later call in the process, which is why only a restart recovered it. Why Verda rejected the
refresh is still not proven; the shared-chain hypothesis above remains a hypothesis about the trigger, not the
mechanism.

The fix shipped in provider v0.1.1 the same evening. Every Verda API call in the provider's cloud client now goes
through a helper: on an authentication failure it forces a fresh client-credentials grant and retries the call once, so
the manager heals itself inside a single reconcile. A unit test reproduces the freeze against a mock Verda API — a
short-lived first token, then a rejected refresh — and shows the client recovering through the fallback grant. The
management cluster was upgraded to v0.1.1 that evening. On v0.1.0, the rollout restart remains the workaround.

**The namespace that wasn't there.** The first fully GitOps bootstrap failed on the GPU Operator set: its HelmRelease
and HelmRepository live in the `gpu-operator` namespace, and nothing created that namespace. The HelmRelease had
`install.createNamespace: true`, but that covers the chart's resources at install time — the Flux objects themselves
still need the namespace to exist before they can be applied. The gap was invisible for a day because the Nov 28 hand
install had created the namespace and Flux adopted everything into it. The fix is a Namespace object in the set itself.
The lesson is the same one the GatewayClass taught: any component that was ever installed by hand has to be re-proven
from a truly fresh bootstrap, because adoption hides missing pieces.

**The gateways that shared.** Grafana was first exposed as a second listener on the workload's Gateway, so a reviewer
could reach it without a kubeconfig. The workload's route had no sectionName, so it attached to the new listener too.
With two catch-all routes in play, the two backends took turns answering both ports: a request to Grafana's port could
land on the LLM, and the front door sometimes answered with Grafana's login redirect. Pinning the route to its listener
fixed the route attachments on paper but not the answering in practice. The fix that held was structural: Grafana got
its own Gateway (grafana-gateway), the workload's Gateway went back to one listener and one route, and repeated probes
then answered the same way every time. One Gateway per service is the shape that behaves the way the objects say it
should.

## Two failures found after submission (Nov 30)

**The dashboards that never loaded:**
Grafana's dashboards are ConfigMaps. A sidecar in the Grafana pod watches the Kubernetes API for them and writes them where Grafana reads them. The Grafana CiliumNetworkPolicy allowed egress to DNS, Prometheus, and Alertmanager, but not the API Server. Every sidecar call timed out. It crash-looped hundreds of times, and no dashboard loaded into Grafana. The fix is to add an egress rule to the API server, but the obvious form of it did not work. The sidecar dials the kubernetes Service address. Cilium, which replaces kube-proxy here, rewrites that to the Service's endpoint which here is the control plane's node address, 10.0.0.10:6443. A toServices rule admits traffic to a Service's backend pods, by identity. This Service has no backend pods its endpoint is a node, so the rule validated, installed, and matched nothing. Instead, Cilium has a dedicated  kube-apiserver destination for this usage. Once I used that it came right up.

**Prometheus volume pinned to a dead node:**
Prometheus sat Pending for 15 hours after the Nov 29 rebuild. Its local-path PVC had bound to the original CPU worker. That worker was replaced during the rebuild, and the volume's node affinity named a node that no longer exists. The data was already gone with the old node's disk. Deleting the PVC let the StatefulSet re-provision it on the current worker. The llm-chat model PVC failed the same way on the GPU node the same morning.
