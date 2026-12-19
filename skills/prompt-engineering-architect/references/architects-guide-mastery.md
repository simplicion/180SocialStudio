# The Architect's Guide to Prompt Engineering

Source: `Prompt_Engineering_Mastery.pdf` (15-slide visual guide)

## 1. Foundational Blueprint: TCREI Framework

Mnemonic: **T**iny **C**rabs **R**ide **E**normous **I**guanas

1. **Task**: Clearly state what the AI must do.
   - Elevate with **Persona** (`"Act as an [expert]..."`) and **Format** (e.g., `"organize into a table with columns for X, Y, Z"`).
2. **Context**: Provide background, audience, constraints, and privacy boundaries (never input sensitive or proprietary company data).
3. **References**: Supply concrete examples of desired output (including samples of your own writing and instructing: `"match the tone and style of the provided references"`).
4. **Evaluate**: Assess output against the original goal.
5. **Iterate**: Refine based on evaluation in a circular loop.

## 2. Four Methods for Iteration (ABI — Always Be Iterating)

Mnemonic: **R**amen **S**aves **T**ragic **I**diots

1. **Revisit the Blueprint**: Add missing Context, References, or Persona.
2. **Separate Your Sentences**: Break a complex prompt into simpler sequential instructions and feed them one by one.
3. **Try an Analogous Task**: Reframe when stuck (e.g., instead of "Write a marketing plan", ask to "Write a compelling story about how our product fits into a customer's life").
4. **Introduce Constraints**: Narrow AI focus (specific region, tempo, theme, word limit, exclusion list).

## 3. Tone & Nuance Precision

Replace vague adjectives with explicit persona + audience + attributes:
- Instead of `"Write a casual summary"` -> `"Write a summary in a friendly, easy-to-understand tone, as if explaining to a curious friend."`
- Instead of `"Make it professional"` -> `"Adopt the tone of a senior consultant addressing a board of directors. Be formal, data-driven, and concise."`

## 4. Multimodal Prompting

TCREI applies equally when inputs are images, audio, video, or code:
- Image + text prompt -> targeted social post or visual analysis
- Brand logos & colors -> event digital teaser
- Music piece -> story scene with matching atmosphere

## 5. Advanced Techniques

- **Prompt Chaining**: Output of Prompt 1 becomes input for Prompt 2 -> Prompt 3, building complexity layer by layer.
- **Chain of Thought (CoT)**: Append `"Explain your thought process"` so the model shows its work step by step.
- **Tree of Thought (ToT)**: Have the model explore multiple reasoning branches simultaneously (e.g., `"Imagine three different designers are pitching ideas... have each write down one step of their thinking, then the next"`). Combine ToT with CoT per step.
- **Meta-Prompting**: Ask `"What prompt could I use to achieve [your goal]?"`.

## 6. Building Custom AI Agents (5-Step Framework)

Two core agent archetypes:
- **Agent Sim (Simulation)**: Roleplays scenarios (interviews, difficult client conversations) for training.
- **Agent X (Expert Feedback)**: Acts as a subject-matter expert or potential client to critique work.

5-Step Agent Creation Structure:
1. **Assign Persona**: Define expert role and attitude.
2. **Give Context**: Explain user background and objective.
3. **Specify Interactions**: State how the agent should question, guide, and critique.
4. **Provide a Stop Phrase**: Define an explicit exit trigger (e.g., `"Continue our conversation until I say 'no pain no gain'."`).
5. **Request Feedback**: Specify an end-of-session summary/report after the stop phrase.

## 7. Practitioner Guardrails & Responsible AI Checklist

- **Hallucinations**: Models generate plausible but false facts — always verify.
- **Bias**: Models can amplify training-data stereotypes.
- **Core Solution**: **Human in the Loop** as final editor.

Pre-finalization checklist:
- [ ] **Accuracy**: Fact-check all claims and data points.
- [ ] **Bias**: Check for and remove harmful stereotypes.
- [ ] **Clarity**: Ensure clear language and proper source attribution.
- [ ] **Safety**: Confirm content cannot cause harm.
- [ ] **Human Review**: Domain expert review completed.
- [ ] **Context**: Disclose AI-generated nature where appropriate.
