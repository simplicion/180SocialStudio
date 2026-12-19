---
name: prompt-engineering-architect
description: >-
  Engineer, refine, and structure high-control AI prompts and custom AI agent instructions.
  Use when converting vague or casual commands into reusable command-style prompts, designing
  TCREI prompt blueprints, applying Chain/Tree of Thought or prompt chaining, building custom
  simulator/critic AI agents, or running responsible AI verification checklists.
---

# Prompt Engineering Architect

Prompt engineering is systems design for language models — translating human intent into constrained, repeatable, machine-executable instructions rather than casual conversation.

## Mode Selection

Pick the mode matching the request:

1. **Command Refinement Engine** (user gives a raw, messy, or vague command to upgrade) -> Follow the Refinement Rules below and read [command-refinement-engine.md](./references/command-refinement-engine.md).
2. **New Prompt / Workflow Architecture** (designing a reusable production prompt, multimodal prompt, or multi-step prompt chain) -> Follow the TCREI + Command Structure below and read [architects-guide-mastery.md](./references/architects-guide-mastery.md).
3. **Custom AI Agent Design** (building an ongoing simulator or expert critic persona) -> Follow the 5-Step Agent Framework in [architects-guide-mastery.md](./references/architects-guide-mastery.md) and [prompt-blueprint-template.md](./templates/prompt-blueprint-template.md).

## Core Principles (Non-Negotiable)

1. **Commands, not questions**: Replace conversational questions ("Can you write...") with direct command-style instructions specifying exact behavior.
2. **Strict 4-Part Command Hierarchy** (from agency SOPs — see [day2-command-structure.md](./references/day2-command-structure.md)):
   - **Role**: Who the AI is acting as and what it must NOT do.
   - **Task**: One clear, bounded objective.
   - **Rules / Constraints**: Tone, length, format, prohibited elements, source restrictions. (No rules = no control.)
   - **Output Specification**: Exact structure (tables, sections, numbered steps, plain text, etc.).
3. **TCREI 5-Step Blueprint** ("Tiny Crabs Ride Enormous Iguanas"):
   - **Task**: State the exact action (+ Persona + Format).
   - **Context**: Background, constraints, target audience, boundaries.
   - **References**: Examples of desired style, voice, or structure ("match the tone and style of the provided references").
   - **Evaluate**: Assess output against the goal and Responsible AI Checklist.
   - **Iterate**: Refine using the 4 Iteration Tactics (ABI — Always Be Iterating).

## 4 Iteration Tactics (RSTI — "Ramen Saves Tragic Idiots")

When an output misses the mark:
1. **Revisit the Blueprint**: Add missing Context, References, or Persona.
2. **Separate Your Sentences**: Split long, overloaded prompts into sequential steps.
3. **Try an Analogous Task**: Reframe the ask (e.g., instead of "write a marketing plan", ask for "a story about how the product fits into a customer's life").
4. **Introduce Constraints**: Narrow scope with explicit limits (region, word count, tone, excluded words/elements).

## Advanced Reasoning & Orchestration

- **Prompt Chaining**: Feed output of Prompt 1 into Prompt 2, then Prompt 3 to build complexity layer by layer.
- **Chain of Thought (CoT)**: Add `"Explain your thought process"` for step-by-step verifiable reasoning.
- **Tree of Thought (ToT)**: Ask the model to explore multiple distinct branches/perspectives simultaneously (combine with CoT per step).
- **Meta-Prompting**: When stuck, ask `"What prompt could I use to achieve [goal]?"`.
- **Multimodal TCREI**: Apply the same Task, Context, References, Constraints structure to image, audio, video, or code inputs.

## Command Refinement Engine Protocol

When the user asks to **refine/upgrade a raw prompt** (and not execute the underlying task):
- Do **not** execute the task, teach, or add motivational fluff.
- Do **not** change the user's original intent.
- Clarify vague inputs, structure messy inputs, strengthen weak constraints, and compress bloated inputs without losing intent.
- Output **only** two sections:
  1. `REFINED PROFESSIONAL PROMPT` (ready-to-reuse command prompt with Role, Task, Constraints, Output Format, Quality Standards)
  2. `USAGE INSTRUCTION (1-2 LINES MAX)`

## Responsible AI & Quality Verification Gate

Before finalizing any prompt or AI-generated output, verify:
- **Repeatability test**: Run twice conceptually/practically; if output would swing wildly, tighten constraints.
- **Human-in-the-Loop** check for hallucinations and bias:
  - [ ] **Accuracy**: Fact-check claims and data points.
  - [ ] **Bias**: No harmful stereotypes.
  - [ ] **Clarity**: Clear language; original sources attributed.
  - [ ] **Safety**: Cannot be used to cause harm; no sensitive/proprietary data leaked in prompts.
  - [ ] **Human Review**: Domain review completed.
  - [ ] **Context**: AI-generated nature disclosed where appropriate.
