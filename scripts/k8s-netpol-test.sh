#!/usr/bin/env sh
# Proves the NetworkPolicies are enforced, not just declared: each forbidden flow must fail,
# each allowed flow must work. Exit 1 on the first surprise.
#   make k8s-netpol-test        (namespace defaults to claimpilot)
NS="${NS:-claimpilot}"
fail=0

probe() { # probe <deployment> <host> <port>  -> 0 if a TCP connection opens within 3 s
  kubectl -n "$NS" exec "deploy/$1" -- python -c \
    "import socket,sys; socket.create_connection(('$2',$3),3); sys.exit(0)" >/dev/null 2>&1
}

expect() { # expect allowed|blocked <from> <host> <port> <why>
  if probe "$2" "$3" "$4"; then got=allowed; else got=blocked; fi
  if [ "$got" = "$1" ]; then echo "PASS  $2 -> $3:$4 $got   ($5)"; else echo "FAIL  $2 -> $3:$4 $got, expected $1   ($5)"; fail=1; fi
}

expect allowed agent      claims-mcp    8080 "copilot uses the claims connector"
expect allowed agent      warehouse-mcp 5000 "copilot uses the warehouse connector"
expect allowed claims-mcp legacy-api    8000 "connector reads the legacy API"
expect blocked agent      postgres      5432 "copilot never touches the database directly"
expect blocked agent      legacy-api    8000 "copilot only reaches the legacy system through MCP"
expect blocked claims-mcp postgres      5432 "claims connector has no database access"
expect blocked legacy-api claims-mcp    8080 "no traffic back up the chain"

# A pod with no role at all reaches nothing.
if kubectl -n "$NS" run netpol-intruder --rm -i --restart=Never --quiet \
     --image="${PROBE_IMAGE:-postgres:16-alpine}" --image-pull-policy=IfNotPresent \
     --overrides='{"spec":{"securityContext":{"runAsNonRoot":true,"runAsUser":70}}}' \
     -- pg_isready -h postgres -t 4 >/dev/null 2>&1; then
  echo "FAIL  unlabelled pod -> postgres:5432 allowed, expected blocked"; fail=1
else
  echo "PASS  unlabelled pod -> postgres:5432 blocked   (default deny)"
fi

[ "$fail" -eq 0 ] && echo "Network policies enforced." || echo "Network policies NOT as designed."
exit "$fail"
