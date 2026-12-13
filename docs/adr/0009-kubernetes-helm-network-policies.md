# ADR 0009: Kubernetes with one Helm chart, deny-by-default networking, hardened pods

- **Status:** accepted · **Date:** 2026-12-13 · Refines ADR 0004

## Context
Sprint 4 (Ship) has to show that ClaimPilot can run in a customer's Kubernetes platform the way their platform and security teams expect: declarative install, health probes, resource limits, non-root containers, and network isolation that matches the security reviews. The design already claims that the copilot never touches the database directly and that only the model gateway talks to the internet. On Compose that is a convention; on Kubernetes it can be enforced and tested.

## Options
1. **One Helm chart per service** (as ADR 0004 planned): independent releases, but seven charts to version for one product, and the network policies span all of them.
2. **One umbrella chart for the product** (chosen): one install, one values file, network policies written once against the whole flow diagram.
3. **Plain manifests with Kustomize**: no templating needed for most of it, but the files from sibling repos (tools.yaml, gateway config, procedure) and the secret handling are simpler with Helm values.

## Decision
- One chart, `deploy/helm/claimpilot`, installed with `make k8s-up` on a local **kind** cluster. Configuration files from the sibling repos are passed with `--set-file`, so each repo stays the single source of its own config.
- **Deny by default.** A `default-deny` NetworkPolicy, then one egress and one ingress policy per component, generated from a single flow table in the chart. The model gateway is the only pod allowed out of the cluster (TCP 443, private ranges excluded).
- **Proved, not assumed.** `scripts/k8s-netpol-test.sh` checks that forbidden flows fail (agent → postgres, agent → legacy API, claims connector → postgres, an unlabelled pod → anything) and allowed flows work. It runs in CI on every pull request.
- **Hardened pods.** Non-root users, no privilege escalation, all capabilities dropped, RuntimeDefault seccomp, read-only root filesystems for our own images, no service-account tokens mounted. Non-root image variants for Phoenix and LiteLLM.
- **Pinned images.** LiteLLM moves from the deprecated `main-stable` tag to `v1.99.0` (Compose and chart).
- **Smoke checks in the cluster** as a Helm test (`make k8s-smoke`), reusing `scripts/smoke.py` unchanged.
- **Secrets:** the chart creates a Secret from local demo values; `secrets.existingSecret` points to a customer-managed one (sealed-secrets, external-secrets) in a real cluster.

## Consequences
- The architecture's security claims are now tested facts on every PR.
- Two deployment descriptions (Compose for development, Helm for Ship) must stay in step; CI runs both.
- Phoenix runs with auth off inside the cluster, reachable only by the agent and the smoke test (NetworkPolicy). In production it would run with auth on and the agent's exporter would send a system API key.
- Not yet done, planned for Sprint 4b: Docker MCP Gateway in front of both MCP servers, Grafana dashboards, the gateway-down game day, Terraform for cluster add-ons.

## Review trigger
A second environment (staging) or a second team deploying ClaimPilot: then split the chart or publish it to an OCI registry.
