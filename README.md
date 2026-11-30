# Verda Take-Home — GPU Kubernetes Platform

Senior Platform Engineer take-home for Verda (brief received Nov 25, 2026;
submission due ~Dec 2, 2026). Build a small Kubernetes-based GPU platform on
Verda Cloud demonstrating platform engineering, GPU operations, GitOps,
observability, security, and production-minded architecture.

**Guiding principle (from the brief):** quality of design, automation,
operational thinking, and tradeoffs over number of components. A smaller,
well-understood solution beats a large complicated one.

## Layout

- `platform/` — the CNI bootstrap: Cilium Helm values and the
  ClusterResourceSet bundle that installs Cilium on a new cluster.
- `cluster-api/` — the Cluster API definitions of both clusters, applied
  to the management cluster. (They cannot live under `clusters/`: the
  bootstrap Flux sync applies everything in that path to the workload
  cluster itself.)
- `clusters/` — the Flux Kustomization definitions for the demo cluster's
  GitOps syncs.
- `gpu-operator/` — the NVIDIA GPU Operator set (driver disabled; Verda's
  images carry the driver).
- `storage/` — the local-path provisioner set (the StorageClass behind the
  workload's persistent volumes).
- `monitoring/` — the kube-prometheus-stack set.
- `monitoring-extras/` — the GPU dashboard and the Alertmanager routing to
  ntfy (depends on `monitoring/`).
- `external-dns/` — external-dns itself (Cloudflare provider, DNSEndpoint
  source).
- `external-dns-records/` — the DNSEndpoint holding the llm, grafana, and
  chat names.
- `cert-manager/` — the cert-manager set (its CRDs enabled by values).
- `cert-manager-issuers/` — the Let's Encrypt ClusterIssuer and the
  Certificate for the three names.
- `workload/` — the GPU workload: the vLLM deployment, its Gateway, and
  its network policy (deployed and updated through Kubernetes).
- `gradio-chat/` — the chat front end for the workload (its own Gateway
  and network policy).
- `gitops/` — a placeholder README from the initial scaffold; the GitOps
  definitions live in `clusters/` and the sets above.
- `scripts/` — bootstrap and operational scripts, including the reviewer
  access manifests and the reviewer kubeconfig builder.
- `docs/` — the written deliverables:
  - `architecture.md` — architecture diagram + design overview
  - `access.md` — how to access the cluster, workload, and Grafana
  - `summary.md` — what was built, key decisions, what worked / didn't,
    security & scalability, pre-production improvements, AI use
  - `operations.md` — operations notes + the investigated failure scenario
  - `decision-log.md` — decision / alternatives / why / what would change
    my mind (also review-round prep)
  - `runbook-deploy-a-service.md` — how a new service is deployed onto
    the platform: GitOps, network policy, Gateway, DNS, and certificate

## Requirement checklist (from the brief)

- [x] GPU-enabled Kubernetes: GPU Operator (or equivalent); GPUs visible
      and schedulable; allocation demonstrated from a workload
- [x] GPU workload doing real GPU work, managed through Kubernetes
- [x] GitOps: config in Git; a change shown moving Git → cluster
- [x] Observability: Prometheus + Grafana; dashboard with K8s + GPU metrics;
      at least one meaningful alert
- [x] Platform operations: troubleshooting narrative incl. one investigated
      failure scenario (`docs/operations.md`)
- [x] Security & scalability: RBAC, secrets, network policies, isolation;
      evolution path to production (`docs/summary.md`)

## Verda Cloud notes

- GPU capacity is reserved via the console signup email sent to Areeb.
- Build CPU-side first; **GPU-specific work last**. GPU instances burn
  credits fast — shut GPU resources down whenever not actively in use.
- If credits run low, ask Areeb — they can add more.
