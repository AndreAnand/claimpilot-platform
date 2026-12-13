# Architecture: end of Sprint 3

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
  subgraph Copilot["ClaimPilot (Sprint 2)"]
    H[Handler browser] --> AG[agent :8090<br/>gather · decide · write · guard]
    AG -- model names --> GW[LiteLLM :4000]
  end
  AG -- MCP + token --> CM
  AG -- MCP --> WM
  GW -. ANTHROPIC_API_KEY .-> CL[(Claude API)]
  AG -. OTLP spans .-> PX[Phoenix :6006]
  subgraph Prove["Evals (Sprint 3, make evals / CI)"]
    EV[decision eval · red team · DeepEval] --> AG
    PF[Promptfoo] --> AG
  end
```

## Data flow for one triage (implemented in Sprint 2)

1. `get_claim(SIN-…)` → claims-mcp → SinistraNet → translated, minimised claim.
2. `get_policy(POL-…)` → formula, deductible, options.
3. `get-fraud-signals(SIN-…)` → warehouse score (same as BI).
4. `get-repair-benchmark(type, city)` → expected cost range.
5. `read_attachment_text(…)` → quote text, wrapped as untrusted, with flags.
6. `rules.py` decides (anti-fraud, expertise, cover, deductible) and checks the quote arithmetic.
7. Claude writes the explanation via LiteLLM (or the template offline); `guard.py` validates it.
8. Code appends Security alerts and Sources; the handler decides.

## Ports

| Service | Port | Notes |
|---|---|---|
| legacy-api | 8000 | `/health`, `/v1/*` (token), `/backoffice`, `/partenaires/*` |
| claims-mcp | 8080 | `/mcp` (Bearer `MCP_AUTH_TOKEN`) |
| warehouse-mcp | 5000 | `/mcp` |
| postgres | 5432 | `atlas` DB |
| litellm | 4000 | OpenAI-compatible, master key |
| agent | 8090 | `/` web page, `/api/triage`, `/health` |
| phoenix | 6006 | trace UI + OTLP receiver |
| adminer (optional) | 8081 | `make db-tools` |
