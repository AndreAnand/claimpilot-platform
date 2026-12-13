# ADR 0005: Decide in code, write with the model, guard the output

- **Status:** accepted · **Date:** 2026-12-13

## Context
Sprint 1 baseline (Claude Code + MCP, no app code): the model reached the right recommendation for SIN-00000042 and did not obey the planted injection, **but it did not report it**, and nothing guaranteed it would decide correctly next time. In claims, a wrong routing (paying a suspicious claim) costs money and breaks procedure.

## Options
1. **Autonomous agent**: give Claude the tools and the procedure and let it decide. Flexible; behaviour hard to guarantee or test.
2. **Workflow + rules in code + model as writer + output guard** (chosen).
3. No model: template only. Safe and cheap, but stiff notes; no reasoning over free text.

## Decision
- Evidence gathering is a fixed sequence of MCP calls (7 tools), with a source id per item.
- Procedure rules (anti-fraud ≥ 50, expertise thresholds, cover by formula, deductible, deadlines) and the quote arithmetic run in `rules.py` / `quote.py`, with unit tests.
- The model (Claude via LiteLLM) writes the explanation with the decision as fixed input and attachment text as quoted data.
- `guard.py` rejects drafts that contradict the decision, leak bank details, cite unknown sources, skip sections or contain forbidden phrases, and falls back to the deterministic template.
- Code owns the **Security alerts** and **Sources** sections.

## Consequences
- The recommendation is identical with or without a model; the model can only improve the wording.
- The app runs without any API key (template writer), so reviewers and CI need no secrets.
- New procedure rules need code and tests, not prompt edits. That is slower, and on purpose.
- Some LLM drafts will be rejected: the fallback rate becomes a quality metric in Sprint 3.
