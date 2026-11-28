# Summary

## What I built

TBD

## Key architectural decisions

See `decision-log.md`. Headlines: TBD

## What worked

- The full lifecycle, both directions: the provider created the
  network, subnet, endpoint proxy, control plane, and worker from
  the Cluster API manifests, and deleting the Cluster in the
  management cluster tore all of it down — verified afterwards at
  the cloud API: zero instances, zero live volumes, $0/hr running
  costs, and the VerdaCluster finalizer gone, meaning the network
  and subnet delete path ran to completion. (The OS volumes sit in
  Verda's trash, which is the platform's designed delete behavior.)

## What didn't / what I'd do differently

- The first control plane was bootstrapped by hand: a provider bug
  (an owner-reference race with KubeadmControlPlane, since fixed)
  created its instance without the bootstrap script, so the real
  CABPK bootstrap data was translated with the provider's own code
  and run on the box once to iterate. The worker — created after
  the fix — bootstrapped fully hands-off, and a from-scratch
  rebuild on the current provider is the clean end-to-end proof
  (planned as part of the dry run). Details in `operations.md`.
- The endpoint outage (HAProxy serving its stock config because
  `enable --now` never restarted it) cost the evening's longest
  debugging stretch precisely because every surface check looked
  healthy. The write-up and the prevention rules are in
  `operations.md`.

## Security & scalability considerations

- RBAC: TBD
- Secrets: TBD
- Network policies: TBD
- Workload isolation: TBD
- Scaling path (nodes, GPU scheduling/queuing, multi-tenancy, HA, upgrades): TBD

## What I would improve before production

- Log hygiene for expected transitional states: during provisioning,
  Cluster API's ClusterCache logs an ERROR ("kubeconfig secret not
  found") on every retry until the control plane creates the
  kubeconfig secret. It is expected and self-resolving, but an
  expected state should not log at error level — in production that
  noise trains operators to ignore real errors. A production service
  would treat not-yet-existing as a wait state (info level, or a
  condition), reserving ERROR for states that need a human.
- TBD

## How AI tools were used

AI-assisted engineering was used for research, boilerplate, debugging, and
iteration, per the brief's encouragement. All configuration and architecture
decisions were reviewed and are mine to explain. Specifics: TBD
(e.g., which parts were AI-drafted, what I changed and why).
