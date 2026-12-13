# ClaimPilot: an FDE engagement, in code

![ci](https://github.com/AndreAnand/claimpilot-platform/actions/workflows/ci.yml/badge.svg)

**ClaimPilot** is a claims-triage copilot for a fictional French motor insurer, built the way a Forward Deployed Engineer runs a real customer engagement:

**Discover → Connect → Build → Ship → Prove → Hand off**

This is the **hub** repo: plan, decisions, security reviews and the one-command local platform. All data is synthetic.

## Why this project

| Problem (simulated) | Goal | Constraints |
|---|---|---|
| Handlers spend ~40 min gathering data before triaging a claim | A cited triage note in < 2 min; the human decides | Read-only legacy access · personal data minimised · every agent action traceable |

## Repositories

| Repo | Stage | Status |
|---|---|---|
| **claimpilot-platform** (this) | hub | Sprint 1–2 ✅ |
| [claimpilot-legacy](../claimpilot-legacy) | simulated customer | Sprint 1 ✅ |
| [claimpilot-discovery](../claimpilot-discovery) | 1 Discover | Sprint 1 ✅ |
| [claimpilot-mcp](../claimpilot-mcp) | 2 Connect | Sprint 1 ✅ |
| [claimpilot-agent](../claimpilot-agent) | 3 Build | Sprint 2 ✅ |
| claimpilot-evals | 5 Prove | Sprint 3 |
| Kubernetes (kind + Helm), gateway | 4 Ship | Sprint 4 |
| claimpilot-qa-agent, runbook, write-up | 6 Hand off | Sprint 5 |

## Sprint 2 highlights (Build)

- **The copilot:** a handler enters a claim number at http://localhost:8090 and gets a cited triage note.
- **Decide in code, write with the model, guard the output** (ADR 0005): procedure rules and quote arithmetic are code with tests; Claude only writes; a guard rejects contradictory or unsafe drafts and falls back to a deterministic note.
- **Sprint 1 gap closed:** the baseline run resisted the planted injection but did not report it. The **Security alerts** section is now written by code, so it is always reported.
- **Model gateway** (ADR 0006): LiteLLM routes model names to providers with fallbacks; a hostile mock model proves the guard works without any API key.
- **Runs with or without a key:** `LLM_MODE=offline` (default) or `make llm-on`.
- **17/17 smoke checks**, 28 agent tests; 61 real claims triaged with the guard passing on all.

## Sprint 1 highlights

- **20 API gaps found automatically** by comparing the customer's 2021 doc with the live API (2 high: date format, undocumented IBAN field).
- **Anti-corruption layer** in the MCP server: French legacy schema → English domain model, ISO dates, personal data dropped, open enums.
- **Curated SQL, not open SQL:** warehouse access is three reviewed queries in a YAML file, enforced by policy-as-code tests and a read-only role.
- **Planted prompt injection** in a garage quote (claim with fraud score 55) is detected and flagged at the connector; it becomes the headline red-team case in Sprint 3.
- **Audit log** of every tool call; bearer auth on the MCP endpoint; Toolbox host/origin allow-lists.
- **30 tests** across the repos, a **9-check smoke test** through the real MCP protocol, four **ADRs**, connector **security reviews**.

## Quick start

Prerequisites: Docker Desktop, Git, VS Code, `make` (Windows: use WSL2).

```bash
mkdir claimpilot && cd claimpilot
# put (or git clone) the five repos here, side by side, then:
cd claimpilot-platform
make up        # postgres, seed, legacy-api, claims-mcp, warehouse-mcp
make smoke     # 17/17 checks: MCP protocol + gateway + copilot
code claimpilot.code-workspace
```

| Service | URL |
|---|---|
| Legacy API | http://localhost:8000/health |
| Back-office | http://localhost:8000/backoffice (gestionnaire / demo) |
| claims MCP | http://localhost:8080/mcp (Bearer `MCP_AUTH_TOKEN` from `.env`) |
| warehouse MCP | http://localhost:5000/mcp |
| LiteLLM gateway | http://localhost:4000 (Bearer `LITELLM_MASTER_KEY`) |
| **ClaimPilot copilot** | **http://localhost:8090** |

Then follow the hands-on labs: [Sprint 1](docs/LAB-SPRINT-1.md) · [Sprint 2](docs/LAB-SPRINT-2.md).

## Documents

- [Plan and sprints](docs/PLAN.md)
- [Architecture](docs/architecture.md)
- ADRs: [0001 repos](docs/adr/0001-separate-repos-with-a-hub.md) · [0002 legacy simulator](docs/adr/0002-python-legacy-simulator.md) · [0003 curated SQL](docs/adr/0003-curated-sql-via-toolbox.md) · [0004 Compose then Kubernetes](docs/adr/0004-compose-first-kubernetes-later.md) · [0005 decide in code](docs/adr/0005-decide-in-code-write-with-the-model.md) · [0006 LLM gateway](docs/adr/0006-llm-gateway-litellm.md)
- [Connector security reviews](docs/security/connector-reviews.md)

## Make targets

`make help` lists them: `up`, `down`, `reset`, `logs`, `ps`, `smoke`, `discover`, `db-tools`, `clone`, `llm-on`, `llm-off`.
