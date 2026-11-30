# Access instructions

## Cluster

- **Management cluster:** `verda-mgmt` runs on Verda and manages both itself and `verda-demo`.
- **Kubeconfig:** `reviewer.kubeconfig` is attached to the submission email — one file, two contexts (`verda-demo` and
  `verda-mgmt`). It uses a read-only `reviewer` ServiceAccount (manifest:
  [reviewer-access.yaml](../scripts/reviewer-access.yaml)): it can inspect everything described here and change nothing,
  and it has no access to Secrets. The admin kubeconfig is deliberately not shared — on verda-mgmt it could read the
  provider's Verda API credential, which makes it a cloud-account key, not just a cluster key. The reviewer account is
  deleted when the demo is torn down.

Every instance has both a private address on its cluster's provider-created network and a public address. All of them:

**verda-demo** (the workload cluster):

| Instance       | Private IP | Public IP      | What the public address is for                                                                     |
| -------------- | ---------- | -------------- | -------------------------------------------------------------------------------------------------- |
| Endpoint proxy | 10.0.0.2   | 95.133.255.226 | The Kubernetes API endpoint on :6443 — the kubeconfig points here                                  |
| Control plane  | 10.0.0.10  | 95.133.255.240 | Assigned, but the apiserver is reached through the proxy, not directly                             |
| CPU worker     | 10.0.0.3   | 95.133.255.85  | The workload front door on :8000, Grafana on :3000, and the chat UI on :8443 (the Cilium Gateways) |
| GPU worker     | 10.0.0.1   | 95.133.255.42  | Assigned; the workload is reached through the front door, not here                                 |

**verda-mgmt** (the management cluster):

| Instance       | Private IP | Public IP      | What the public address is for                       |
| -------------- | ---------- | -------------- | ---------------------------------------------------- |
| Endpoint proxy | 10.0.0.2   | 95.133.255.219 | The management cluster's API endpoint on :6443       |
| Control plane  | 10.0.0.10  | 95.133.255.230 | Assigned; the apiserver is reached through the proxy |
| Worker         | 10.0.0.1   | 95.133.255.40  | Assigned; nothing is exposed here                    |

## GPU workload

- **What it is:** vLLM serving Qwen2.5-7B-Instruct (chat + tool calling) on the GPU node, exposed through the Cilium
  Gateway.
- **How to Access:** `https://llm.figarocastle.org:8000` The name is published by external-dns (in this repo) to the CPU
  worker's public address, 95.133.255.85, which also works directly. HTTPS is terminated at the Gateway with a Let's
  Encrypt certificate for the service names, issued and renewed by cert-manager (in this repo). If you'd like to hit the
  llm endpoint directly, you will need to use an API key, sent as `Authorization: Bearer <key>`. The key itself is in the
  submission email. However you can just use the chat interface (below) instead.
- **Verify it's on the GPU:** the Grafana GPU dashboard (below) shows utilization / memory climbing while a completion
  runs, and `kubectl describe node <gpu-node>` shows `nvidia.com/gpu` allocatable consumed by the llm-chat pod.

## Chat UI

- **What it is:** a Gradio front end for the same vLLM service, for trying the model in a browser instead of with curl. It
  has its own Cilium Gateway (chat-gateway) on :8443 and the same Let's Encrypt certificate as the other names.
- **Access:** <https://chat.figarocastle.org:8443> — There is no login.

## Grafana

- **What it is:** the Grafana instance provisioned by the kube-prometheus-stack Helm chart (in this repo) on the CPU
  worker, with the GPU dashboard added from this repo (`platform/monitoring-extras`).
- **Access:** <https://grafana.figarocastle.org:3000> Grafana has its own Cilium Gateway
  (grafana-gateway) on :3000; its login is the gate, and no kubeconfig is needed.
- **Dashboard:** the GPU dashboard provisioned from this repo (`platform/monitoring-extras`) — DCGM GPU utilization, temperature,
  framebuffer memory, and board power for the GPU node, alongside the workload panels. The stock kube-prometheus-stack
  dashboards (Kubernetes / Compute Resources and friends) are there too.

## Alerts

- **What it is:** Three configured alerts alongside some other default alerts: `LLMChatUnavailable` (workload down 5m),
  `GPUHighTemperature`, and `DCGMExporterDown`.
- **Live feed:** https://ntfy.sh/verda-demo-alerts-dc099001dc9a7553 — Alertmanager delivers firing and resolved alerts
  here. Anyone holding the topic name can read it; the unguessable suffix is the only access control, which is a
  deliberate demo tradeoff. The topic is abandoned after the review.
- **Prometheus and Alertmanager are not exposed.** Grafana is their public face (it reads Prometheus as a datasource),
  and Alertmanager's API can silence alerts, so it stays in-cluster on purpose.
