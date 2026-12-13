# ADR 0006: All model calls go through a LiteLLM gateway

- **Status:** accepted · **Date:** 2026-12-13

## Context
Customers dictate where models run (EU region, their cloud tenant, an approved vendor). Cost and availability must be controllable without code changes.

## Decision
The agent calls **model names** (`triage-writer`, `triage-writer-fast`) on an OpenAI-compatible LiteLLM proxy. `gateway/litellm.yaml` maps names to providers, with retries, a fallback from Sonnet to Haiku, and a master key. A `triage-writer-mock` model returns a hostile answer to test the guard without any key.

## Consequences
- Switching provider or region = one YAML change (e.g. to a cloud provider's EU-hosted Claude deployment).
- One place for keys, logging callbacks (Langfuse in Sprint 3), and budgets (virtual keys need LiteLLM's database: Sprint 4).
- The gateway is a new critical component: health-checked in `make smoke`; agent degrades to the template if it fails.
- Image pinned by tag `main-stable` (override with `LITELLM_IMAGE`); pin a version before any real deployment.
