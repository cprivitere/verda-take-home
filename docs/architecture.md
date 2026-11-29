# Architecture

## Overview

Two kubeadm clusters on Verda Cloud, both created by Cluster API.
verda-mgmt is the management cluster: it runs Cluster API and
CAPVE, a custom infrastructure provider for Verda written for this
assignment, and it manages itself and the workload cluster.
verda-demo is the workload cluster: one control plane, one CPU
worker, and one GPU worker on a private network, running a vLLM
workload behind a Cilium Gateway, with Flux managing everything
inside it.

## Repositories

- [verda-take-home](https://github.com/cprivitere/verda-take-home)
  — this repo: the cluster manifests, the GitOps configuration,
  and these documents.
- [cluster-api-provider-verda](https://github.com/cprivitere/cluster-api-provider-verda)
  — the CAPVE provider source. Its releases publish the provider
  image and install components that verda-mgmt consumes.

```mermaid
flowchart TB
    REPO1["verda-take-home<br/>manifests, GitOps config, docs"]
    REPO2["cluster-api-provider-verda<br/>CAPVE provider source"]
    GHCR["GHCR<br/>CAPVE release image v0.1.0"]
    REPO2 -->|tagged release| GHCR

    subgraph MGMT["verda-mgmt — management cluster"]
        OBJ["Cluster objects for both clusters<br/>Clusters, Machines, KubeadmControlPlane,<br/>ClusterResourceSets — all in default"]
        CAPI["Cluster API core<br/>+ kubeadm bootstrap (CABPK)<br/>+ KubeadmControlPlane (KCP)"]
        CAPVE["CAPVE<br/>infrastructure provider for Verda"]
        CREDS["verda-api-creds<br/>Secret"]
        MNODES["Its own nodes: 1 control plane + 1 worker<br/>flannel, kube-proxy, own HAProxy proxy"]
        CREDS -->|credentials| CAPVE
        CAPI -->|reconciles| OBJ
        CAPVE -->|reconciles| OBJ
    end

    subgraph DEMO["verda-demo — workload cluster"]
        PROXY["Proxy instance<br/>HAProxy"]
        subgraph NET["Private network 10.0.0.0/24"]
            CP["Control plane ×1<br/>kubeadm, Kubernetes v1.37.3"]
            WCPU["CPU worker ×1<br/>Cilium Gateway host (hostNetwork)"]
            WGPU["GPU worker ×1 (spot)<br/>RTX PRO 6000, GPU Operator"]
        end
        FLUX["Flux"]
        WL["llm-chat<br/>vLLM + Qwen2.5-7B"]
        OBS["Prometheus + Grafana + DCGM<br/>alerts → ntfy"]
        PROXY -->|forwards :6443| CP
        FLUX --> WL
        FLUX --> OBS
    end

    CLIENT["API client"]

    REPO1 -->|cluster manifests applied| OBJ
    GHCR -->|clusterctl install| CAPVE
    REPO1 -->|Flux bootstrap, then GitOps sync| FLUX
    CAPVE -->|Verda API: networks, subnets,<br/>proxy + node instances| DEMO
    CAPVE -->|manages verda-mgmt itself| MNODES
    CAPI -->|ClusterResourceSet delivery:<br/>Cilium + Gateway API CRDs| DEMO
    CLIENT -->|front door: http://worker-public-IP:8000| WCPU
    WCPU -->|HTTPRoute| WL
```

## Design points

- **Two clusters, one provider.** verda-mgmt runs flannel and
  kube-proxy — deliberately the most boring shape — and hosts
  Cluster API and CAPVE. It was bootstrapped from a local kind
  cluster and pivoted into itself with `clusterctl move`
  (decision 34).
- **Cluster shape:** verda-demo is 1 control plane, 1 CPU worker,
  1 GPU worker — the assignment's shape, on purpose. All nodes
  attach to a provider-created private network. The control-plane
  endpoint is a small HAProxy proxy instance the provider manages
  (decision 20), because Verda has no load-balancer resource.
- **Distro:** kubeadm (decision 1) — upstream Kubernetes v1.37.3,
  installed by the kubeadm bootstrap and control-plane providers.
  CAPVE translates the bootstrap data into Verda's startup-script
  mechanism (decision 12).
- **Networking:** Cilium 1.20.5 with full kube-proxy replacement
  (kubeadm never installs kube-proxy — decision 36) and Gateway
  API in hostNetwork mode on the labeled CPU worker, which is the
  workload's public front door (decision 33). Delivered at birth
  by ClusterResourceSet, like the flannel fallback set
  (decision 23).
- **GPU stack:** NVIDIA GPU Operator with the driver disabled —
  Verda's images bake in the host driver (580), and the operator
  manages everything above it, including the DCGM exporter
  (decision 7).
- **Delivery:** after a one-time manual `flux bootstrap`,
  everything inside verda-demo is GitOps-managed from
  verda-take-home: the workload, monitoring, GPU operator, and
  storage (decisions 2, 32). Seeding Flux itself from the CRS was
  considered and deliberately deferred (decision 37).
- **Observability:** kube-prometheus-stack and Grafana; GPU
  metrics via the DCGM exporter; alerts route to ntfy
  (decision 4).
