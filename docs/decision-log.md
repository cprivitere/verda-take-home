# Decision log

One row per real decision. This log is also the review-round prep: the
review probes design choices, so keep the *why* honest and current.
Rows are filled only when Chris makes the call — research briefs live
in the goal files, not here.

| # | Decision | Alternatives considered | Why | What would change my mind |
|---|---|---|---|---|
| 1 | Kubernetes distro: TBD | k3s / RKE2 / kubeadm | | |
| 2 | GitOps tool: TBD | Argo CD / Flux | | |
| 3 | GPU stack: TBD | GPU Operator (full) / GPU Operator with host driver / manual driver + standalone device plugin / DRA variants | | |
| 4 | GPU workload: TBD | small LLM inference / CV inference / CUDA sample | | |
| 5 | Observability: TBD | kube-prometheus-stack + DCGM exporter / vanilla manifests | | |
| 6 | First alert: TBD | GPU memory saturation / pod failure / node not ready | | |
| 7 | Secrets approach: TBD | sealed secrets / external secrets / scoped plain secrets | | |
| 8 | GPU instance type: **RTX 6000 Ada** | H200 / H100 / RTX PRO 6000 / L40S | It's the cheapest, and I'm trying to minimize credit use and not use more attractive GPUs | If I have time to properly implement scale-up on demand, I'd switch to Tesla V100 spot instances — way cheaper still |
| 9 | Node OS image: Ubuntu (**leaning**, not locked) | Talos image / JupyterLab image | | |
| 10 | CPU instance type: TBD | | | |
