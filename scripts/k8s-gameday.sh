#!/usr/bin/env bash
# Game days on Kubernetes. The agent is switched to the model path (mock model, no key needed), then
# scripts/gameday_gateway_down.py runs baseline / fault / recovery. The agent goes back to offline mode
# afterwards, whatever the result.
#   SCENARIO=down  LiteLLM scaled to 0                                  (make k8s-gameday)
#   SCENARIO=slow  LiteLLM replaced by a pod that accepts and never answers   (make k8s-gameday-slow)
set -euo pipefail
NS="${NS:-claimpilot}"
CHART="${CHART:-deploy/helm/claimpilot}"
PORT="${GAMEDAY_PORT:-18090}"
MODEL="${GAMEDAY_MODEL:-triage-writer-mock}"
SCENARIO="${SCENARIO:-down}"
HOLE=gateway-blackhole

# A "hung gateway": same labels as LiteLLM, so the Service routes to it and the network policies allow it.
BLACKHOLE_PY='import socket,time
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1); s.bind(("",4000)); s.listen(128)
held=[]
while True:
    c,_=s.accept(); held.append(c)'

restore_offline() {
  [ -n "${PF:-}" ] && kill "$PF" 2>/dev/null || true
  kubectl -n "$NS" delete pod "$HOLE" --ignore-not-found --wait=false >/dev/null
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

STOP="kubectl -n $NS scale deploy/litellm --replicas=0 && kubectl -n $NS wait --for=delete pod -l app.kubernetes.io/component=litellm --timeout=120s"
START="kubectl -n $NS scale deploy/litellm --replicas=1 && kubectl -n $NS rollout status deploy/litellm --timeout=300s"
if [ "$SCENARIO" = "slow" ]; then
  OVR='{"spec":{"automountServiceAccountToken":false,"securityContext":{"runAsNonRoot":true,"runAsUser":1000,"seccompProfile":{"type":"RuntimeDefault"}},"containers":[{"name":"'$HOLE'","image":"claimpilot/agent:dev","imagePullPolicy":"IfNotPresent","command":["python","-c",'"$(printf '%s' "$BLACKHOLE_PY" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')"'],"securityContext":{"allowPrivilegeEscalation":false,"readOnlyRootFilesystem":true,"capabilities":{"drop":["ALL"]}}}]}}'
  FAULT="$STOP && kubectl -n $NS run $HOLE --restart=Never --image=claimpilot/agent:dev --labels=app.kubernetes.io/part-of=claimpilot,app.kubernetes.io/component=litellm --overrides='$OVR' && kubectl -n $NS wait --for=condition=Ready pod/$HOLE --timeout=120s"
  RESTORE="kubectl -n $NS delete pod $HOLE --wait=true && $START"
else
  FAULT="$STOP"
  RESTORE="$START"
fi

AGENT_URL="http://localhost:$PORT" GAMEDAY_TARGET="kubernetes (kind)" GAMEDAY_SCENARIO="$SCENARIO" \
FAULT_CMD="$FAULT" RESTORE_CMD="$RESTORE" python3 scripts/gameday_gateway_down.py
