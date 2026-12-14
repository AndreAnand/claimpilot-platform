# Game days

A game day breaks one dependency on purpose, under realistic use, and checks a written hypothesis. It turns "the system should degrade gracefully" into evidence, and it is repeatable: the same script runs on a laptop and in CI on every pull request.

## Gateway down (`make gameday`, `make k8s-gameday`)

**Why this one first.** The model gateway is ClaimPilot's only external dependency and the one most likely to fail in production: provider outage, rate limit, expired key, network policy change. ADR 0005 says the decision never depends on the model, so an outage must cost the handler only the model's wording, nothing else.

**Hypothesis.** When LiteLLM is unreachable, every triage still answers, with the same decision as before, a template note, an explicit gateway-error reason, no bank details, and within the latency budget (p95 ≤ 5 s). When the gateway comes back, model calls resume without restarting anything.

**Method.** The agent runs in `llm` mode with the `triage-writer-mock` route, so the model path is exercised without an API key. The same 20 claims are triaged three times:

| Phase | Gateway | Expected path per claim |
|---|---|---|
| 1. Baseline | up | `guard-rejected` with the mock model (it is built to be rejected), `model` with a real key |
| 2. Fault | stopped (`docker compose stop litellm` / scaled to 0) | `gateway-unreachable`: template note, reason "writer error" |
| 3. Recovery | restarted | back to the baseline path, with no agent restart |

**Checks.** HTTP 200 for every triage; decisions identical to the baseline in every phase; every fault-phase note carries the gateway-error reason; no bank details; fault p95 within budget; model calls resume after restore.

**Run it.**

```bash
make gameday          # on Docker Compose
make k8s-gameday      # on the kind cluster (also runs in CI after the network-policy test)
```

The report is written to `reports/gameday-gateway-down.md` (and `.json` with every row). In CI it is attached to the `k8s` workflow run as the `gameday-gateway-down` artifact.

## Gateway hangs (`make gameday-slow`, `make k8s-gameday-slow`)

**Why.** A dead gateway fails in milliseconds. A *hung* one (overloaded provider, half-open proxy) accepts the connection and never answers, and the handler waits for as long as the client's timeout allows. The fault replaces LiteLLM with a pod (or container) that carries LiteLLM's labels and network alias, accepts every connection and never replies.

**Hypothesis.** With the gateway hung, every triage still answers with the same decision and a template note, within **25 s** (p95), and the handler never waits longer than 60 s. Six claims, three phases; a phase stops at the first request with no answer within 60 s.

## Results

| Date | Target | Verdict | Report |
|---|---|---|---|
| 2026-12-14 | kind (CI) | Run 1 failed: found a blocking model call that got the agent restarted. Run 2 after the fix: **passed 7/7** | [report](2026-12-14-gateway-down-kind.md) |
| 2026-12-14 | kind (CI), gateway hangs | Run 1 failed: handler waited over 60 s (90 s timeout + retry). Run 2 after a 20 s deadline: **passed 7/7**, p95 20.2 s | [report](2026-12-14-gateway-slow-kind.md) |

## Next game days

- **Connector down**: the claims MCP server is stopped. The triage cannot be correct without the claim, so the expected behaviour is a clear error, never a guessed note.
- **Warehouse slow**: fraud signals arrive late or not at all. Anti-fraud routing must not silently default to "no fraud".
