GITHUB_USER ?= AndreAnand
REPOS := claimpilot-legacy claimpilot-discovery claimpilot-mcp claimpilot-agent claimpilot-evals
SMOKE_IMAGE := claimpilot/claims-mcp:dev
.PHONY: help bootstrap clone up down reset logs ps smoke discover db-tools llm-on llm-off evals promptfoo golden traces

help:           ## list targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-12s %s\n", $$1, $$2}'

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
