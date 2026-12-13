---
title: ClaimPilot
---

# ClaimPilot

**A claims-triage copilot, built as a Forward Deployed Engineering engagement: Discover → Connect → Build → Ship → Prove → Hand off.**

![ClaimPilot demo](demo.gif)

The handler enters a claim number. ClaimPilot gathers the evidence through read-only MCP connectors, decides the risky parts in code (anti-fraud routing, mandatory expertise, cover), lets the model write the explanation, guards the output and traces every step.

## Read

- 📘 [The complete guide (PDF, 114 pages)](claimpilot-complete-guide.pdf): the 30 FDE tools explained, then every ClaimPilot component with its source code.
- 🏗️ [Architecture](architecture.md)
- 🧭 [Plan](PLAN.md)
- 🔐 [Connector security reviews](security/connector-reviews.md)

## Decisions

| ADR | Decision |
|---|---|
| [0001](adr/0001-separate-repos-with-a-hub.md) | Separate repositories with a hub |
| [0002](adr/0002-python-legacy-simulator.md) | Simulated legacy system in Python |
| [0003](adr/0003-curated-sql-via-toolbox.md) | Curated SQL through MCP Toolbox, never raw SQL |
| [0004](adr/0004-compose-first-kubernetes-later.md) | Docker Compose first, Kubernetes later |
| [0005](adr/0005-decide-in-code-write-with-the-model.md) | Decide in code, write with the model, guard the output |
| [0006](adr/0006-llm-gateway-litellm.md) | LLM gateway with LiteLLM |
| [0007](adr/0007-eval-strategy.md) | Eval strategy: independent oracle, held-out red team |
| [0008](adr/0008-tracing-opentelemetry-phoenix.md) | Tracing with OpenTelemetry and Phoenix |

## Code

[claimpilot-platform](https://github.com/AndreAnand/claimpilot-platform) ·
[legacy](https://github.com/AndreAnand/claimpilot-legacy) ·
[discovery](https://github.com/AndreAnand/claimpilot-discovery) ·
[mcp](https://github.com/AndreAnand/claimpilot-mcp) ·
[agent](https://github.com/AndreAnand/claimpilot-agent) ·
[evals](https://github.com/AndreAnand/claimpilot-evals)

All data is synthetic. Built by [Anand](https://github.com/AndreAnand), AI Engineering Manager.
