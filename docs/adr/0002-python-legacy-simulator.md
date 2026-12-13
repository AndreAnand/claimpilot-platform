# ADR 0002: Simulate the customer's legacy system in Python, with deliberate legacy traits

- **Status:** accepted · **Date:** 2026-12-13

## Context
A showcase needs a "customer system" that behaves like real legacy software: undocumented fields, an outdated doc, French names, odd date formats. Real customer data cannot be used.

## Decision
`claimpilot-legacy` is a FastAPI app with synthetic data (fixed seed), **intentionally** imperfect: no OpenAPI, `dd/mm/yyyy` dates, undocumented endpoints, a PII field, a 2021 doc that no longer matches. Planted security cases are documented in `SECURITY_TESTS.md`.

Python was chosen over Spring Boot for Sprint 1 so the whole stack is testable with one toolchain. A Spring Boot port is a candidate later exercise (it would make the "legacy Java" story even more realistic).

## Consequences
- Discovery has real findings to make (20 gaps found automatically).
- Fixing the legacy traits is forbidden (see its CLAUDE.md): downstream repos are designed around them.
