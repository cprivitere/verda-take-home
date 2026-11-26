# workload/

The GPU workload: real GPU work (TBD — small LLM inference is the leading
candidate), deployed and updated through Kubernetes, never by hand on the
node. Requests `nvidia.com/gpu` resources; the scheduling behaviour while no
GPU node exists yet is itself material for `docs/operations.md`.
