GITHUB_USER ?= AndreAnand
REPOS := claimpilot-legacy claimpilot-discovery claimpilot-mcp
SMOKE_IMAGE := claimpilot/claims-mcp:dev
.PHONY: help bootstrap clone up down reset logs ps smoke discover db-tools

help:           ## list targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-12s %s\n", $$1, $$2}'

bootstrap:      ## first run: create .env from the example
	@test -f .env || (cp .env.example .env && echo "created .env (local demo values)")

clone:          ## clone the sibling repos next to this one
	@for r in $(REPOS); do test -d ../$$r || git clone https://github.com/$(GITHUB_USER)/$$r.git ../$$r; done

up: bootstrap   ## build and start the stack (postgres, seed, legacy-api, claims-mcp, warehouse-mcp)
	docker compose up -d --build
	@./scripts/wait-for.sh http://localhost:8000/health http://localhost:8080/mcp http://localhost:5000/
	@echo ""
	@echo "  Legacy API      http://localhost:8000/health"
	@echo "  Back-office     http://localhost:8000/backoffice   (gestionnaire / demo)"
	@echo "  claims MCP      http://localhost:8080/mcp          (Bearer MCP_AUTH_TOKEN)"
	@echo "  warehouse MCP   http://localhost:5000/mcp"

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
