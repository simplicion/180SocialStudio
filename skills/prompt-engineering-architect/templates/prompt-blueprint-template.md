# Reusable Prompt Blueprint & Agent Templates

## 1. 4-Part Command Prompt Template (Agency Standard)

```text
ROLE:
Act as a [specific expert persona]. Do not [explicit boundary / what NOT to do].

TASK:
[One clear, bounded objective].

CONTEXT & REFERENCES:
- Audience: [who this is for]
- Background: [facts/constraints]
- Reference style/examples: [paste sample — "match the tone and style of the provided references"]

RULES / CONSTRAINTS:
- Tone: [exact tone descriptors]
- Length: [exact word/line limit]
- Prohibited: [emojis, hype claims, unverified assumptions, etc.]

OUTPUT SPECIFICATION:
[Exact structure: table columns / plain text / numbered steps / sections]
```

## 2. 5-Step Custom AI Agent Template (`Agent Sim` / `Agent X`)

```text
1. Persona: Act as [expert / simulator role].
2. Context: [User situation and goal].
3. Interactions: [How to ask questions, challenge assumptions, or critique work].
4. Stop Phrase: Continue until I say "[STOP PHRASE]".
5. Feedback: When I say the stop phrase, provide a structured summary of strengths, gaps, and next actions.
```
