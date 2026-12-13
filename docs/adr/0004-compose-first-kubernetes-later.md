# ADR 0004: Docker Compose for development, Kubernetes (kind + Helm) from the Ship stage

- **Status:** accepted · **Date:** 2026-12-13

## Context
Easy install matters (reviewers, laptops on Windows/macOS/Linux). The engagement story also needs a credible "deploy into customer infrastructure" step.

## Decision
- Sprints 1–3: Docker Compose (`make up`), one command, fast feedback.
- Sprint 4 (Ship): a local **kind** cluster, a Helm chart per service, Docker MCP Gateway in front of the MCP servers, Terraform for the cluster add-ons.
- VS Code Dev Containers in every repo, so no local Python/Node install is needed.

## Consequences
- Kubernetes appears when it adds value (gateway, RBAC, network policies, probes), and the ADR shows that was a choice, not a default.
- Two deployment descriptions to maintain from Sprint 4; Compose stays for development only.
