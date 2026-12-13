# Architecture: end of Sprint 1

```mermaid
flowchart LR
  subgraph Dev["Developer laptop (VS Code + Claude Code)"]
    CC[Claude Code] -- stdio/HTTP --> CM
    CC -- HTTP --> WM
    DISC[claimpilot-discovery<br/>convert · probe · extract] --> KP[(knowledge-pack<br/>findings)]
    CC -- Playwright MCP --> BO
  end
  subgraph Customer["Simulated customer network (Docker Compose)"]
    CM[claims-mcp<br/>FastMCP · ACL · audit] -- REST + token --> API[legacy-api<br/>SinistraNet]
    WM[warehouse-mcp<br/>Toolbox · curated SQL] -- copilot_readonly --> PG[(Postgres<br/>public + marts)]
    API --> PG
    BO[back-office UI] --- API
    SEED[seed job] --> PG
  end
  KP -. procedure://triage .-> CM
  DISC -- probes --> API
```

## Data flow for one triage question (Sprint 2 preview)

1. `get_claim(SIN-…)` → claims-mcp → SinistraNet → translated, minimised claim.
2. `get_policy(POL-…)` → formula, deductible, options.
3. `get-fraud-signals(SIN-…)` → warehouse score (same as BI).
4. `get-repair-benchmark(type, city)` → expected cost range.
5. `read_attachment_text(…)` → quote text, wrapped as untrusted, with flags.
6. The agent writes the note following `procedure://triage`; the handler decides.

## Ports

| Service | Port | Notes |
|---|---|---|
| legacy-api | 8000 | `/health`, `/v1/*` (token), `/backoffice`, `/partenaires/*` |
| claims-mcp | 8080 | `/mcp` (Bearer `MCP_AUTH_TOKEN`) |
| warehouse-mcp | 5000 | `/mcp` |
| postgres | 5432 | `atlas` DB |
| adminer (optional) | 8081 | `make db-tools` |
