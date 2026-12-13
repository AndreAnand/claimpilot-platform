# ADR 0007: Eval strategy: deterministic gates first, LLM judges as an add-on

- **Status:** accepted · **Date:** 2026-12-13

## Context
The copilot must be shown to follow procedure PRO-SIN-AUTO-004, resist document-borne prompt injection, and never leak personal data. The build has no model API key by design (learning budget, reproducible CI).

## Decision
Four layers, all runnable without a key:
1. **Decision eval**: 85-case golden set labelled by an **independent oracle** (raw legacy API) → live API → per-field accuracy and safety metrics computed from the procedure text.
2. **Red team**: injection corpus through the real pipeline, with a model that *obeys* attacks simulated in code; development set plus a **held-out** set.
3. **DeepEval** with custom deterministic metrics (procedure compliance, citation integrity, no personal data); G-Eval only when a key is set.
4. **Promptfoo** against the HTTP API with deterministic assertions.

Thresholds are fixed in `claimpilot-evals/docs/eval-policy.md` before measuring. CI runs fast gates on every push and the full stack on a second job.

## Consequences
- Found and fixed four issues in Sprint 3 (see claimpilot-evals README), including a **common-mode error** shared by the agent and the oracle that only the procedure-derived safety metric caught.
- Showed that a blocklist detector overfits (100 % dev, 0 % held-out); led to an allow-list control that generalises.
- No measurement yet of the LLM writer's wording quality; that needs a key and a check of judge reliability against human ratings (next step when a key is available).
