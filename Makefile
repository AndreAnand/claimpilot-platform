GITHUB_USER ?= AndreAnand
REPOS := claimpilot-legacy claimpilot-discovery claimpilot-mcp claimpilot-agent claimpilot-evals
SMOKE_IMAGE := claimpilot/claims-mcp:dev
.PHONY: help bootstrap clone up down reset logs ps smoke discover db-tools llm-on llm-off evals promptfoo golden traces \
        k8s-up k8s-images k8s-install k8s-smoke k8s-netpol-test k8s-ui k8s-down gameday k8s-gameday gameday-slow k8s-gameday-slow

help:           ## list targets
	@grep -E '^[a-z0-9-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-12s %s\n", $$1, $$2}'

bootstrap:      ## first run: create .env from the example
	@test -f .env || (cp .env.example .env && echo "created .env (local demo values)")

clone:          ## clone the sibling repos next to this one
	@for r in $(REPOS); do test -d ../$$r || git clone https://github.com/$(GITHUB_USER)/$$r.git ../$$r; done

up: bootstrap   ## build and start the stack (postgres, seed, legacy-api, claims-mcp, warehouse-mcp, litellm, agent)
	docker compose up -d --build
	@./scripts/wait-for.sh http://localhost:8000/health http://localhost:8080/mcp http://localhost:5000/ http://localhost:4000/health/liveliness http://localhost:8090/health http://localhost:6006/
	@echo ""
	@echo "  Legacy API      http://localhost:8000/health"
	@echo "  Back-office     http://localhost:8000/backoffice   (gestionnaire / demo)"
	@echo "  claims MCP      http://localhost:8080/mcp          (Bearer MCP_AUTH_TOKEN)"
	@echo "  warehouse MCP   http://localhost:5000/mcp"
	@echo "  LiteLLM gateway http://localhost:4000             (Bearer LITELLM_MASTER_KEY)"
	@echo "  ClaimPilot      http://localhost:8090             <- the copilot"
	@echo "  Phoenix traces  http://localhost:6006             (project: claimpilot)"

down:           ## stop the stack (keeps data)
	docker compose down

reset:          ## stop and delete data, then start fresh
	docker compose down -v
	$(MAKE) up

logs:           ## follow logs (audit lines from claims-mcp included)
	docker compose logs -f --tail=50

ps:
	docker compose ps

smoke: ## end-to-end checks through the MCP protocol (stack must be up)
	docker run --rm --network claimpilot_default --env-file .env \
	  -v "$(CURDIR)/scripts:/scripts:ro" $(SMOKE_IMAGE) python /scripts/smoke.py

discover:       ## run the Discover stage against the running stack
	$(MAKE) -C ../claimpilot-discovery discover

db-tools:       ## start Adminer on http://localhost:8081 (server: postgres)
	docker compose --profile tools up -d adminer

llm-on:         ## switch the copilot to Claude (needs ANTHROPIC_API_KEY in .env)
	@grep -q '^ANTHROPIC_API_KEY=.\+' .env || (echo "Set ANTHROPIC_API_KEY in .env first" && exit 1)
	@grep -q '^LLM_MODE=' .env && sed -i 's/^LLM_MODE=.*/LLM_MODE=llm/' .env || echo "LLM_MODE=llm" >> .env
	docker compose up -d litellm agent

llm-off:        ## back to the deterministic writer (no model calls)
	@grep -q '^LLM_MODE=' .env && sed -i 's/^LLM_MODE=.*/LLM_MODE=offline/' .env || echo "LLM_MODE=offline" >> .env
	docker compose up -d agent

evals:          ## Sprint 3: all eval gates (pytest, DeepEval, decision eval, red team) -> ../claimpilot-evals/reports
	UID=$$(id -u) GID=$$(id -g) docker compose --profile evals run --rm --build evals

promptfoo:      ## Sprint 3: Promptfoo on the golden set via the live API (summary in reports/)
	UID=$$(id -u) GID=$$(id -g) docker compose --profile evals run --rm promptfoo
	UID=$$(id -u) GID=$$(id -g) docker compose --profile evals run --rm --entrypoint python evals \
	  -m claimpilot_evals.promptfoo_tests --summary

golden:         ## rebuild the golden-set DRAFT from live data (review it before committing!)
	UID=$$(id -u) GID=$$(id -g) docker compose --profile evals run --rm --entrypoint python evals \
	  -m claimpilot_evals.build_golden --scan 1200 --per-category 2

traces:         ## open the tracing UI
	@echo "Open http://localhost:6006  ->  project 'claimpilot'"

# ---- Sprint 4: Kubernetes (kind + Helm). Needs: docker, kind, kubectl, helm. ADR 0009.
K8S_CLUSTER ?= claimpilot
K8S_NS ?= claimpilot
K8S_IMAGES := claimpilot/legacy:dev claimpilot/claims-mcp:dev claimpilot/agent:dev
CHART := deploy/helm/claimpilot

k8s-up: k8s-images k8s-install  ## create the kind cluster, load images, install the chart

k8s-images: bootstrap  ## build our images and load them into kind
	@kind get clusters | grep -qx $(K8S_CLUSTER) || kind create cluster --config deploy/kind/cluster.yaml
	docker compose build seed claims-mcp agent
	kind load docker-image --name $(K8S_CLUSTER) $(K8S_IMAGES)

k8s-install:    ## helm upgrade --install, then wait for the seed job and every deployment
	helm upgrade --install claimpilot $(CHART) -n $(K8S_NS) --create-namespace \
	  --set-file files.toolboxConfig=../claimpilot-mcp/toolbox/tools.yaml \
	  --set-file files.litellmConfig=../claimpilot-agent/gateway/litellm.yaml \
	  --set-file files.procedure=../claimpilot-discovery/knowledge-pack/procedure_triage_sinistres_auto.md \
	  --set-file files.smokeScript=scripts/smoke.py
	kubectl -n $(K8S_NS) wait --for=condition=complete job/seed --timeout=300s
	kubectl -n $(K8S_NS) rollout status statefulset/postgres --timeout=300s
	kubectl -n $(K8S_NS) wait --for=condition=available deploy --all --timeout=420s

k8s-smoke:      ## the smoke checks, run inside the cluster as a Helm test
	helm test claimpilot -n $(K8S_NS) --logs --timeout 5m

k8s-netpol-test: ## prove the NetworkPolicies are enforced (forbidden flows fail, allowed flows work)
	NS=$(K8S_NS) ./scripts/k8s-netpol-test.sh

k8s-ui:         ## open the copilot (8090) and Phoenix (6006) on localhost
	@echo "Copilot http://localhost:8090   Phoenix http://localhost:6006   (Ctrl+C to stop)"
	kubectl -n $(K8S_NS) port-forward svc/agent 8090:8090 & \
	kubectl -n $(K8S_NS) port-forward svc/phoenix 6006:6006

k8s-down:       ## delete the kind cluster
	kind delete cluster --name $(K8S_CLUSTER)

# ---- Sprint 4b: game day. The model gateway goes down while handlers keep triaging (docs/gamedays/).
gameday:        ## game day on Compose: stop LiteLLM mid-run, prove same decisions + template fallback
	LLM_MODE=llm LLM_MODEL=triage-writer-mock docker compose up -d litellm agent
	./scripts/wait-for.sh http://localhost:8090/health http://localhost:4000/health/liveliness
	GAMEDAY_TARGET=compose python3 scripts/gameday_gateway_down.py; rc=$$?; \
	  docker compose start litellm >/dev/null; docker compose up -d agent >/dev/null; \
	  echo "Agent back to LLM_MODE from .env"; exit $$rc

k8s-gameday:    ## the same game day on Kubernetes: scale LiteLLM to 0 and back
	NS=$(K8S_NS) CHART=$(CHART) ./scripts/k8s-gameday.sh

gameday-slow:   ## game day on Compose: replace LiteLLM by a gateway that accepts and never answers
	LLM_MODE=llm LLM_MODEL=triage-writer-mock docker compose up -d litellm agent
	./scripts/wait-for.sh http://localhost:8090/health http://localhost:4000/health/liveliness
	GAMEDAY_TARGET=compose GAMEDAY_SCENARIO=slow \
	FAULT_CMD="docker compose stop litellm && docker run -d --rm --name claimpilot-blackhole --network claimpilot_default --network-alias litellm claimpilot/agent:dev python -c 'import socket; s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind((\"\", 4000)); s.listen(128); held=[s.accept() for _ in iter(int, 1)]'" \
	RESTORE_CMD="docker rm -f claimpilot-blackhole && docker compose start litellm" \
	python3 scripts/gameday_gateway_down.py; rc=$$?; \
	  docker rm -f claimpilot-blackhole >/dev/null 2>&1; docker compose start litellm >/dev/null; \
	  docker compose up -d agent >/dev/null; echo "Agent back to LLM_MODE from .env"; exit $$rc

k8s-gameday-slow: ## the same on Kubernetes: a pod with LiteLLM's labels that never answers
	NS=$(K8S_NS) CHART=$(CHART) SCENARIO=slow ./scripts/k8s-gameday.sh

