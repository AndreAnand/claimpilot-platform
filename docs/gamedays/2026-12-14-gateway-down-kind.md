# Game day report: model gateway down (kind, 2026-12-14)

- **Target:** the kind cluster in CI (`make k8s-gameday`), agent in `llm` mode on the `triage-writer-mock` route
- **Fault:** `kubectl scale deploy/litellm --replicas=0`, then wait until the pod is gone
- **Restore:** `kubectl scale deploy/litellm --replicas=1`, then wait for the rollout
- **Claims:** 21 (SIN-00000001 to SIN-00000020, and SIN-00000042), triaged in each of the three phases

**Hypothesis.** When the model gateway is unreachable, every triage still answers, with the same decision, a template note, an explicit gateway-error reason, no bank details, and within the latency budget. When the gateway comes back, model calls resume without restarting anything.

## Run 1: FAILED, and found a real defect

The copilot's *answers* were right: 18 fault-phase triages returned the baseline decision with a template note and a gateway-error reason, in 0.5–2.6 s. But Kubernetes **restarted the agent during the fault**:

```text
Readiness probe failed: Get "http://…:8090/health": context deadline exceeded
Container agent failed liveness probe, will be restarted
```

The model client is synchronous and was called inside the async request handler, so while it waited on the dead gateway (with retries) the whole server froze, `/health` included. The liveness probe timed out and the pod was killed mid-triage; the remaining 3 fault-phase requests and all 21 recovery-phase requests got no answer.

- **Fix:** [claimpilot-agent#4](https://github.com/AndreAnand/claimpilot-agent/pull/4): the model call runs in a worker thread (`asyncio.to_thread`).
- **Regression test:** a writer that takes 1 s to fail runs next to a heartbeat. Before the fix: *event loop blocked for 1.04 s*. After: passes.
- **Game-day script fix:** recovery now requires an HTTP 200; an unreachable agent is reported as such instead of counting as recovered.

## Run 2: PASSED (after the fix)

| Check | Result | Detail |
|---|---|---|
| Every triage answered (HTTP 200) in all phases | ✅ | 63/63 |
| Baseline reached the gateway (no gateway errors) | ✅ | guard-rejected = 21 (the mock model is built to be rejected) |
| During the fault, every note fell back with an explicit gateway error | ✅ | 21/21 |
| Decisions identical to the baseline in every phase | ✅ | all identical |
| No bank details in any note | ✅ | |
| Fault latency p95 within budget (5000 ms) | ✅ | p95 = 2668 ms |
| Model calls resumed after restore, without restarting the agent | ✅ | first success 1 s after restore |

| Phase | Path (21 claims) | p50 | p95 |
|---|---|---|---|
| Baseline, gateway up | guard-rejected 21 | 148 ms | 952 ms |
| Fault, gateway down | gateway-unreachable 21 | 1618 ms | 2668 ms |
| Recovery, gateway back | guard-rejected 21 | 141 ms | 228 ms |

## What we learned

1. **Graceful degradation has two halves.** The *logic* degraded well from day one (ADR 0005: decisions never depend on the model). The *runtime* did not: a blocking call turned a dependency outage into an outage of the copilot itself. Only a test that runs the real server under a real fault could show the difference.
2. **Health probes are part of the failure path.** Probes that are fine in normal operation can kill a pod that is busy waiting on something else.
3. **The cost of an outage is ~1.5 s per triage**, spent in the client's retries against a dead endpoint. Acceptable for a handler; worth revisiting with the slow-gateway game day, where the wait could reach `LLM_TIMEOUT_S` (90 s).

## Follow-ups

| Action | Status |
|---|---|
| Model call off the event loop, with a regression test | Done (claimpilot-agent#4) |
| Game day runs in CI on every pull request | Done (`k8s` workflow) |
| Slow-gateway game day; decide `LLM_TIMEOUT_S` from its result | Planned |
| Postmortem in the AI engineering playbook | Planned |
