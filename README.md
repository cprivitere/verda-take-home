# Verda Take-Home — GPU Kubernetes Platform

Senior Platform Engineer take-home for Verda (brief received Nov 25, 2026; submission due ~Dec 2, 2026). Build a small
Kubernetes-based GPU platform on Verda Cloud demonstrating platform engineering, GPU operations, GitOps, observability,
security, and production-minded architecture.

## Documentation

- [Access](docs/access.md) for access instructions.
- [Architecture](docs/architecture.md) for the platform's design overview.
- [Summary](docs/summary.md) for a high-level overview of the implementation.
- [Operations](docs/operations.md) for operational notes and failure scenario analysis.
- [Decision Log](docs/decision-log.md) for documented decisions and alternatives (live log as I went, ai summary,
  apologies for awkward reading).
- [Runbook: Deploy a Service](docs/runbook-deploy-a-service.md) for deployment procedures.

## Layout

- `platform/` — cluster bootstrap. Items required before GitOps. For this demo that includes the flannel CNI for the management cluster and the Cilium CNI for the demo cluster.
- `cluster-api/` — the Cluster API definitions of both clusters, applied to the management cluster.
- `clusters/` — the Flux Kustomization definitions for the demo cluster's GitOps syncs. (The management cluster has no GitOps sync; it is managed through the Cluster API Verda Provider and clusterctl.)
- `gpu-operator/` — the NVIDIA GPU Operator set (driver disabled; Verda's images carry the driver).
- `storage/` — the local-path provisioner set (the StorageClass behind the workload's persistent volumes).
- `monitoring/` — the kube-prometheus-stack set.
- `monitoring-extras/` — the GPU dashboard and the Alertmanager routing to ntfy (depends on `monitoring/`).
- `external-dns/` — external-dns itself (Cloudflare provider, DNSEndpoint source).
- `external-dns-records/` — the DNSEndpoint holding the llm, grafana, and chat names.
- `cert-manager/` — the cert-manager set (its CRDs enabled by values).
- `cert-manager-issuers/` — the Let's Encrypt ClusterIssuer and the Certificate for the three names.
- `workload/` — the GPU workload: the vLLM deployment, its Gateway, and its network policy (deployed and updated through
  Kubernetes).
- `gradio-chat/` — the chat front end for the workload (its own Gateway and network policy).
- `scripts/` — bootstrap and operational scripts, including the reviewer access manifests and the reviewer kubeconfig
  builder.
- `docs/` — the written deliverables:
  - `architecture.md` — architecture diagram + design overview
  - `access.md` — how to access the cluster, workload, and Grafana
  - `summary.md` — what was built, key decisions, what worked / didn't, security & scalability, pre-production
    improvements, AI use
  - `operations.md` — operations notes + the investigated failure scenario
  - `decision-log.md` — decision / alternatives / why / what would change my mind (also review-round prep)
  - `runbook-deploy-a-service.md` — how a new service is deployed onto the platform: GitOps, network policy, Gateway,
    DNS, and certificate
