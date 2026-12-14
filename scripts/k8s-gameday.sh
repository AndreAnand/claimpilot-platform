#!/usr/bin/env bash
# Game day on Kubernetes: switch the agent to the model path (mock model, no key needed), then run
# scripts/gameday_gateway_down.py with "scale LiteLLM to 0" as the fault. The agent is put back
# in offline mode afterwards, whatever the result.   make k8s-gameday
set -euo pipefail
NS="${NS:-claimpilot}"
CHART="${CHART:-deploy/helm/claimpilot}"
PORT="${GAMEDAY_PORT:-18090}"
MODEL="${GAMEDAY_MODEL:-triage-writer-mock}"

restore_offline() {
  [ -n "${PF:-}" ] && kill "$PF" 2>/dev/null || true
  kubectl -n "$NS" scale deploy/litellm --replicas=1 >/dev/null
  helm upgrade claimpilot "$CHART" -n "$NS" --reuse-values --set agent.llmMode=offline >/dev/null
  kubectl -n "$NS" rollout status deploy/agent --timeout=180s >/dev/null && echo "Agent back in offline mode."
}
trap restore_offline EXIT

helm upgrade claimpilot "$CHART" -n "$NS" --reuse-values --set agent.llmMode=llm --set agent.llmModel="$MODEL"
kubectl -n "$NS" rollout status deploy/agent --timeout=180s
kubectl -n "$NS" rollout status deploy/litellm --timeout=300s

kubectl -n "$NS" port-forward svc/agent "$PORT:8090" >/dev/null 2>&1 &
PF=$!
for _ in $(seq 1 30); do curl -sf "http://localhost:$PORT/health" >/dev/null && break; sleep 1; done

AGENT_URL="http://localhost:$PORT" GAMEDAY_TARGET="kubernetes (kind)" \
FAULT_CMD="kubectl -n $NS scale deploy/litellm --replicas=0 && kubectl -n $NS wait --for=delete pod -l app.kubernetes.io/component=litellm --timeout=120s" \
RESTORE_CMD="kubectl -n $NS scale deploy/litellm --replicas=1 && kubectl -n $NS rollout status deploy/litellm --timeout=300s" \
python3 scripts/gameday_gateway_down.py
