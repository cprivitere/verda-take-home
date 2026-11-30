#!/usr/bin/env bash
# Builds reviewer.kubeconfig — one file, two contexts (verda-demo
# and verda-mgmt) — from your admin kubeconfigs, using the
# read-only reviewer ServiceAccount from reviewer-access.yaml.
#
# Prereqs:
#   * reviewer-access.yaml applied to both clusters
#     (kubectl apply -f reviewer-access.yaml, once per cluster)
#   * the admin kubeconfigs for both clusters, e.g. from
#     clusterctl get kubeconfig <name>
#
# Usage:
#   bash make-reviewer-kubeconfig.sh <demo-admin-kubeconfig> <mgmt-admin-kubeconfig>
#
# The token never leaves this machine: it is read from each
# cluster and written straight into reviewer.kubeconfig, which
# is the file attached to the submission email.
set -euo pipefail

DEMO_SERVER="https://95.133.255.226:6443"
MGMT_SERVER="https://95.133.255.219:6443"
OUT="reviewer.kubeconfig"

add_cluster() {
  # $1 context name, $2 server, $3 admin kubeconfig
  local name="$1" server="$2" admin="$3"
  local token ca
  token="$(kubectl --kubeconfig="$admin" -n kube-system get secret reviewer-token -o jsonpath='{.data.token}' | base64 -d)"
  ca="$(kubectl --kubeconfig="$admin" config view --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')"
  kubectl config --kubeconfig="$OUT" set-cluster "$name" --server="$server" --certificate-authority=<(echo "$ca" | base64 -d) --embed-certs=true >/dev/null
  # One user entry per cluster: the two clusters' reviewer
  # tokens differ, so a shared user name would keep only the
  # last token written and strand the other context.
  kubectl config --kubeconfig="$OUT" set-credentials "reviewer-$name" --token="$token" >/dev/null
  kubectl config --kubeconfig="$OUT" set-context "$name" --cluster="$name" --user="reviewer-$name" >/dev/null
  echo "added context: $name"
}

rm -f "$OUT"
add_cluster verda-demo "$DEMO_SERVER" "$1"
add_cluster verda-mgmt "$MGMT_SERVER" "$2"
kubectl config --kubeconfig="$OUT" use-context verda-demo >/dev/null
echo "wrote $OUT (contexts: verda-demo, verda-mgmt; users: reviewer-verda-demo, reviewer-verda-mgmt; read-only)"
