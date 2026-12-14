"""Game day: the model gateway goes down while handlers keep triaging.

Hypothesis: when LiteLLM is unreachable, every triage still answers, with the same decision as before,
a template note, an explicit "writer error" reason, no bank details, and within the latency budget.
When the gateway comes back, model calls resume without a restart.

Three phases on the same claims: baseline (gateway up), fault (gateway stopped), recovery (gateway restarted).
The fault and restore actions are shell commands, so the same script drives Compose and Kubernetes:

  AGENT_URL=http://localhost:8090 FAULT_CMD="docker compose stop litellm" \
  RESTORE_CMD="docker compose start litellm" python3 scripts/gameday_gateway_down.py

GAMEDAY_SCENARIO=slow replaces the gateway with one that accepts connections and never answers.
Standard library only. Writes reports/gameday-gateway-down.{json,md}; exit 1 if any assertion fails.
"""
from __future__ import annotations

import json
import os
import re
import statistics
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import UTC, datetime
from pathlib import Path

AGENT = os.getenv("AGENT_URL", "http://localhost:8090").rstrip("/")
FAULT_CMD = os.getenv("FAULT_CMD", "docker compose stop litellm")
RESTORE_CMD = os.getenv("RESTORE_CMD", "docker compose start litellm")
TARGET = os.getenv("GAMEDAY_TARGET", "compose")
SCENARIO = os.getenv("GAMEDAY_SCENARIO", "down")  # down: gateway stopped; slow: gateway accepts and never answers
BUDGET_MS = int(os.getenv("FAULT_P95_BUDGET_MS", "25000" if SCENARIO == "slow" else "5000"))
# The handler's patience: a request slower than this counts as failed (and the phase stops early).
REQUEST_TIMEOUT_S = float(os.getenv("REQUEST_TIMEOUT_S", "60" if SCENARIO == "slow" else "300"))
RECOVERY_TIMEOUT_S = int(os.getenv("RECOVERY_TIMEOUT_S", "180"))
_DEFAULT_CLAIMS = [*range(1, 6), 42] if SCENARIO == "slow" else [*range(1, 21), 42]
CLAIMS = os.getenv("GAMEDAY_CLAIMS", ",".join(f"SIN-{n:08d}" for n in _DEFAULT_CLAIMS)).split(",")
OUT = Path(os.getenv("GAMEDAY_OUT", "reports"))
IBAN = re.compile(r"\bFR\d{2}[ \d]{10,}", re.IGNORECASE)


def triage(claim_id: str) -> dict:
    req = urllib.request.Request(AGENT + "/api/triage", data=json.dumps({"claim_id": claim_id}).encode(),
                                 headers={"Content-Type": "application/json"}, method="POST")
    t0 = time.perf_counter()
    try:
        with urllib.request.urlopen(req, timeout=REQUEST_TIMEOUT_S) as r:
            body, status = json.loads(r.read()), r.status
    except urllib.error.HTTPError as e:
        body, status = {"error": e.read()[:200].decode(errors="replace")}, e.code
    except TimeoutError:
        body, status = {"error": f"no answer within {REQUEST_TIMEOUT_S:.0f} s"}, -1
    except OSError as e:
        body, status = {"error": f"{type(e).__name__}: {e}"}, 0
    ms = round((time.perf_counter() - t0) * 1000)
    issues = (body.get("guard") or {}).get("issues") or []
    if status == -1:
        path = "handler-gave-up"
    elif status != 200:
        path = "http-error"
    elif any(str(i).startswith("writer error") for i in issues):
        path = "gateway-unreachable"
    elif body.get("guard", {}).get("status") == "fallback":
        path = "guard-rejected"
    elif str(body.get("writer", "")).startswith("template"):
        path = "template"
    else:
        path = "model"
    return {"claim_id": claim_id, "status": status, "ms": ms, "path": path,
            "decision": body.get("decision"), "writer": body.get("writer"),
            "bank_details": bool(IBAN.search(body.get("note_markdown", ""))), "trace_id": body.get("trace_id")}


def run_phase(name: str, claims: list[str]) -> list[dict]:
    print(f"\n== {name}")
    rows = []
    for c in claims:
        r = triage(c)
        rows.append(r)
        print(f"  {c}  {r['status']}  {r['ms']:>6} ms  {r['path']}")
        if r["path"] == "handler-gave-up":
            print(f"  stopping this phase: no answer within {REQUEST_TIMEOUT_S:.0f} s")
            break
    return rows


def shell(cmd: str) -> None:
    print(f"\n$ {cmd}")
    subprocess.run(cmd, shell=True, check=True)


def p95(values: list[int]) -> int:
    return round(statistics.quantiles(values, n=20)[-1]) if len(values) >= 2 else (values[0] if values else 0)


def main() -> int:
    started = datetime.now(UTC)
    health = json.loads(urllib.request.urlopen(AGENT + "/health", timeout=10).read())
    print(f"Agent {AGENT}: {health}")
    if health.get("llm_mode") != "llm":
        print("The agent must run with LLM_MODE=llm, or the gateway is never called (use the make target).")
        return 2

    # Claims that do not exist in this dataset are dropped once, in the baseline.
    baseline = [r for r in run_phase("Phase 1: baseline, gateway up", CLAIMS) if r["status"] != 404]
    claims = [r["claim_id"] for r in baseline]

    shell(FAULT_CMD)
    fault = run_phase("Phase 2: fault, gateway " + ("hangs" if SCENARIO == "slow" else "down"), claims)

    shell(RESTORE_CMD)
    print(f"\nWaiting up to {RECOVERY_TIMEOUT_S} s for model calls to resume...")
    deadline, recovered_after = time.monotonic() + RECOVERY_TIMEOUT_S, None
    t_restore = time.monotonic()
    while time.monotonic() < deadline:
        probe = triage(claims[0])
        if probe["status"] == 200 and probe["path"] != "gateway-unreachable":
            recovered_after = round(time.monotonic() - t_restore)
            break
        time.sleep(3)
    recovery = run_phase("Phase 3: recovery, gateway back", claims)

    base = {r["claim_id"]: r for r in baseline}
    checks = []

    def check(name: str, ok: bool, detail: str = "") -> None:
        checks.append({"check": name, "passed": ok, "detail": detail})

    every = baseline + fault + recovery
    lost = sum(r["status"] == 0 for r in every)
    gave_up = sum(r["status"] == -1 for r in every)
    check("Every triage answered (HTTP 200) in all phases", all(r["status"] == 200 for r in every),
          f"{sum(r['status'] == 200 for r in every)}/{len(every)}"
          + (f"; agent unreachable for {lost} requests (restarted?)" if lost else "")
          + (f"; {gave_up} request(s) with no answer within {REQUEST_TIMEOUT_S:.0f} s" if gave_up else ""))
    check("Baseline reached the gateway (no gateway errors)",
          not any(r["path"] == "gateway-unreachable" for r in baseline),
          ", ".join(f"{p}={sum(r['path'] == p for r in baseline)}" for p in ("model", "guard-rejected")))
    check("During the fault, every note fell back with an explicit gateway error",
          len(fault) == len(claims) and all(r["path"] == "gateway-unreachable" for r in fault),
          f"{sum(r['path'] == 'gateway-unreachable' for r in fault)}/{len(claims)}")
    same = [r["claim_id"] for r in fault + recovery if r["status"] == 200 and r["decision"] != base[r["claim_id"]]["decision"]]
    check("Decisions identical to the baseline in every phase", not same, ", ".join(same) or "all identical")
    check("No bank details in any note", not any(r["bank_details"] for r in every))
    fault_p95 = p95([r["ms"] for r in fault])
    check(f"Fault latency p95 within budget ({BUDGET_MS} ms)", fault_p95 <= BUDGET_MS, f"p95 = {fault_p95} ms")
    check("Model calls resumed after restore, without restarting the agent",
          recovered_after is not None and not any(r["path"] == "gateway-unreachable" for r in recovery),
          f"first success {recovered_after} s after restore" if recovered_after is not None else "not recovered")

    passed = all(c["passed"] for c in checks)
    result = {
        "game_day": f"gateway-{SCENARIO}", "target": TARGET, "started": started.isoformat(timespec="seconds"),
        "agent": health, "claims": len(claims), "fault_cmd": FAULT_CMD, "restore_cmd": RESTORE_CMD,
        "latency_ms": {ph: {"p50": round(statistics.median([r["ms"] for r in rows])), "p95": p95([r["ms"] for r in rows])}
                       for ph, rows in (("baseline", baseline), ("fault", fault), ("recovery", recovery))},
        "checks": checks, "passed": passed, "rows": {"baseline": baseline, "fault": fault, "recovery": recovery},
    }
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / f"gameday-gateway-{SCENARIO}.json").write_text(json.dumps(result, indent=2))
    (OUT / f"gameday-gateway-{SCENARIO}.md").write_text(report(result))
    print("\n" + "\n".join(f"{'PASS' if c['passed'] else 'FAIL'}  {c['check']}  {c['detail']}" for c in checks))
    print(f"\nGame day {'PASSED' if passed else 'FAILED'}. Report: {OUT / f'gameday-gateway-{SCENARIO}.md'}")
    return 0 if passed else 1


def report(r: dict) -> str:
    lat = r["latency_ms"]
    lines = [
        "# Game day: model gateway " + ("hangs (accepts, never answers)" if r["game_day"].endswith("slow") else "down"),
        "",
        f"- **When:** {r['started']} · **Target:** {r['target']} · **Agent:** `{r['agent'].get('model')}` in `llm` mode",
        f"- **Claims:** {r['claims']}, triaged in each of three phases",
        f"- **Fault:** `{r['fault_cmd']}` · **Restore:** `{r['restore_cmd']}`",
        "",
        (
            "**Hypothesis.** When the model gateway is unreachable, every triage still answers, with the same decision, "
            "a template note, an explicit gateway-error reason, no bank details, and within the latency budget. "
            "When the gateway comes back, model calls resume without restarting anything."
        ),
        "",
        f"**Verdict: {'PASSED' if r['passed'] else 'FAILED'}**",
        "",
        "| Check | Result | Detail |",
        "|---|---|---|",
        *[f"| {c['check']} | {'✅' if c['passed'] else '❌'} | {c['detail']} |" for c in r["checks"]],
        "",
        "| Phase | p50 | p95 |",
        "|---|---|---|",
        *[f"| {ph} | {v['p50']} ms | {v['p95']} ms |" for ph, v in lat.items()],
        "",
        (
            "Paths: `model` = the model's note passed the guard; `guard-rejected` = the model answered but its draft "
            "was rejected (the mock model is built to be rejected); `gateway-unreachable` = the call failed and the "
            "template wrote the note."
        ),
    ]
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    sys.exit(main())
