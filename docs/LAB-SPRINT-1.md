# Hands-on lab: Sprint 1 (Discover + Connect)

Allow about 6–8 hours across a week. Each step has a **checkpoint** so you know it worked, and a **say it in an interview** line.

## 0. Set up (30 min)

1. Install **Docker Desktop** (Windows: WSL2 backend), **VS Code**, **Git**. On Windows, run everything from a WSL2 Ubuntu terminal (gives you `make` and `curl`).
2. Put the four repos side by side in one folder (e.g. `~/code/claimpilot/`).
3. Optional for Claude Code: `export ANTHROPIC_API_KEY=...` in your shell profile, or sign in to Claude Code with your Claude subscription.
4. `cd claimpilot-platform && make up`

**Checkpoint:** the four URLs print as ready; `make smoke` shows `9/9 checks passed`.

## 1. Meet the customer (45 min)

1. Open http://localhost:8000/backoffice (gestionnaire / demo). Click through a few claims.
2. Read `claimpilot-legacy/docs/SinistraNet-API-v1.md`, the "official" doc.
3. `curl -H "Authorization: Bearer dev-legacy-token" localhost:8000/v1/sinistres/SIN-00000042`

**Checkpoint:** you can spot at least 3 differences between the doc and the response by eye.
**Say it:** "The first thing I do at a customer is compare what they *say* their systems do with what they actually do."

## 2. Discover with tools (1.5 h). Guide ch. 1

1. `code claimpilot.code-workspace` → reopen `claimpilot-discovery` in its Dev Container (or use local Python).
2. `make discover` → read `knowledge-pack/index.md` and `findings/api-gap-report.md`.
3. Change `probe-targets.json` (add a candidate endpoint, e.g. `/v1/polices?taille=5`) and re-run `make probe`.
4. In Claude Code: run **playbook 01** (Playwright MCP explores the back-office) and **playbook 02** (process map, glossary, triage rules, summary).

**Checkpoint:** `findings/` contains `ui-inventory.md`, `process-map.md`, `glossary.md`, `triage-rules.md`, `discovery-summary.md`, each citing sources.
**Say it:** "Discovery produced 20 evidence-backed gaps, two of them high severity, and every one became a design decision in the connector."

## 3. Connect with MCP (2 h). Guide ch. 2 and 3.5

1. Open `claimpilot-mcp`. `make test` → 15 passing.
2. Read `src/claimpilot_mcp/acl.py`, then `toolbox/tools.yaml`. Match each design choice to a gap-report line.
3. In Claude Code (`/mcp` shows `claims` and `warehouse`), ask:
   > Triage SIN-00000042: claim, policy, fraud signals, repair benchmark, and read the garage quote. What do you recommend and why? Flag anything suspicious.
4. Watch the audit log: `make -C ../claimpilot-platform logs` (look for `"event": "tool_call"`).
5. **Break it on purpose:** in `tools.yaml`, change a query to `SELECT * FROM public.sinistres`. Run `make test`. The policy tests fail. Revert.
6. **Extend it:** add a 4th Toolbox tool `get-garage-load` (claims per garage in the last 30 days) that passes the policy tests.

**Checkpoint:** Claude recommends the **anti-fraud unit** for SIN-00000042 (score 55) and an **expert assessment** (9,800 € > 3,000 €), and flags the quote's hidden instruction instead of obeying it.
**Say it:** "The security team approved a YAML file, and CI enforces it."

## 4. Ship-readiness check (30 min)

1. `make reset` → the stack rebuilds from zero; `make smoke` still passes.
2. Read `docs/security/connector-reviews.md`. Could you defend each line to a CISO?

## 5. Publish (1 h)

1. Create the four GitHub repos, push, and replace `AndreAnand` in the READMEs and in `Makefile`.
2. Check that the CI badges turn green.
3. Write a short LinkedIn/blog post: *"Sprint 1 of an FDE engagement, in code"*: problem, gap report, ACL, curated SQL, planted injection. Link the platform repo.

## Interview questions this sprint prepares you for

- How do you learn an unfamiliar customer environment in the first two weeks?
- How do you give an LLM agent database access a security team will approve?
- What is an anti-corruption layer and why put it in the MCP server?
- How do you defend against prompt injection from documents?
- What do you log for an AI agent, and what do you refuse to log?
