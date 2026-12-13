# ClaimPilot: portfolio plan

> A claims-triage copilot for a fictional motor insurer, built the way a Forward Deployed Engineer runs a real engagement: **Discover → Connect → Build → Ship → Prove → Hand off**.
> All data is synthetic. "Atlas Assurances" and its systems are invented.

## 1. Objective

Show, with running code and decision records, that I can:

1. Learn an unfamiliar customer environment quickly (Discover).
2. Connect AI agents to legacy systems safely (Connect).
3. Build a useful agent with the current Claude toolchain (Build).
4. Deploy it into "customer" infrastructure with Kubernetes (Ship).
5. Prove quality, safety and cost with evals, red-teaming and tracing (Prove).
6. Hand it over so another team can run it (Hand off).

**Audiences:** hiring managers for AI delivery and engineering-manager roles (decisions, governance, ROI) and technical interviewers (code depth, tests, architecture).

## 2. The fictional engagement

| Item | Value |
|---|---|
| Customer | Atlas Assurances, a French motor insurer (fictional) |
| Problem | Handlers spend about 40 minutes gathering information before triaging a new claim |
| Goal | A triage note in under 2 minutes, with sources; the human decides |
| Constraints | Read-only access to the legacy system; personal data minimised; EU hosting; every agent action traceable |
| Customer systems (simulated) | "SinistraNet", a legacy claims API with French field names, a back-office UI, a Postgres data warehouse, partner-garage web pages, procedure documents |

## 3. Repositories

| Repo | Stage | Purpose |
|---|---|---|
| `claimpilot-platform` | All | Hub: this plan, ADRs, security reviews, Docker Compose stack, later kind/Helm |
| `claimpilot-legacy` | (customer) | The simulated customer world: legacy API, back-office UI, warehouse, documents |
| `claimpilot-discovery` | 1 Discover | Knowledge pack: document conversion, API gap analysis, garage-page extraction, Playwright exploration playbook |
| `claimpilot-mcp` | 2 Connect | MCP servers: `claims` (FastMCP, anti-corruption layer over the legacy API) and `warehouse` (MCP Toolbox, curated SQL) |
| `claimpilot-agent` | 3 Build | Copilot API + UI, triage Skill, LiteLLM gateway (Sprint 2 ✅) |
| `claimpilot-evals` | 5 Prove | Golden set, Promptfoo + DeepEval, red-team, CI gate (Sprint 3 ✅) |
| `claimpilot-qa-agent` | Differentiator | Agent that turns specs into Playwright tests for ClaimPilot itself |

## 4. Sprints

| Sprint | Stage | Deliverables | Showcase evidence |
|---|---|---|---|
| **1 ✅** | Discover + Connect | legacy, discovery and mcp repos; Compose stack; ADRs 0001–0004 | `make up` works; knowledge pack; API gap report; MCP tools tested; connector security reviews |
| **2 ✅** | Build | `claimpilot-agent`: rules in code, Claude via LiteLLM, guard, code-owned Security alerts, UI; simulator fix (ST-04) | Demo: claim ID → cited note; Sprint 1 gap (injection not reported) closed; 17/17 smoke |
| **3 ✅** | Prove | `claimpilot-evals`: 85-case golden set (independent oracle), decision eval, red team (dev + held-out), DeepEval custom metrics, Promptfoo via HTTP, CI full-stack job; OpenTelemetry → Phoenix (ADR 0008, instead of Langfuse) | 4 findings fixed with before/after reports; all gates 100 %; 18/18 smoke |
| 4 | Ship | kind cluster, Helm chart, Docker MCP Gateway, Terraform (local providers), Grafana | `make k8s-up`; dashboards; runbook game-day |
| 5 | Hand off + QA agent | Spec Kit specs, Mermaid diagrams, runbook, `claimpilot-qa-agent`, write-up and 3-minute demo video | Portfolio page + video |

## 5. Definition of done (per repo)

- [ ] Opens in a VS Code Dev Container and runs with one command
- [ ] README: why, architecture, how to run, how to test, decisions, limitations
- [ ] Tests in CI (GitHub Actions) with a status badge
- [ ] `CLAUDE.md` describing how Claude Code should work in the repo
- [ ] Security notes: what it reads, what it writes, credentials, logging
- [ ] No real personal data; all secrets come from `.env` and never get committed

## 6. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Scope creep across 7 repos | Sprint gates: no new repo before the previous sprint's evidence exists |
| API costs | Haiku for development, Sonnet for demos, LiteLLM budgets; a local-model fallback for reviewers |
| Tool churn (SDK changes) | Pinned versions, a smoke test per integration, ADR when changing |
| "Demo-ware" perception | Evals, red-team and tracing are first-class sprints, not extras |

## 7. Talking points this enables

- Anti-corruption layer: French legacy schema → clean English domain model at the MCP boundary.
- Curated SQL (Toolbox) instead of open SQL: what the security team approves is a YAML file.
- Untrusted content: a planted prompt injection in a garage quote, found by red-teaming, fixed in code.
- Compose first, Kubernetes when it adds value: an ADR, not a default.
