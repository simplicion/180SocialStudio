# Day 2 — Prompt Engineering & AI Command Structure

Source: `DAY 2 — PROMPT ENGINEERING & AI COMMAND STRUCTURE.docx`

## Core Premise

Prompt engineering is not asking better questions — it is translating human intent into machine-operable instructions that reduce ambiguity, constrain behavior, and produce repeatable outputs across time and operators.

If a prompt only works once, it is not production-ready.

## Question-Based vs Command-Based Prompting

- **Amateur (Question-Based)**: `"Can you write a good Instagram caption for my brand?"` — missing role, context, quality standard, and enforcement.
- **Professional (Command-Based)**: `"Act as a brand copy strategist. Write 5 Instagram captions for a D2C skincare brand. Tone: clinical, confident, minimal. Do not use emojis. Each caption under 20 words. No hashtags."`

## The 4-Part Prompt Hierarchy

1. **Role**: Define who the AI is acting as and what it is *not* (e.g., `"Act as an internal operations analyst. Do not provide marketing opinions."`).
2. **Task**: One clear, bounded objective (e.g., `"Draft a 600-word SOP for onboarding interns into content QA."`).
3. **Rules / Constraints**: Enforce tone, length, format, prohibited elements, and source restrictions.
4. **Output Specification**: Explicit layout (bullet points, tables, sections, numbered steps).

## Agency Prompt Asset Workflow

- Prompts are documented, versioned, reused, and reviewed against checklists.
- Seniors design and approve prompt frameworks; operators execute them consistently.
- Example reusable SOP framework:
  - Role: Operations manager
  - Task: Draft SOP
  - Rules: Use only provided context, no assumptions
  - Output: Headings, numbered steps, checklist

## Common Failure Modes

- Vague objectives
- Multiple unrelated tasks crammed into one prompt
- Missing constraints
- Blind trust in output without human review
- Inconsistent outputs across repeated runs (if running twice yields wildly different outputs, the prompt is under-constrained)
