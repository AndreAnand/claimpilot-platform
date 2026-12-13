# ADR 0003: Warehouse access through curated SQL tools (MCP Toolbox), not free-form SQL

- **Status:** accepted · **Date:** 2026-12-13

## Context
The copilot needs claim history, fraud signals and repair benchmarks from the warehouse. Letting a model write arbitrary SQL against customer data is hard to approve and hard to audit.

## Options
1. Generic "execute SQL" MCP tool, read-only role. Flexible, but the security review is open-ended; risk of expensive or over-broad queries.
2. **MCP Toolbox with a `tools.yaml` of parameterised queries** on the `marts` schema.
3. Custom FastMCP server with hand-written queries. Same safety as 2, more code to maintain.

## Decision
Option 2. The security team approves one YAML file. `copilot_readonly` has `SELECT` on `marts` only. Policy-as-code tests (`claimpilot-mcp/tests/test_toolbox_policy.py`) enforce SELECT-only, `marts` only, bound parameters, no literal secrets. Toolbox runs with `--allowed-hosts` / `--allowed-origins`.

## Consequences
- New questions need a reviewed query, not a prompt. Slower, by design.
- Reuses the warehouse's fraud score, so the copilot and the handlers' dashboard never disagree.
- Toolbox is pre-1.0 in some docs and its config format has changed; version pinned (1.20.0).
