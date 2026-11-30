# Summary

## What I built

A small GPU platform on Verda Cloud whose clusters are created via Cluster API. I also made the cluster-api provider for
Verda (CAPVE) to make that possible. The platform runs a GPU workload (vLLM serving Qwen2.5-7B-Instruct) behind a Cilium
Gateway, with observability via Prometheus, Grafana, and the DCGM exporter. Flux manages the workload and the monitoring
stack from this repo.

- **CAPVE** ([cluster-api-provider-verda](https://github.com/cprivitere/cluster-api-provider-verda), its own repo): a
  Cluster API infrastructure provider for Verda, written for this assignment. It provisions the private network, subnet,
  control-plane endpoint proxy, and instances using kubeadm via the KubeadmControlPlane and Machine CRDs.
- **verda-mgmt**: a management cluster hosted on Verda itself, pivoted from a local kind bootstrap cluster with
  `clusterctl move`. It manages itself and the workload cluster.
- **verda-demo**: the workload cluster — 1 control plane, 1 CPU worker, 1 GPU worker. Cilium provides the CNI with full
  kube-proxy replacement and a Gateway API front door on the CPU worker.
- **The GPU workload**: I have an [LLM chat](https://chat.figarocastle.org:8443) front end in Gradio routed to vLLM
  serving Qwen2.5-7B-Instruct. Chat->vLLM communication is authenticated via an API key and are permitted via
  network-policy.
- **GitOps + observability**: Flux manages the chat workload, the GPU Operator, storage, and the monitoring stack
  (kube-prometheus-stack, Grafana, DCGM exporter) from this repo; custom alerts deliver to
  [ntfy](https://ntfy.sh/verda-demo-alerts-dc099001dc9a7553) (free online alerting service).

## Key architectural decisions

See [decision log](decision-log.md) for all 38, each with the alternatives weighed. Headlines:

- **Build the provider** — no public Cluster API provider existed for Verda; so I made one.
- **kubeadm + Flux + vLLM** — Flux for GitOps and vLLM for the GPU workload.
- **GPU Operator without its driver** — Verda bakes the driver (580) into its images; the operator manages everything
  above it.
- **Endpoint via a provider-managed HAProxy proxy** — Verda has no load-balancer resource or elastic IPs; so I use a
  dedicated CPU instance as a HAProxy to fill the gaps.
- **Cilium with kube-proxy replacement + Gateway API exposure** — CNI that lets us have NetworkPolicy enforcement and a
  public front door instead of port-forwards.
- **The management plane lives on Verda** — pivoted from a local kind cluster, so the provider can manage itself and the
  workload cluster and be accessed by you.
- **Spot for the GPU, on-demand for everything else** — mitigating the unavailability of GPU instances and respecting
  your instruction to shut them down and not use them when not explicitly needed.

## What worked

- The full lifecycle, both directions: the provider creates the network, subnet, endpoint proxy, control plane, and
  worker from the Cluster API manifests, and deleting the Cluster in the management cluster tears all of it down.
- GitOps behaved like GitOps: Flux adopted hand-installed components as no-ops when their manifests matched, reverted an
  imperative `kubectl scale` before an alert's `for:` window elapsed (which is why the alert proof was done as a git
  commit), and delivered the full monitoring stack unattended.
- The alert path is proven, not theoretical: a git commit scaling the workload to zero fired `LLMChatUnavailable` to
  ntfy, and the revert commit resolved it.
- Failure handling did what it was designed to do, repeatedly: two spot preemptions surfaced as failed Machines and
  recovered by deleting the Machines and letting the controller recreate them. Two CPU instance capacity issues were
  handled by controller retries until capacity freed.

## What didn't / what I'd do differently

Two failures are worth walking through; both are written up in full in [operations.md](operations.md).

**The cluster nobody could reach.** The first control plane came up fine. Its API server answered at the private
address. But every connection to the published endpoint was refused, including the kubelet trying to register the node.
The HAProxy proxy in front of the endpoint looked healthy. The service was running, and the config file on disk was the
right one. The running process was still serving HAProxy's stock config. The provider's script had written the new
config and run `systemctl enable --now`. That starts a stopped service. It does not restart one that is already running.
A restart fixed it, and the provider now restarts the service explicitly.

**The control plane that booted empty.** The first control-plane instance the provider created came up with nothing on
it. No bootstrap script, no kubeadm, nothing ran. The bootstrap data existed; KubeadmControlPlane had generated it. The
provider went looking for the Machine that owned the instance, but KCP creates the infrastructure machine before the
owner reference exists. The provider read that gap as "not ready" and never checked again. The fix was to treat a
machine that carries the cluster label but has no owner yet as "try again shortly," not as a dead end. Every node since
has bootstrapped on its own.

Two more mistakes were the same shape. A switch for turning off kube-proxy was checked in kubeadm's config format, but
the API type that had to accept it has no such field, and the manifest was rejected. And the Cilium GatewayClass was
missing because the chart had been rendered offline, where that object is silently left out. Both came from trusting a
check done somewhere other than where the value is actually used.

## Security & scalability considerations

- **RBAC:** The provider runs with a namespaced Role generated by kubebuilder markers (its ClusterRole surface is only
  what CAPI requires: nodes patch, secrets get). In-cluster, the demo uses the various charts default RBACs. A
  production pass would scope the monitoring and GitOps service accounts down and audit the CRS-delivered Cilium
  permissions. Reviewers get a dedicated read-only ServiceAccount (scripts/reviewer-access.yaml); the admin kubeconfig
  is not shared, because on the management cluster it could read the provider's cloud credential.
- **Secrets:** the demo's credentials are deliberate and documented as demo-grade: the vLLM API key lives in a Secret
  created out-of-band (never in git), the TLS key and certificate are generated and held by cert-manager, and Grafana's
  password is a known demo value. The production design (decision 8) is External Secrets backed by a real secret store
  (doppler, 1password, vault, etc).
- **Network policies:** Cilium enforces a CiliumNetworkPolicy on the workload: ingress only from the Gateway and the
  host; egress only DNS and HTTPS. Grafana has the same shape: ingress only from the Gateway, the host, and Prometheus;
  egress only to its two datasources and DNS. Prometheus and Alertmanager are not exposed at all — Grafana is their
  public face, and Alertmanager's API can silence alerts.
- **TLS:** both Gateways terminate HTTPS with a Let's Encrypt certificate for the two service names, issued and renewed
  by cert-manager (DNS-01 via Cloudflare, decision 41). Clients get no warning on the names. The certificate does not
  cover the raw front-door IP — Let's Encrypt IP certificates cannot be DNS-validated — so the IP address stays a
  fallback that still warns.
- **Pod hardening:** the workload pod runs with privilege escalation disabled, all Linux capabilities dropped, and the
  default seccomp profile. The workload, monitoring, and GPU-operator namespaces carry Pod Security Standards labels in
  audit and warn mode at the baseline level. Enforce mode waits on images that can run as non-root, which the vLLM image
  cannot today.
- **Workload isolation:** The GPU workload is the cluster's only tenant workload, with the model cache on a node-local
  PVC and its network surface fenced by the policy above. In production we'd probably want to do isolated clusters per
  tenant. Namespace level isolation can work potentially for the control planes, but ideally we'd have their real data
  on separate clusters with their own private networks and GPU/worker nodes.
- **Scaling path:** Thanks to cluster api, bumping the control plane from 1 → 3 is a KCP replica count change. CPU
  workers scale by MachineDeployment replicas. GPU scaling is the interesting axis: today the GPU MachineDeployment is
  manual; the recorded next step is an HPA-style loop that provisions GPU instances through the CAPI layer when GPU
  workloads queue, and reaps nodes when idle. Upgrades are KCP/MachineDeployment version bumps — with the caveat in the
  next section.

## What I would improve before production

- **Pin package versions in the install blocks.** The cluster declares its Kubernetes version, but the nodes install
  whatever patch the upstream repo currently serves. It never caused a rollout, but declared and installed versions
  should not be able to drift.
- **Implement External Secrets (decision 8)** instead of documenting it. Give the front door a stable public address of
  its own instead of the CPU worker's NAT address.
- **Seed Flux from the CRS** so a born cluster includes its GitOps engine, requires a solution for the git credential.
- **One namespace per cluster on the management plane** both demo clusters share `default`, and every management listing
  mixes them. A workload cluster's objects belong in a namespace named for it.
- **Log hygiene for expected transitional states:** Make the logging less noisy. During provisioning, Cluster API's
  ClusterCache logs an ERROR ("kubeconfig secret not found") on every retry until the control plane creates the
  kubeconfig secret. Make sure that errors require actual action rather than being a normal part of the lifecycle.

## How AI tools were used

Per the brief, AI was used as an engineering assistant throughout — research, options analysis, drafting, debugging, and
bookkeeping — with every architecture and configuration decision made and reviewed by me. Concretely:

- **Research with sources:** Verda API/SDK behavior (the OpenAPI spec over SDK comments, per the standing rule the work
  produced), Cluster API contracts, Cilium's Gateway API requirements, and the DCGM exporter 4.9.0 metric renames were
  all AI-researched and then verified against the primary source or the live cluster.
- **Drafting:** much of the provider's boilerplate, the manifests, and these documents were AI-drafted from my decisions
  and then reviewed, corrected, and in places rewritten by me. The [decision log](decision-log.md) records who decided
  what.
- **Debugging:** the failures in [operations.md](operations.md) were worked jointly; the assistant's diagnoses were
  treated as hypotheses until the logs or the API source confirmed them.
- **Errors, disclosed:** the assistant also made the kube-proxy and GatewayClass mistakes described above, an invented
  CLI flag and image tag early on (both caught by verification before use), and a truncated decision-log push that had
  to be repaired. Those mistakes became standing checks for the rest of the project: verify flags against the tool
  itself, tags against the registry, rendered manifests against the kinds they should contain, and the remote state
  after every push. The full tally is in the AI-use log maintained alongside this repo.
