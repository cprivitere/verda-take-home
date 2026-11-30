# Access instructions

## Cluster

- **Management cluster:** `verda-mgmt` runs on Verda and manages both
  itself and `verda-demo`. Get the workload cluster's kubeconfig from
  it with `clusterctl get kubeconfig verda-demo` (or ask me for the
  admin kubeconfig used throughout the build).
- **Nodes (verda-demo):** control plane `10.0.0.10`, CPU worker
  `10.0.0.3`, GPU worker `10.0.0.1` — all on the provider-created
  private network; the apiserver is reached through the proxy
  instance's public address on :6443, which the kubeconfig already
  points at.

## GPU workload

- **What it is:** vLLM serving Qwen2.5-7B-Instruct (chat + tool
  calling) on the GPU node, exposed through the Cilium Gateway.
- **Front door:** `http://95.133.255.85:8000`
  The workload requires its API key, sent as
  `Authorization: Bearer <key>`. The key itself is in the
  submission email — it is deliberately not in this repo.
  Try it: `GET /v1/models`, then `POST /v1/chat/completions`.
  Without the key you get a 401 — that is the intended behavior.
- **Fallback path:** `kubectl -n default port-forward svc/llm-chat
  8000:8000`, then the same endpoints on `localhost:8000` (the API
  key still applies).
- **Verify it's on the GPU:** the Grafana GPU dashboard (below) shows
  utilization / memory climbing while a completion runs, and
  `kubectl describe node <gpu-node>` shows `nvidia.com/gpu`
  allocatable consumed by the llm-chat pod.

## Grafana

- **Access:** `kubectl -n monitoring port-forward
  svc/kube-prometheus-stack-grafana 3000:80`, then
  http://localhost:3000 — user `admin`, password `verda-demo`
  (a deliberate, documented demo credential).
- **Dashboard:** the GPU dashboard provisioned from this repo
  (`gitops/monitoring-extras`) — DCGM GPU utilization, temperature,
  framebuffer memory, and board power for the GPU node, alongside
  the workload panels. The stock kube-prometheus-stack dashboards
  (Kubernetes / Compute Resources and friends) are there too.
- **Alerts:** `LLMChatUnavailable` (workload down 5m),
  `GPUHighTemperature`, and `DCGMExporterDown` deliver to a public
  ntfy topic — subscribe at
  https://ntfy.sh/verda-demo-alerts-dc099001dc9a7553 to watch them.
  Scaling the workload to zero from git fires the first one within
  about six minutes; that fire/resolve cycle is the requirement-4
  proof and is safe to repeat.
