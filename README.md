# Verda Take-Home — GPU Kubernetes Platform

Senior Platform Engineer take-home for Verda (brief received Nov 25, 2026;
submission due ~Dec 2, 2026). Build a small Kubernetes-based GPU platform on
Verda Cloud demonstrating platform engineering, GPU operations, GitOps,
observability, security, and production-minded architecture.

**Guiding principle (from the brief):** quality of design, automation,
operational thinking, and tradeoffs over number of components. A smaller,
well-understood solution beats a large complicated one.

## Layout

- `platform/` — cluster bootstrap config, NVIDIA GPU Operator (Helm values /
  manifests), platform components.
- `cluster-api/` — the Cluster API definitions of both clusters, applied
  to the management cluster. (They cannot live under `clusters/`: the
  bootstrap Flux sync applies everything in that path to the workload
  cluster itself.)
- `clusters/` — the Flux Kustomization definitions for the demo cluster's
  GitOps syncs.
- `workload/` — the GPU workload (deployed and updated through Kubernetes).
- `gitops/` — GitOps configuration (Argo CD / Flux) for platform + workload.
- `scripts/` — bootstrap and operational scripts.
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

- [ ] GPU-enabled Kubernetes: GPU Operator (or equivalent); GPUs visible
      and schedulable; allocation demonstrated from a workload
- [ ] GPU workload doing real GPU work, managed through Kubernetes
- [ ] GitOps: config in Git; a change shown moving Git → cluster
- [ ] Observability: Prometheus + Grafana; dashboard with K8s + GPU metrics;
      at least one meaningful alert
- [ ] Platform operations: troubleshooting narrative incl. one investigated
      failure scenario (`docs/operations.md`)
- [ ] Security & scalability: RBAC, secrets, network policies, isolation;
      evolution path to production (`docs/summary.md`)

## Verda Cloud notes

- GPU capacity is reserved via the console signup email sent to Areeb.
- Build CPU-side first; **GPU-specific work last**. GPU instances burn
  credits fast — shut GPU resources down whenever not actively in use.
- If credits run low, ask Areeb — they can add more.
