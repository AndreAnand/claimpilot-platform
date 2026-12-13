"""End-to-end smoke test of the ClaimPilot stack, through the real MCP protocol.

Run by `make smoke` inside the Compose network (uses the claims-mcp image, which has fastmcp).
Exit code 0 = every check passed.
"""
import asyncio
import json
import os
import sys
import urllib.request

from fastmcp import Client
from fastmcp.client.auth import BearerAuth

LEGACY = os.getenv("SMOKE_LEGACY", "http://legacy-api:8000")
CLAIMS = os.getenv("SMOKE_CLAIMS", "http://claims-mcp:8080/mcp")
WAREHOUSE = os.getenv("SMOKE_WAREHOUSE", "http://warehouse-mcp:5000/mcp")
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


async def main() -> None:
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

    failed = [n for n, ok, _ in results if not ok]
    print(f"\n{len(results) - len(failed)}/{len(results)} checks passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    asyncio.run(main())
