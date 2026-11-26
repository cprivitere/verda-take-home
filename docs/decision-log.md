# Decision log

One row per real decision. This log is also the review-round prep: the
review probes design choices, so keep the *why* honest and current.
Rows are filled only when Chris makes the call — research briefs live
in the goal files, not here.

| # | Decision | Alternatives considered | Why | What would change my mind |
|---|---|---|---|---|
| 1 | Kubernetes distro: **kubeadm** | k3s / RKE2 | kubeadm isn't meaningfully more complicated for this use case and guarantees we're on the full feature set of Kubernetes | I need rapid cluster liveness or more simplified management of cluster join keys |
| 2 | GitOps tool: **Flux** | Argo CD | I just prefer it and I believe it handles things better when it comes to monorepos like we're building here. I also found Kargo to have very bad scaling at CoreWeave and would like to not encourage its adoption | Argo CD has some unique advantage that arises during implementation and/or there's a desire for a GUI |
| 3 | GPU stack: TBD | GPU Operator (full) / GPU Operator with host driver / manual driver + standalone device plugin / DRA variants | | |
| 4 | GPU workload: **Small LLM chat inference example** | CV inference / CUDA sample | I'm going to try to leverage 16GB GPU nodes to keep cost down and ensure customer availability of the good GPUs | Time remains to pursue something more flashy, and inspiration strikes for what that could be |
| 5 | Observability: **kube-prometheus-stack + Grafana + DCGM via the NVIDIA GPU Operator** | vanilla Prometheus + Grafana manifests | Prometheus + Grafana is just what everyone knows; I don't see a reason to rock the boat until we get into scaling issues that require things like Thanos or VictoriaMetrics, and even then that's still just a wrapper on the basics and we're consuming them the same way for the end user | Scale, desire to adopt a pre-existing stack or SaaS product |
| 6 | First alerts: **Node health, unavailability of resources, failed rollouts** | GPU util / memory, pod failure | This is a long-living list that likely just goes on and on… | There's always something else to monitor… |
| 7 | Secrets approach: TBD | sealed secrets / external secrets / scoped plain secrets | | |
| 8 | GPU instance type: **RTX 6000 Ada** | H200 / H100 / RTX PRO 6000 / L40S | It's the cheapest, and I'm trying to minimize credit use and not use more attractive GPUs | If I have time to properly implement scale-up on demand, I'd switch to Tesla V100 spot instances — way cheaper still |
| 9 | Node OS image: Ubuntu (**leaning**, not locked) | Talos image / JupyterLab image | | |
| 10 | CPU instance type: TBD | | | |
| 11 | Cluster creation: **Custom Cluster API infrastructure provider for Verda** (kubebuilder, per the CAPI book), wired to the Verda Go SDK | Hand-rolled kubeadm install scripts (original plan) | | |
