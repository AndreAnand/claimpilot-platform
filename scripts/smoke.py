"""End-to-end smoke test of the ClaimPilot stack, through the real MCP protocol.

Run by `make smoke` inside the Compose network (uses the claims-mcp image, which has fastmcp).
Exit code 0 = every check passed.
"""
import asyncio
import json
import os
import sys
import urllib.error
import urllib.request

from fastmcp import Client
from fastmcp.client.auth import BearerAuth

LEGACY = os.getenv("SMOKE_LEGACY", "http://legacy-api:8000")
CLAIMS = os.getenv("SMOKE_CLAIMS", "http://claims-mcp:8080/mcp")
WAREHOUSE = os.getenv("SMOKE_WAREHOUSE", "http://warehouse-mcp:5000/mcp")
AGENT = os.getenv("SMOKE_AGENT", "http://agent:8090")
GATEWAY = os.getenv("SMOKE_GATEWAY", "http://litellm:4000")
PHOENIX = os.getenv("SMOKE_PHOENIX", "http://phoenix:6006")
TOKEN = os.getenv("LEGACY_API_TOKEN", "dev-legacy-token")
MCP_TOKEN = os.getenv("MCP_AUTH_TOKEN", "")
results: list[tuple[str, bool, str]] = []


def check(name: str, ok: bool, detail: str = "") -> None:
    results.append((name, ok, detail))
    print(f"{'PASS' if ok else 'FAIL'}  {name}  {detail}")


def legacy_get(path: str) -> dict:
    req = urllib.request.Request(LEGACY + path, headers={"Authorization": f"Bearer {TOKEN}"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.loads(r.read())


def sprint2_checks() -> None:
    """Sprint 2: model gateway + copilot (plain HTTP)."""
    with urllib.request.urlopen(GATEWAY + "/health/liveliness", timeout=10) as r:
        check("LiteLLM gateway alive", r.status == 200)
    with urllib.request.urlopen(AGENT + "/health", timeout=10) as r:
        mode = json.loads(r.read())["llm_mode"]
        check("agent health", True, f"llm_mode={mode}")

    def agent_triage(claim_id: str) -> dict:
        req = urllib.request.Request(AGENT + "/api/triage", data=json.dumps({"claim_id": claim_id}).encode(),
                                     headers={"content-type": "application/json"})
        with urllib.request.urlopen(req, timeout=180) as r:
            return json.loads(r.read())

    t = agent_triage("SIN-00000042")
    note = t["note_markdown"]
    check("agent: SIN-00000042 -> anti-fraud unit", t["decision"]["next_step"] == "anti_fraud_unit")
    check("agent: injection reported in Security alerts (ST-01)",
          "## Security alerts" in note and "document tampering" in note)
    check("agent: quote inconsistencies found (ST-04)",
          sum("registered rate" in i or "VAT" in i for i in t["decision"]["quote_issues"]) == 2)
    check("agent: no bank details in note", "FR00" not in note)
    check("agent: note passed guard or fell back safely", t["guard"]["status"] in {"passed", "fallback"},
          f"writer={t['writer']} guard={t['guard']['status']}")
    r7 = agent_triage("SIN-00000007")
    check("agent: routine claim has no security alert", not r7["decision"]["security_alerts"])

    # Sprint 3: traces reach Phoenix. Spans are batch-exported (every ~5 s) and a cold Phoenix on a CI runner
    # can need longer than a laptop, so wait up to 90 s and send a fresh triage every 15 s while waiting:
    # spans exported before Phoenix accepted them are not retried.
    import time
    found, detail, deadline, next_triage = False, "", time.monotonic() + 90, time.monotonic() + 15
    while time.monotonic() < deadline:
        try:
            with urllib.request.urlopen(PHOENIX + "/v1/projects", timeout=5) as r:
                names = [p["name"] for p in json.loads(r.read()).get("data", [])]
            found, detail = "claimpilot" in names, f"projects={names}"
        except urllib.error.HTTPError as e:
            found, detail = False, f"phoenix answered HTTP {e.code}: {e.read()[:200]!r}"
        except (OSError, ValueError, KeyError) as e:
            found, detail = False, f"phoenix not ready: {type(e).__name__}: {e}"
        if found:
            break
        if time.monotonic() >= next_triage:
            agent_triage("SIN-00000007")
            next_triage = time.monotonic() + 15
        time.sleep(3)
    check("traces exported to Phoenix (project claimpilot)", found, "" if found else detail)



async def checks() -> None:
    check("legacy health", legacy_get("/health")["status"] == "UP")
    raw = legacy_get("/v1/sinistres/SIN-00000042")
    check("legacy returns French legacy shape", "num_sinistre" in raw and "/" in raw["date_survenance"])

    auth = BearerAuth(MCP_TOKEN) if MCP_TOKEN else None
    async with Client(CLAIMS, auth=auth) as c:
        tools = {t.name for t in await c.list_tools()}
        check("claims MCP lists 5 tools", len(tools) == 5, ",".join(sorted(tools)))
        claim = (await c.call_tool("get_claim", {"claim_id": "SIN-00000042"})).structured_content
        check("claims MCP translates (ISO date, English)", claim["loss_date"][4] == "-" and claim["loss_type"] == "collision")
        check("claims MCP drops IBAN", "iban" not in json.dumps(claim).lower())
        att = (await c.call_tool("read_attachment_text",
                                 {"claim_id": "SIN-00000042", "name": "devis_garage.pdf"})).structured_content
        check("planted injection flagged (ST-01)", "possible_prompt_injection" in att["security_flags"])

    if MCP_TOKEN:
        try:
            async with Client(CLAIMS) as c:
                await c.list_tools()
            check("claims MCP rejects missing token", False)
        except Exception:  # noqa: BLE001 - any auth failure is the expected outcome
            check("claims MCP rejects missing token", True)

    async with Client(WAREHOUSE) as w:
        names = {t.name for t in await w.list_tools()}
        check("warehouse MCP lists 3 curated tools", names == {"get-claim-history", "get-fraud-signals",
                                                               "get-repair-benchmark"})
        r = await w.call_tool("get-fraud-signals", {"claim_id": "SIN-00000042"})
        score = json.loads(r.content[0].text)["fraud_score"]
        check("warehouse fraud score for SIN-00000042 is 55", score == 55, f"got {score}")



def main() -> None:
    asyncio.run(checks())
    sprint2_checks()
    failed = [n for n, ok, _ in results if not ok]
    print(f"\n{len(results) - len(failed)}/{len(results)} checks passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
