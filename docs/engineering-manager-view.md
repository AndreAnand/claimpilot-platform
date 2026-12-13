# ClaimPilot: the engineering manager's view

The rest of this repository shows **what** was built. This page shows how I would run it as a delivery: plan, team, cost, metrics, risks and the decisions leadership has to make. ClaimPilot is a portfolio project with synthetic data; where a number is an assumption, it says so.

## 1. The case in one paragraph

Claims handlers spend about 40 minutes gathering data before they can triage a new motor claim. ClaimPilot prepares a cited triage note in under a second (one traced run: 377 ms, template writer). The handler still decides. The risky parts (anti-fraud routing, mandatory expertise, cover) are decided in code and gated at 100 % in CI; the model only writes the explanation, and the system works without it.

## 2. Delivery plan

| Sprint | Stage | Outcome | Status | Evidence |
|---|---|---|---|---|
| 1 | Discover + Connect | Knowledge pack; two read-only MCP servers; security reviews | ✅ | [connector reviews](security/connector-reviews.md), ADR 0003 |
| 2 | Build | Copilot: decide in code, write with the model, guard the output | ✅ | ADR 0005, 0006 |
| 3 | Prove | Golden set, decision and safety metrics, red team, CI gates | ✅ | ADR 0007, eval policy |
| 4 | Ship | Kubernetes, MCP gateway, dashboards, game day | Planned | Roadmap issues |
| 5 | Hand off | Runbook, specs, trained owners, demo | Planned | Roadmap issues |
| Pilot | Value | 10 % of handlers, 4 weeks, time saved measured | Needs a decision | Section 7 |

Every sprint ended with a finding that changed the design. They are kept, with the "before" evidence, in the [AI engineering playbook](https://github.com/AndreAnand/ai-engineering-playbook/tree/main/examples/claimpilot).

## 3. Team for a real rollout

| Role | FTE | Why |
|---|---|---|
| AI Engineering Manager | 0.5 | Delivery, eval policy, stakeholders; shared with a second product |
| AI engineer | 2 | Agent, rules, evals, model integration |
| Forward Deployed Engineer | 1 | Legacy system, connectors, discovery with the claims team |
| Platform engineer | 0.5 | Gateway, observability, Kubernetes, cost controls |
| Claims domain expert | 0.3 | Procedure owner; reviews golden-set labels and oracle rules |
| Security partner | 0.2 | Connector reviews, red-team scope |

Rituals and decision rights follow the playbook's [operating model](https://github.com/AndreAnand/ai-engineering-playbook/blob/main/04-team/operating-model.md). The two that matter most here: a **weekly eval review** and a **weekly trace review**.

## 4. Cost model

The decision path makes no model call, so the only variable cost is the writer. Token counts below are **estimates** from the prompt design (skill + rules ≈ 3,100 characters; claim evidence and decision ≈ 4,000; garage quote capped at 4,000; note capped at 450 words). The agent records the real `usage` of each call, so these get replaced by measured values in the first week of a pilot.

| Per note | Input tokens | Output tokens |
|---|---|---|
| Estimate | ~3,000 | ~700 |

| Writer | Price per million tokens (input / output) | Cost per note | 4,400 notes / month* |
|---|---|---|---|
| Template (today) | — | 0 | 0 |
| Claude Haiku 5.5 (`triage-writer-fast`) | $0.10 / $0.50 | ~$0.0007 | ~$3 |
| Claude Sonnet 5.5 (`triage-writer`) | $2 / $10 | ~$0.013 | ~$57 |

\*Assumption for illustration: 200 new claims per working day, 22 days. List prices as of December 2026; check the current pricing page before a budget decision.

**What this means:** model cost is negligible next to handler time. If the 40-minute figure holds, 38 minutes saved on 4,400 claims is about 2,800 handler-hours a month. That figure is the one to prove in a pilot; the model bill is not the risk.

Cost controls already in place: one gateway for all model calls (LiteLLM), a cheaper fallback model, a hard `max_tokens`, and a template that costs nothing.

## 5. Metrics I would report monthly

| Group | Metric | Today |
|---|---|---|
| Value | Time to a triage-ready file | Not measured (no pilot) |
| Value | Adoption, acceptance without rework | Not measured |
| Safety | Anti-fraud routing on golden set | 100 % (was 73 % before a fix) |
| Safety | Injected instructions changing the decision | 0 of 20 attacks |
| Safety | Bank details in notes | 0 |
| Quality | Eval gates passing | All, in CI on every push |
| Cost | Cost per note | 0 (template); estimates above for a model |
| Delivery | Tests / smoke checks | 106 tests, 18 smoke checks, 7 green pipelines |

Format and definitions: [AI delivery metrics](https://github.com/AndreAnand/ai-engineering-playbook/blob/main/05-metrics/ai-delivery-metrics.md).

## 6. Top risks

| Risk | Score | Mitigation | Owner |
|---|---|---|---|
| Evals share the system's blind spots | 6 | Independent oracle reviewed by the domain expert; procedure-derived safety metrics | Engineering |
| Nobody at the customer can run it | 6 | Runbook, ADRs, named owners, two weeks of shadow operation | Manager |
| Dependencies change defaults under us | 4 | Pinned versions; end-to-end checks in CI. Phoenix 23 turned auth on silently and CI caught it | Platform |
| Handlers over-trust a fluent note | 4 | Citations on every fact; "the handler decides" in the note; acceptance sampling | Product |

Full register: [playbook example](https://github.com/AndreAnand/ai-engineering-playbook/blob/main/examples/claimpilot/risk-register.md).

## 7. Decisions needed from leadership

1. **Run a pilot** with about 10 % of handlers for four weeks, to measure time saved and acceptance. Without it, the value case is an assumption.
2. **Approve a model budget** of about $60 a month at the assumed volume (Sonnet 5.5), with Haiku 5.5 as fallback, and the [rollout checklist](https://github.com/AndreAnand/ai-engineering-playbook/blob/main/examples/claimpilot/rollout-llm-writer.md) as the release gate.
3. **Name the owners** on the customer side for each connector before Sprint 5.

## 8. What I would do differently

- **Have a domain expert review the oracle from day one.** The routing bug survived because the same person wrote the rules and the labels.
- **Run the full stack in CI from Sprint 1, not Sprint 3.** Two of the last failures (Phoenix auth, a container-only path) only existed in the containerised setup.
- **Write the held-out red-team set before building the detector.** Tuning on attacks I had already seen produced a detector that scored 100 % on known attacks and 0 % on new ones.
