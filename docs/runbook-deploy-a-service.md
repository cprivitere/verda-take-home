# Runbook: deploy a new service

How a new service gets onto this platform. Everything goes through git; Flux applies it. Nothing is created by hand in
the cluster except Secrets, which are out-of-band by design.

## Before you start

You need: a container image, the port it listens on, and a health path if it has one. Decide two things: public or
cluster-only, and its own namespace or `default`. Applications live under `apps/`; the platform's own components
(operators, monitoring, DNS, certificates) live under `platform/`, in sets wired the same way (step 3).

## Steps

1. Create a directory under `apps/` named for the service, holding its manifests and a `kustomization.yaml`:
   - A Deployment: one replica unless it can run more, a readiness probe on its health path. If it holds an exclusive
     resource (the GPU), set `strategy: Recreate` — a rolling update deadlocks against itself.
   - A ClusterIP Service on its port.
   - A CiliumNetworkPolicy in the house shape (`apps/llm-chat/llm-chat-networkpolicy.yaml` is the worked example): ingress
     from the `ingress` and `host` entities to its port; egress to DNS, plus only what the service actually calls.
2. If it gets its own namespace, the Namespace object goes in the same directory, with the Pod Security Standards
   baseline labels every namespace here carries. A set's objects need their Namespace created by that same set — a
   namespace made by hand masks the gap until a fresh bootstrap fails.
3. Add its Flux Kustomization definition in `clusters/verda-demo/`, named for the service: path `./apps/<service>`,
   `prune: true`, sourceRef `flux-system`. If its kinds depend on CRDs installed by a Helm chart, it needs its own set
   ordered behind that chart's set with `dependsOn` — a CRD consumer cannot share an apply with the HelmRelease that
   creates its kind.
4. Commit and push. Reconcile: `flux reconcile ks flux-system`. Watch the new Kustomization and the pods:
   `kubectl get ks <service>`, `kubectl get pods -A`.
5. Prove it through its route (below), not by curling the pod. The NetworkPolicy drops direct pod access on purpose;
   that drop is a security property, not an obstacle.

## Making it public

6. Give it its own Gateway — one Gateway per service, on its own port (8000 is the LLM API, 3000 is Grafana, 8443 is
   the chat UI; pick the next free one). The listener is HTTPS with `certificateRefs` pointing at the `demo-tls`
   Secret, like `apps/llm-chat/gateway.yaml`. Two services sharing one Gateway took turns answering each other's ports once;
   `docs/operations.md` has the incident.
7. Its HTTPRoute is pinned with `sectionName` to its listener. An unpinned route attaches to every listener on its
   Gateway.
8. A new DNS name is two one-line edits:
   - add the name to the DNSEndpoint in `platform/external-dns-records/dnsendpoint.yaml` — external-dns publishes it to
     Cloudflare;
   - add the name to the Certificate's `dnsNames` in `platform/cert-manager-issuers/certificate.yaml` — cert-manager reissues the
     certificate with the name on it. Wait for both: the Certificate reads Ready, and the name resolves from the
     authoritative nameserver.
9. Prove it from outside the cluster: `curl https://<name>.figarocastle.org:<port>/` and check the service's own
   response (or its auth response). The public address is Verda fabric NAT to the gateway node; every Gateway port bound
   there so far is forwarded.

## Platform rules, and why

- Git is the change mechanism. `kubectl` edits to managed objects are reverted by Flux — that reversion is itself used
  as a proof in this repo.
- Secrets are created out-of-band and never committed. The Cloudflare tokens, the vLLM API key, and the ACME account key
  all live this way. (Grafana's password and the ntfy topic are deliberate, documented demo exceptions — see
  `docs/access.md`.)
- There is one GPU, and llm-chat holds it. A GPU service waits, or llm-chat scales to zero, or GPU sharing
  (time-slicing) is enabled on the GPU Operator. Pick consciously; the scheduler will not pick for you.

## Rollback

`git revert` the service's commits and reconcile. `prune` removes what its set created. To pull a service back from
public exposure without stopping it, revert only the Gateway, route, DNSEndpoint, and Certificate edits — the workload
keeps running, cluster-only.
