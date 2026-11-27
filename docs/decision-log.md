# Decision log

One row per real decision. This log is also the review-round prep: the
review probes design choices, so keep the *why* honest and current.
Rows are filled only when Chris makes the call — research briefs live
in the goal files, not here.

| # | Decision | Alternatives considered | Why | What would change my mind |
|---|---|---|---|---|
| 1 | Kubernetes distro: **kubeadm** | k3s / RKE2 | kubeadm isn't meaningfully more complicated for this use case and guarantees we're on the full feature set of Kubernetes | I need rapid cluster liveness or more simplified management of cluster join keys |
| 2 | GitOps tool: **Flux** | Argo CD | I just prefer it and I believe it handles things better when it comes to monorepos like we're building here. I also found Kargo to have very bad scaling at CoreWeave and would like to not encourage its adoption | Argo CD has some unique advantage that arises during implementation and/or there's a desire for a GUI |
| 3 | GPU stack: **GPU Operator without driver** — Verda builds the drivers into their images | GPU Operator (full) / manual driver + standalone device plugin / DRA variants | I do not want to manage driver issues during a PoC | |
| 4 | GPU workload: **Small LLM chat inference example** | CV inference / CUDA sample | I'm going to try to leverage 16GB GPU nodes to keep cost down and ensure customer availability of the good GPUs | Time remains to pursue something more flashy, and inspiration strikes for what that could be |
| 5 | Observability: **kube-prometheus-stack + Grafana + DCGM via the NVIDIA GPU Operator** | vanilla Prometheus + Grafana manifests | Prometheus + Grafana is just what everyone knows; I don't see a reason to rock the boat until we get into scaling issues that require things like Thanos or VictoriaMetrics, and even then that's still just a wrapper on the basics and we're consuming them the same way for the end user | Scale, desire to adopt a pre-existing stack or SaaS product |
| 6 | First alerts: **Node health, unavailability of resources, failed rollouts** | GPU util / memory, pod failure | This is a long-living list that likely just goes on and on… | There's always something else to monitor… |
| 7 | Secrets approach: **External Secrets, backed by 1Password (or another easily spun-up vault)** | sealed secrets / scoped plain secrets | External Secrets gives the flexibility to choose different back ends and allows us to have RBAC for secrets | |
| 8 | GPU instance type: **Tesla V100 16GB spot (intended); RTX 6000 Ada on-demand as fallback** | H200 / H100 / RTX PRO 6000 / L40S / RTX A6000 | The V100 spot is way cheaper ($0.128/h) and I'm trying to minimize credit use — but we should be ready to be flexible | V100 spot capacity isn't there, or Volta support / 16GB fit fails on GPU day → fall back to the RTX 6000 Ada (cheapest modern option, $1.622/h); A6000 is the same 48GB for less ($0.897/h) if cost still pinches |
| 9 | Node OS image: Ubuntu (**leaning**, not locked) | Talos image / JupyterLab image | | |
| 10 | CPU instance type: **CPU.4V.16G** | | It's the older model of cheapest CPU instance. We don't need much CPU for the control plane in this demo, so this is more than sufficient while staying off the newer-model CPUs customers will more likely want to use | |
| 11 | Cluster creation: **Custom Cluster API infrastructure provider for Verda** (kubebuilder, per the CAPI book), wired to the Verda Go SDK | Hand-rolled kubeadm install scripts (original plan) | It's an excuse to help maintain my cluster-api-provider skills, but also demonstrate some of my background | Too much to do on top of the other goals |
