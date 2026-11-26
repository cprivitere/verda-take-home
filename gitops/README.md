# gitops/

GitOps configuration (Argo CD Applications / Flux Kustomizations — TBD,
see `docs/decision-log.md`).

Structure mirrors what it deploys:
- platform components from `../platform`
- the GPU workload from `../workload`

The brief requires demonstrating a change moving from Git into the cluster —
note one concrete example in `docs/operations.md` when it happens.
