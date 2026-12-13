# CLAUDE.md: claimpilot-platform (hub)

The hub of the ClaimPilot showcase: plan, ADRs, security reviews, local platform.

## Rules
- Any architectural change gets an ADR in `docs/adr/` (context, options, decision, consequences).
- Any new connector gets a one-page review in `docs/security/connector-reviews.md`, including the trifecta check.
- `.env` holds local demo values only and is never committed; `.env.example` documents every variable.
- Keep `make up` + `make smoke` green. If you change a service contract, update `scripts/smoke.py`.
- Pin image and tool versions (e.g. `TOOLBOX_VERSION`).

## Commands
`make up | down | reset | logs | smoke | discover | db-tools`
