# ADR 0008: Tracing with OpenTelemetry, Phoenix as the local backend

- **Status:** accepted · **Date:** 2026-12-13

## Context
Every triage must be auditable ("what did the copilot read and decide for claim X?"), and eval mismatches must link to what happened inside the pipeline.

## Options
1. **Langfuse** (self-hosted): rich LLM product (prompts, datasets, scores). v3 self-hosting needs Postgres + ClickHouse + Redis + object storage: heavy for a laptop.
2. **Phoenix** (Arize, open source): single container, native OpenTelemetry/OpenInference, good trace UI and evals.
3. Vendor APM only (Datadog, Tempo…): no LLM-specific views.

## Decision
Instrument with **plain OpenTelemetry** (vendor-neutral) using OpenInference span kinds (CHAIN, TOOL, LLM, GUARDRAIL). Export over OTLP to **Phoenix** locally. Langfuse and others accept OTLP too, so switching backend is configuration, not code.

Spans record IDs, decisions, counts and statuses, **never payloads with personal data**. The API returns the trace id, and eval reports print it for each mismatch.

## Consequences
- One extra container (Phoenix, :6006); `make smoke` checks that traces arrive.
- FastMCP's own client spans appear too (useful, slightly noisy).
- For a real customer: their observability backend, retention and access policy decide; traces stay in their tenant.
