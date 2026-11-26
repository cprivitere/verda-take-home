# Architecture

<!-- Replace with the final diagram. Mermaid renders on GitHub; an image is
     fine too. Keep it simple — the brief asks for a *simple* diagram. -->

```mermaid
flowchart TB
    subgraph Verda["Verda Cloud"]
        CP["Control-plane node<br/>(distro: TBD)"]
        W1["Worker node (CPU)"]
        W2["Worker node (GPU)<br/>NVIDIA GPU Operator"]
        CP --- W1
        CP --- W2
    end
    Git["Git repository<br/>(this repo)"] -->|GitOps sync| CP
    W2 --> WL["GPU workload<br/>(TBD: inference service)"]
    CP --> OBS["Prometheus + Grafana<br/>K8s + GPU (DCGM) metrics, alerts"]
```

## Design overview

- **Cluster shape:** 1 control-plane, 1–2 workers, ≥1 GPU worker. Sized to
  the assignment on purpose.
- **Distro choice:** TBD — see `decision-log.md`.
- **GPU stack:** NVIDIA GPU Operator (or equivalent) — GPUs exposed as
  schedulable resources.
- **Delivery:** everything after bootstrap is GitOps-managed from this repo.
- **Observability:** Prometheus + Grafana; GPU metrics via DCGM exporter.

## How this evolves to production

TBD in `summary.md` (HA control plane, multi-tenancy, GPU scheduling /
queuing, upgrade strategy, isolation).
