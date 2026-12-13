# ClaimPilot: an FDE engagement, in code

![ci](https://github.com/AndreAnand/claimpilot-platform/actions/workflows/ci.yml/badge.svg) ![python](https://img.shields.io/badge/python-3.12-blue) ![mcp](https://img.shields.io/badge/MCP-read--only-6f42c1) ![license](https://img.shields.io/badge/license-MIT-green) ![data](https://img.shields.io/badge/data-100%25%20synthetic-orange)

![ClaimPilot demo: claim number in, cited triage note out, every step traced](docs/demo.gif)

🌐 **[Project site](https://andreanand.github.io/claimpilot-platform/)** · 🧭 **[Engineering manager's view](docs/engineering-manager-view.md)**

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
| **claimpilot-platform** (this) | hub | Sprint 1–3 ✅ |
| [claimpilot-legacy](https://github.com/AndreAnand/claimpilot-legacy) | simulated customer | Sprint 1 ✅ |
| [claimpilot-discovery](https://github.com/AndreAnand/claimpilot-discovery) | 1 Discover | Sprint 1 ✅ |
| [claimpilot-mcp](https://github.com/AndreAnand/claimpilot-mcp) | 2 Connect | Sprint 1 ✅ |
| [claimpilot-agent](https://github.com/AndreAnand/claimpilot-agent) | 3 Build | Sprint 2 ✅ |
| [claimpilot-evals](https://github.com/AndreAnand/claimpilot-evals) | 5 Prove | Sprint 3 ✅ |
| Kubernetes (kind + Helm), gateway | 4 Ship | Sprint 4 |
| claimpilot-qa-agent, runbook, write-up | 6 Hand off | Sprint 5 |

## Sprint 4 highlights (Ship, in progress)

- **Kubernetes**: one Helm chart for the whole product on a local kind cluster (`make k8s-up`), health probes, resource limits, non-root and read-only containers, pinned images.
- **Deny-by-default networking**: the copilot cannot reach the database or the legacy API directly; only the model gateway may leave the cluster. **Proved on every PR** by `make k8s-netpol-test`, not just declared.
- **Smoke checks inside the cluster** as a Helm test. Decision record: [ADR 0009](docs/adr/0009-kubernetes-helm-network-policies.md).

## Sprint 3 highlights (Prove)

- **Evals without an API key**: 85-case golden set labelled by an independent oracle, decision eval via the live API, red team through the real pipeline, DeepEval with custom deterministic metrics, Promptfoo over HTTP. All gates at 100 %, thresholds fixed beforehand ([policy](https://github.com/AndreAnand/claimpilot-evals/blob/main/docs/eval-policy.md)).
- **Four findings, fixed, with before/after reports**: an anti-fraud routing bug shared by the agent *and* the oracle (caught only by a procedure-derived safety metric); injection detection at 25 %; a detector that scored **100 % on known attacks and 0 % on held-out ones** (blocklists overfit), replaced by an allow-list control that surfaces every attack; missing citations.
- **Tracing**: OpenTelemetry → Phoenix (:6006). Every triage is one trace; eval mismatches link to their trace id.
- **CI**: fast gates on every push; a full-stack job runs `make up`, `make smoke`, `make evals`, `make promptfoo`.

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
# put (or git clone) the six repos here, side by side, then:
cd claimpilot-platform
make up        # postgres, seed, legacy-api, claims-mcp, warehouse-mcp
make smoke     # 18/18 checks: MCP protocol + gateway + copilot + traces
make evals     # Sprint 3 eval gates (containerised)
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
| Phoenix traces | http://localhost:6006 (project `claimpilot`) |

**On Kubernetes** (needs `kind`, `kubectl`, `helm` as well):

```bash
make k8s-up            # kind cluster + images + Helm install
make k8s-smoke         # smoke checks inside the cluster
make k8s-netpol-test   # forbidden network flows fail, allowed ones work
make k8s-ui            # copilot on :8090, Phoenix on :6006
make k8s-down
```

Then follow the hands-on labs: [Sprint 1](docs/LAB-SPRINT-1.md) · [Sprint 2](docs/LAB-SPRINT-2.md) · [Sprint 3](docs/LAB-SPRINT-3.md).

## Documents

- [Plan and sprints](docs/PLAN.md)
- [Architecture](docs/architecture.md)
- ADRs: [0001 repos](docs/adr/0001-separate-repos-with-a-hub.md) · [0002 legacy simulator](docs/adr/0002-python-legacy-simulator.md) · [0003 curated SQL](docs/adr/0003-curated-sql-via-toolbox.md) · [0004 Compose then Kubernetes](docs/adr/0004-compose-first-kubernetes-later.md) · [0005 decide in code](docs/adr/0005-decide-in-code-write-with-the-model.md) · [0006 LLM gateway](docs/adr/0006-llm-gateway-litellm.md) · [0007 eval strategy](docs/adr/0007-eval-strategy.md) · [0008 tracing](docs/adr/0008-tracing-opentelemetry-phoenix.md) · [0009 Kubernetes](docs/adr/0009-kubernetes-helm-network-policies.md)
- [Connector security reviews](docs/security/connector-reviews.md)

## Make targets

`make help` lists them: `up`, `down`, `reset`, `logs`, `ps`, `smoke`, `discover`, `db-tools`, `clone`, `llm-on`, `llm-off`, `evals`, `promptfoo`, `golden`, `traces`, and for Kubernetes `k8s-up`, `k8s-smoke`, `k8s-netpol-test`, `k8s-ui`, `k8s-down`.
