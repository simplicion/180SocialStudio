---
name: local-slm-json-prompting
description: >-
  Structured 4-Part Command & schema-constrained prompting architecture specifically tuned for
  2B-4B on-device SLMs (Gemma 4 E2B and E4B). Ensures high creative specificity, grounded brand
  voice, and reliable JSON adherence within compact token budgets.
---

# On-Device SLM Prompt Architecture (Gemma 4 E2B / E4B)

Small language models produce flagship-quality creative work when ambiguity is removed and instructions follow strict 4-Part Command ordering:

1. **ROLE**: Single clear persona + hard taboo ("Never invent stats or clichés").
2. **TASK**: One bounded objective with exact count targets (exact seconds, exact slide count, exact beats).
3. **RULES**: Compact distilled skill constraints (3-element hook order, forbidden words, platform WPM).
4. **OUTPUT**: Flat, unambiguous JSON matching the active `jsonSchema` with zero markdown wrapping.

## Small-Model Quality Guardrails
- Always anchor creative ideation to concrete nouns from Brand Positioning, Industry, Target Audience, and Content Pillars.
- Generate 3 candidate hooks per video and score deterministically via `LocalHookScorer` before selecting the winner.
- Keep spoken lines short (5–11 words/beat) so on-camera delivery and auto-captions align cleanly.
