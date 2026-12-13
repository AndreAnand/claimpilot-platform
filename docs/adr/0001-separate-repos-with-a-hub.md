# ADR 0001: Separate repositories per stage, with a platform hub

- **Status:** accepted · **Date:** 2026-12-13

## Context
ClaimPilot must show each FDE stage on its own (Discover, Connect, Build, Ship, Prove, Hand off) and also run as one system. Reviewers often open a single repo, not the whole project.

## Decision
One repo per stage, plus `claimpilot-legacy` (the simulated customer) and `claimpilot-platform` (hub: plan, ADRs, security reviews, Compose/Kubernetes). Repos sit side by side; the hub's Compose file builds the siblings, and `claimpilot.code-workspace` opens them together in VS Code.

## Consequences
- Each repo has its own README, CI and Dev Container: reviewable alone.
- Cross-repo changes need coordination (contract = MCP tool schemas + the legacy API). Mitigated by the smoke test (`make smoke`).
- A monorepo would be simpler to refactor. We accept that cost for clarity of the story.
