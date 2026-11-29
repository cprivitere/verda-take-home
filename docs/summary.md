# Summary

## What I built

A small GPU platform on Verda Cloud whose clusters are created via Cluster API. I also made the cluster-api provider for Verda (CAPVE) to make that possible. The platform runs a GPU workload (vLLM serving Qwen2.5-7B-Instruct) behind a Cilium Gateway, with observability via Prometheus, Grafana, and the DCGM exporter. Flux manages the workload and the monitoring stack from this repo.

- **CAPVE** ([cluster-api-provider-verda](https://github.com/cprivitere/cluster-api-provider-verda), its own repo): a Cluster API
  infrastructure provider for Verda, written for this assignment. It
  provisions the private network, subnet, control-plane endpoint proxy,
  and instances using kubeadm via the KubeadmControlPlane and Machine CRDs.
- **verda-mgmt**: a management cluster hosted on Verda itself, pivoted from a local kind bootstrap cluster with
  `clusterctl move`. It manages itself and the workload cluster.
- **verda-demo**: the workload cluster — 1 control plane, 1 CPU worker,
  1 GPU worker. Cilium provides the CNI with full kube-proxy
  replacement and a Gateway API front door on the CPU worker.
- **The GPU workload**: vLLM serving Qwen2.5-7B-Instruct with tool
  calling, behind the Gateway, authenticated by an API key.
- **GitOps + observability**: Flux manages the workload, the GPU
  Operator, storage, and the monitoring stack (kube-prometheus-stack,
  Grafana, DCGM exporter) from this repo; custom alerts deliver to ntfy.

## Key architectural decisions

See [decision log](decision-log.md) for all 38, each with the alternatives weighed.
Headlines:

- **Build the provider** — no public Cluster API provider existed for
  Verda; so I made one.
- **kubeadm + Flux + vLLM** — Flux for GitOps and vLLM for the GPU workload.
- **GPU Operator without its driver** — Verda bakes the driver
  (580) into its images; the operator manages everything above it.
- **Endpoint via a provider-managed HAProxy proxy** — Verda has
  no load-balancer resource or elastic IPs; so I use a dedicated CPU instance as a HAProxy to fill the gaps.
- **Cilium with kube-proxy replacement + Gateway API exposure** — CNI that lets us have NetworkPolicy enforcement and a public
  front door instead of port-forwards.
- **The management plane lives on Verda** — pivoted from a local kind cluster, so the provider can manage itself and the workload cluster and be accessed by you.
- **Spot for the GPU, on-demand for everything else** — mitigating the unavailability of GPU instances and respecting your instruction to shut them down and not use them when not explicitly needed. 

## What worked

- The full lifecycle, both directions: the provider creates the
  network, subnet, endpoint proxy, control plane, and worker from
  the Cluster API manifests, and deleting the Cluster in the
  management cluster tears all of it down.
- GitOps behaved like GitOps: Flux adopted hand-installed components
  as no-ops when their manifests matched, reverted an imperative
  `kubectl scale` before an alert's `for:` window elapsed (which is
  why the alert proof was done as a git commit), and delivered the
  full monitoring stack unattended.
- The alert path is proven, not theoretical: a git commit scaling
  the workload to zero fired `LLMChatUnavailable` to ntfy, and the
  revert commit resolved it.
- Failure handling did what it was designed to do, repeatedly: two
  spot preemptions surfaced as failed Machines and recovered by
  deleting the Machines and letting the controller recreate them. Two
  CPU instance capacity issues were handled by controller retries until capacity
  freed.

## What didn't / what I'd do differently

Two failures are worth walking through; both are written up in full
in [operations.md](operations.md).

**The cluster that existed but couldn't be talked to.** The first
control plane initialized cleanly — the API server answered at its
private address — but every client of the published endpoint got
`connection refused`, including the kubelet trying to register the
node. The suspect was the HAProxy proxy that fronts the endpoint,
and every surface check cleared it: the service was `active
(running)`, and the config file on disk was the correct one the
provider had written. The running process, though, was still
serving HAProxy's stock config: the provider's script had written
the new config and run `systemctl enable --now`, which starts a
stopped service but does not restart one that is already running.
A restart fixed it in seconds; the provider now restarts
explicitly — the same enable-without-restart trap had already
bitten once with containerd, which is how it was finally spotted.

**The control plane that booted with no instructions.** The first
control-plane instance the provider ever created came up empty: no
bootstrap script, no kubeadm, nothing. The bootstrap data existed —
KubeadmControlPlane had generated it — but the provider looked for
the owning Machine too early: KCP creates the infrastructure
machine before the Machine's owner reference exists, and the
provider read that in-between state as "not ready" in a way that
never resolved. The fix was to treat a cluster-labeled machine
whose owner hasn't arrived yet as a requeue, not a dead end. That
first node was bootstrapped by hand to keep the evening moving
(the real bootstrap data, run through the provider's own
translation code on the box); every node since has bootstrapped
fully hands-off.

The shorter lesson, learned twice more since (a kube-proxy switch
verified in the wrong API layer, a GatewayClass silently dropped
by an offline Helm render): verify at the layer that actually
consumes the value — the API type, the live cluster, the rendered
artifact — never a neighboring one.

## Security & scalability considerations

- **RBAC:** The provider runs with a namespaced Role generated by
  kubebuilder markers (its ClusterRole surface is only what CAPI
  requires: nodes patch, secrets get). In-cluster, the demo uses the
  various charts default RBACs. A production pass would scope the monitoring
  and GitOps service accounts down and audit the CRS-delivered
  Cilium permissions.
- **Secrets:** the demo's two credentials are deliberate and
  documented as demo-grade: the vLLM API key lives in a Secret
  created out-of-band (never in git) and Grafana's password is a
  known demo value. The production design (decision 8) is External
  Secrets backed by a real secret store (doppler, 1password, vault, etc).
- **Network policies:** Cilium enforces a CiliumNetworkPolicy on the
  workload: ingress only from the Gateway and the
  host; egress only DNS and HTTPS.
- **Workload isolation:** The GPU workload is the cluster's only
  tenant workload, with the model cache on a node-local PVC and its
  network surface fenced by the policy above. In production we'd probably want to do isolated clusters per tenant. Namespace level isolation can work potentially for the control planes, but ideally we'd have their real data on separate clusters with their own private networks and GPU/worker nodes.
- **Scaling path:** Thanks to cluster api, bumping the control plane from 1 → 3 is a KCP replica count change. CPU workers scale by
  MachineDeployment replicas. GPU scaling is the interesting axis:
  today the GPU MachineDeployment is manual; the recorded next step
  is an HPA-style loop that provisions GPU instances through the
  CAPI layer when GPU workloads queue, and reaps nodes when
  idle. Upgrades are KCP/MachineDeployment version bumps — with the
  caveat in the next section.

## What I would improve before production

- **Pin package versions in the install blocks.** The cluster
  declares its Kubernetes version, but the nodes install whatever
  patch the upstream repo currently serves. It never caused a rollout, but
  declared and installed versions should not be able to drift.
- **Implement External Secrets (decision 8)** instead of documenting
  it, and put TLS plus a stable address on the front door — today
  it is plain HTTP on a worker's public IP.
- **Seed Flux from the CRS**  so a born cluster
  includes its GitOps engine, requires a solution for the git credential.
- **One namespace per cluster on the management plane** both demo clusters share `default`, and every management
  listing mixes them. A workload cluster's objects belong in a
  namespace named for it.
- **Log hygiene for expected transitional states:** Make the logging less noisy. During
  provisioning, Cluster API's ClusterCache logs an ERROR
  ("kubeconfig secret not found") on every retry until the control
  plane creates the kubeconfig secret. Make sure that errors require actual action rather than being a normal part of the lifecycle.

## How AI tools were used

Per the brief, AI was used as an engineering assistant throughout —
research, options analysis, drafting, debugging, and bookkeeping —
with every architecture and configuration decision made and reviewed
by me. Concretely:

- **Research with sources:** Verda API/SDK behavior (the OpenAPI spec
  over SDK comments, per the standing rule the work produced),
  Cluster API contracts, Cilium's Gateway API requirements, and the
  DCGM exporter 4.9.0 metric renames were all AI-researched and then
  verified against the primary source or the live cluster.
- **Drafting:** much of the provider's boilerplate, the manifests,
  and these documents were AI-drafted from my decisions and then
  reviewed, corrected, and in places rewritten by me. The [decision log](decision-log.md) records who decided what.
- **Debugging:** the failures in [operations.md](operations.md) were worked jointly;
  the assistant's diagnoses were treated as hypotheses until the
  logs or the API source confirmed them.
- **Errors, disclosed:** the assistant also produced the two
  wrong-layer verifications described above, an invented CLI flag
  and image tag early on (both caught by verification before use),
  and a truncated decision-log push that had to be repaired. The
  guardrails those produced — verify flags against the tool, tags
  against the registry, rendered kind inventories against
  expectation, and remote state after every push — are part of how
  the work was done, and the full tally is in the AI-use log
  maintained alongside this repo.
