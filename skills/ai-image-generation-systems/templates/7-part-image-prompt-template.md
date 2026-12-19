# 7-Part Image Prompt Template & Consistency System

Use this reusable template whenever generating brand-consistent visuals instead of one-line prompts.

## Reusable Prompt Template

```text
Subject: [Exact main object/character, action, expression]
Style: [FIXED per series — e.g., minimal flat vector / cinematic editorial photo / clean 2D illustration]
Environment: [Background setting, props, depth]
Camera / Composition: [FIXED per series — e.g., medium shot, centered rule-of-thirds, 35mm lens, shallow DOF]
Lighting: [FIXED per series — e.g., soft diffused studio key light, warm rim light]
Mood: [Emotional tone — e.g., focused, calm, high-tension]
Negative Constraints: [No text, no watermarks, no extra limbs, no cluttered background, no conflicting styles]
```

## Consistency Iteration Loop

1. Lock **Style + Lighting + Camera** across all images in the project.
2. Swap only the **Subject** (and minimal Environment) per beat.
3. Generate **3 variations**.
4. Score each on: **Consistency**, **Clarity**, **Usability**.
5. Fix issues by editing the **prompt**, not hoping random rerolls improve.
6. Run the winning 2+ images through an editor (e.g., Canva) for typography/cropping before shipping.
