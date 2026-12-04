#!/usr/bin/env bash
# Create a 3-node cluster, deploy the chart, then delete a pod under load.
set -euo pipefail
cd "$(dirname "$0")"
export KUBECONFIG=.kubeconfig
trap 'kind delete cluster --name ds-lab >/dev/null 2>&1; rm -f .kubeconfig' EXIT

pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; exit 1; }

kind create cluster --config kind-cluster.yaml --wait 120s >/dev/null 2>&1
kubectl wait --for=condition=Ready nodes --all --timeout=120s >/dev/null
[ "$(kubectl get nodes --no-headers | grep -c ' Ready')" = 3 ] && pass "3 nodes ready" || fail "nodes"

helm install web chart --wait --timeout 4m >/dev/null
nodes=$(kubectl get pods -l app=scaled -o jsonpath='{.items[*].spec.nodeName}' | tr ' ' '\n' | sort -u | wc -l)
[ "$nodes" -ge 2 ] && pass "5 replicas spread over $nodes nodes" || fail "spread"

kubectl run client --image=curlimages/curl:8.10.1 --restart=Never --command -- sleep 600 >/dev/null
kubectl wait --for=condition=Ready pod/client --timeout=120s >/dev/null
served=$(kubectl exec client -- sh -c 'for i in $(seq 100); do curl -s scaled | grep "Server name"; done' | sort -u | wc -l)
[ "$served" = 5 ] && pass "100 requests were shared by $served pods" || fail "only $served pods answered"

kubectl exec client -- sh -c 'for i in $(seq 200); do curl -sf -m 2 --retry 2 --retry-all-errors --retry-delay 0 -o /dev/null scaled && echo ok || echo lost; sleep 0.05; done' > .load &
load=$!
sleep 2
kubectl delete "$(kubectl get pods -l app=scaled -o name | head -1)" --wait=false >/dev/null
wait $load
ok=$(grep -c ok .load || true); rm -f .load
kubectl rollout status deployment/scaled --timeout=60s >/dev/null
[ "$ok" = 200 ] && pass "pod deleted under load: $ok/200 requests succeeded (client retries on)" || fail "$ok/200"
[ "$(kubectl get deploy scaled -o jsonpath='{.status.readyReplicas}')" = 5 ] && pass "Kubernetes restored 5 replicas" || fail "replicas"

# Hostname routing needs a Gateway controller, so this part only runs when one is installed.
if command -v cloud-provider-kind >/dev/null; then
    cloud-provider-kind >/dev/null 2>&1 &
    provider=$!
    for _ in $(seq 60); do kubectl get crd httproutes.gateway.networking.k8s.io >/dev/null 2>&1 && break; sleep 1; done
    helm upgrade web chart --set gateway.enabled=true >/dev/null
    kubectl wait --for=condition=Programmed gateway/web --timeout=120s >/dev/null
    ip=$(kubectl get gateway web -o jsonpath='{.status.addresses[0].value}')
    for host in blue green; do
        for _ in $(seq 30); do
            out=$(curl -s -m 2 -H "Host: $host.demo.lab" "http://$ip" || true)
            grep -q "Server name: $host-" <<<"$out" && break
            sleep 1
        done
        grep -q "Server name: $host-" <<<"$out" && pass "$host.demo.lab reaches the $host app" || fail "route $host"
    done
    kill $provider
fi
