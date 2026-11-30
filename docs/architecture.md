# Architecture Diagram

## Overview

Two kubeadm clusters on Verda Cloud, both created by Cluster API.

- verda-mgmt is the management cluster. It runs Cluster API and CAPVE, a custom infrastructure provider for Verda
  written for this assignment. It manages itself and the workload cluster.

- verda-demo is the workload cluster: one control plane, one CPU worker, and one GPU worker on a private network,
  running a vLLM workload behind a Cilium Gateway, with Flux managing everything inside it.

## Repositories

- [verda-take-home](https://github.com/cprivitere/verda-take-home) — this repo: the cluster manifests, the GitOps
  configuration, and these documents.
- [cluster-api-provider-verda](https://github.com/cprivitere/cluster-api-provider-verda) — the CAPVE provider source.
  Its releases publish the provider image and install components that verda-mgmt consumes.

```mermaid
flowchart TB
    CLIENT["Gradio Chat"]
      CLIENT -->|front door: https://chat.figarocastle.org:8443| WCPU
    HUMAN["Human operator"]
      HUMAN --> PROXYM
      HUMAN --> PROXYD
    OBS --> |alerts| NTFY
    NTFY["ntfy<br/>alert notifications"]
    REPO1["cprivitere/verda-take-home<br/>GitOps and docs"]
      REPO1 -->|cluster manifests, cluster resource sets | CAPVE
      REPO1 --> FLUX
    WCPU -->|HTTPRoute| WL
    VERDA["Verda API"]

    subgraph MGMT["verda-mgmt — management cluster"]
        CAPVE["CAPVE<br/>infrastructure provider for Verda"]
          CAPVE -->| manages | MNODES
          CAPVE -->|reconciles| OBJ
        CPM["Control plane<br/>kubeadm, Kubernetes v1.37.3"]
        MNODES["Its own nodes: 1 control plane + 1 worker<br/>flannel, kube-proxy, own HAProxy proxy"]
        OBJ["Cluster objects for both clusters<br/>Clusters, Machines, KubeadmControlPlane,<br/>ClusterResourceSets — all in default"]
        PROXYM["Proxy"]
          PROXYM-->|forwards :6443| CPM
    end

    subgraph DEMO["verda-demo — workload cluster"]
        PROXYD["Proxy"]
          PROXYD-->|forwards :6443| CPD
          CPD["Control plane<br/>kubeadm, Kubernetes v1.37.3"]
          subgraph WCPU["CPU worker"]
            OBS["Observability Stack: Prometheus + Grafana + DCGM<br/>alerts"]
          end
          subgraph WGPU["GPU worker"]
            WL["llm-chat<br/>vLLM + Qwen2.5-7B"]
          end
        FLUX["Flux"]
          FLUX --> WL
          FLUX --> OBS
    end

    CAPVE -->| Verda Go SDK | VERDA
    CAPVE -->| manages | DEMO
```
