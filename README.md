# Verda Take-Home — GPU Kubernetes Platform

Senior Platform Engineer take-home for Verda (brief received Nov 25, 2026;
submission due ~Dec 2, 2026). Build a small Kubernetes-based GPU platform on
Verda Cloud demonstrating platform engineering, GPU operations, GitOps,
observability, security, and production-minded architecture.

## Access

  See the [access doc](docs/access.md) for access instructions.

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
