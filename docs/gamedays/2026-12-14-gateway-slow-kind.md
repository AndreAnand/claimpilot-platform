# Game day report: model gateway hangs (kind, 2026-12-14)

- **Target:** the kind cluster in CI (`make k8s-gameday-slow`), agent in `llm` mode on the `triage-writer-mock` route
- **Fault:** LiteLLM scaled to 0 and replaced by a pod with its labels that accepts every connection and never answers
- **Restore:** black-hole pod deleted, LiteLLM scaled back to 1
- **Claims:** 6 (SIN-00000001 to SIN-00000005, and SIN-00000042), three phases; a phase stops at the first request with no answer within 60 s

**Hypothesis.** With the gateway hung, every triage still answers with the same decision and a template note, p95 ≤ 25 s, and the handler never waits more than 60 s. When the gateway comes back, model calls resume without a restart.

## Run 1: FAILED (as predicted)

| Phase | Result |
|---|---|
| Baseline | 6/6 answered, 120–890 ms |
| Fault | **SIN-00000001: no answer within 60 s.** Phase stopped |
| Recovery | 6/6 answered, model path back 1 s after restore |

The agent's model client had a 90 s timeout and one retry, so a hung gateway could hold a handler for about **3 minutes**. Decisions were never at risk; the handler's time was.

- **Fix:** [claimpilot-agent#5](https://github.com/AndreAnand/claimpilot-agent/pull/5): one deadline around the whole model call, retries included (`asyncio.wait_for`), default `LLM_TIMEOUT_S` 90 → **20 s**, made explicit in Compose, `.env.example` and the Helm chart. Past it, the template writes the note and the reason says "no answer from the model within 20 s".
- **Regression test:** a writer that hangs for 3 s with a 0.5 s deadline. Without the fix the handler waited 3 s; with it, it falls back in under 1 s with the same decision.

## Run 2: PASSED (after the fix)

| Check | Result | Detail |
|---|---|---|
| Every triage answered (HTTP 200) in all phases | ✅ | 18/18 |
| Baseline reached the gateway | ✅ | guard-rejected = 6 (mock model) |
| During the fault, every note fell back with an explicit gateway error | ✅ | 6/6 |
| Decisions identical to the baseline in every phase | ✅ | all identical |
| No bank details in any note | ✅ | |
| Fault latency p95 within budget (25 000 ms) | ✅ | p95 = 20 214 ms |
| Model calls resumed after restore, without restarting the agent | ✅ | first success 1 s after restore |

| Phase | Path (6 claims) | Latency |
|---|---|---|
| Baseline, gateway up | guard-rejected 6 | 120–890 ms |
| Fault, gateway hangs | gateway error 6 | **20 119–20 204 ms** (the deadline, plus overhead) |
| Recovery, gateway back | guard-rejected 6 | 119–209 ms |

The gateway-down game day ran in the same CI job and passed again: 63/63, p95 2768 ms.

## What we learned

1. **A hung dependency is worse than a dead one.** The dead gateway cost ~1.6 s per triage; the hung one cost up to 3 minutes before the fix. Test both.
2. **Timeouts must be owned by the caller, end to end.** A client timeout of 90 s "with one retry" is a deadline of 180 s that nobody chose. One deadline around the whole call makes the worst case a decision, not an accident.
3. **20 s is the worst case a handler now sees for wording alone**, because the decision is computed before the model is called. With a real key, measure model latency (rollout checklist) and revisit: if p95 of real notes is well under 10 s, the deadline can come down.

## Follow-ups

| Action | Status |
|---|---|
| One deadline for the model call, default 20 s, with a regression test | Done (claimpilot-agent#5) |
| `LLM_TIMEOUT_S` explicit in Compose, `.env.example` and the chart | Done |
| Both game days in CI on every pull request | Done |
| Measure real model latency and revisit the deadline | When an API key is used |
| Show fallback rate and its reasons on a dashboard | Sprint 4b (Grafana) |
