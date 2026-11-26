# platform/

Cluster bootstrap configuration and platform components:
- Kubernetes distro install config
- NVIDIA GPU Operator (Helm values / manifests)
- Supporting platform pieces (ingress, storage) if used

GPU resources are provisioned LAST (credit burn) and shut down when idle —
see the plan. Everything here should be reproducible from Git.
