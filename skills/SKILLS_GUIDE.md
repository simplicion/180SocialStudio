# Master Skills Guide & Instant Lookup Directory

> Purpose: Single-glance index so the agent can **instantly locate**, **retrieve**, and **apply** the right skill (or detect a missing skill) before starting any video or production task.

---

## 1. Instant Task-to-Skill Router

| What the Task / Video Needs | Skill Folder | Entry File | Key References / Templates |
|---|---|---|---|
| **Check skills, onboard new learnings, or detect gaps** | `skill-retrieval-and-learning` | [SKILL.md](./skills/skill-retrieval-and-learning/SKILL.md) | [skill-authoring-standard.md](./skills/skill-retrieval-and-learning/references/skill-authoring-standard.md) |
| **Refine vague prompt -> executable command / TCREI / CoT / AI Agent** | `prompt-engineering-architect` | [SKILL.md](./skills/prompt-engineering-architect/SKILL.md) | [command-refinement-engine.md](./skills/prompt-engineering-architect/references/command-refinement-engine.md), [architects-guide-mastery.md](./skills/prompt-engineering-architect/references/architects-guide-mastery.md), [prompt-blueprint-template.md](./skills/prompt-engineering-architect/templates/prompt-blueprint-template.md) |
| **General/cross-niche hooks, Video Framing, 7-Rule storytelling, chain Shorts** | `script-hooks-and-storytelling` | [SKILL.md](./skills/script-hooks-and-storytelling/SKILL.md) | [long-form-sop.md](./skills/script-hooks-and-storytelling/references/long-form-sop.md), [short-form-sop.md](./skills/script-hooks-and-storytelling/references/short-form-sop.md), [storytelling-sop.md](./skills/script-hooks-and-storytelling/references/storytelling-sop.md), [refiner-prompts.md](./skills/script-hooks-and-storytelling/references/refiner-prompts.md) |
| **Tech tutorial retention diagnosis, bilingual 中英混用, Fireship pacing, 卡点** | `script-doctor` | [SKILL.md](./skills/script-doctor/SKILL.md) | [hook-library.md](./skills/script-doctor/references/hook-library.md), [long-form.md](./skills/script-doctor/references/long-form.md), [shorts.md](./skills/script-doctor/references/shorts.md) |
| **Slide deck talk track for 16-year-old level (深入浅出)** | `plain-script` | [SKILL.md](./skills/plain-script/SKILL.md) | — |
| **Final read-aloud / teleprompter plain-text script polish** | `teleprompter-polish` | [SKILL.md](./skills/teleprompter-polish/SKILL.md) | — |
| **UX/product design case-study narrative & critique** | `design-storytelling` | [SKILL.md](./skills/design-storytelling/SKILL.md) | [methodology.md](./skills/design-storytelling/references/methodology.md), [critique-rubric.md](./skills/design-storytelling/references/critique-rubric.md) |
| **Startup / investor / customer demo pitch script** | `pitch` | [SKILL.md](./skills/pitch/SKILL.md) | [structures.md](./skills/pitch/references/structures.md) |
| **AI voice selection, TTS text prep, Audacity/Audition cleanup** | `ai-voice-audio-mastery` | [SKILL.md](./skills/ai-voice-audio-mastery/SKILL.md) | [tts-voice-selection-and-pacing.md](./skills/ai-voice-audio-mastery/references/tts-voice-selection-and-pacing.md), [audio-cleanup-and-safety.md](./skills/ai-voice-audio-mastery/references/audio-cleanup-and-safety.md), [voice-qa-checklist.md](./skills/ai-voice-audio-mastery/templates/voice-qa-checklist.md) |
| **AI image prompts (thumbnails, concepts, consistent style locks)** | `ai-image-generation-systems` | [SKILL.md](./skills/ai-image-generation-systems/SKILL.md) | [visual-styles-and-copyright.md](./skills/ai-image-generation-systems/references/visual-styles-and-copyright.md), [7-part-image-prompt-template.md](./skills/ai-image-generation-systems/templates/7-part-image-prompt-template.md) |
| **Cost-zero video assembly (Stock + AI images + light AI video + CapCut + music)** | `ai-video-and-stock-pipeline` | [SKILL.md](./skills/ai-video-and-stock-pipeline/SKILL.md) | [cost-zero-assembly-workflow.md](./skills/ai-video-and-stock-pipeline/references/cost-zero-assembly-workflow.md), [script-to-visual-shot-sheet.md](./skills/ai-video-and-stock-pipeline/templates/script-to-visual-shot-sheet.md) |
| **2D character animation, lip-sync (Rigby2D), silent hand-drawn story, Manim/Remotion** | `2d-animation` | [SKILL.md](./skills/2d-animation/SKILL.md) | [workflow.md](./skills/2d-animation/references/workflow.md), [characters.md](./skills/2d-animation/references/characters.md), [motion.md](./skills/2d-animation/references/motion.md), [sound.md](./skills/2d-animation/references/sound.md), [tools.md](./skills/2d-animation/references/tools.md) |
| **HTML-based 5K explainer b-roll animations & clip cutting (`mma` system)** | `mma-animation` | [SKILL.md](./skills/mma-animation/SKILL.md) | [style-guide.md](./skills/mma-animation/references/style-guide.md) |
| **White-background technical architecture / workflow diagrams (SVG -> PNG)** | `arch-diagram` | [SKILL.md](./skills/arch-diagram/SKILL.md) | [template.svg](./skills/arch-diagram/assets/template.svg) |
| **Multi-slide Instagram/LinkedIn/Facebook carousels** | `carousel-storytelling` | [SKILL.md](./skills/carousel-storytelling/SKILL.md) | — |
| **Trend signal & note angle mining** | `trend-angle-mining` | [SKILL.md](./skills/trend-angle-mining/SKILL.md) | — |
| **Compact 2B-4B SLM / Gemma 4 JSON prompting** | `local-slm-json-prompting` | [SKILL.md](./skills/local-slm-json-prompting/SKILL.md) | — |
| **YouTube titles, descriptions, tags, CTR & first-10s alignment** | `youtube-seo-discovery` | [SKILL.md](./skills/youtube-seo-discovery/SKILL.md) | [seo-launch-checklist.md](./skills/youtube-seo-discovery/templates/seo-launch-checklist.md) |

---

## 2. End-to-End Video Production Pipeline

```text
[Stage 0: Retrieve]   skill-retrieval-and-learning (audit task vs skills -> flag any gap to owner)
         │
         ▼
[Stage 1: Prompting]  prompt-engineering-architect (refine raw brief into structured command/chain)
         │
         ▼
[Stage 2: Scripting]  script-hooks-and-storytelling | script-doctor | plain-script | pitch
         │            └─► final read-aloud pass: teleprompter-polish
         ▼
[Stage 3: Voice]      ai-voice-audio-mastery (voice-first lines -> TTS -> normalize/EQ -> listening QA)
         │
         ▼
[Stage 4: Visuals]    ai-image-generation-systems (7-part prompt lock)
                      + 2d-animation / mma-animation / arch-diagram (when custom motion/diagrams needed)
         │
         ▼
[Stage 5: Assembly]   ai-video-and-stock-pipeline (Stock base + AI images + light AI video + CapCut + safe music + 2-pass QA)
         │
         ▼
[Stage 6: Discovery]  youtube-seo-discovery (CTR title + clean description + tags + 10s promise check)
```

---

## 3. Scripting Skill Disambiguation (Which One to Pick?)

- **Need Hook -> Video Framing -> 7-Rule Storytelling or Upcoming-Video-as-Solution Shorts (any niche)?** -> `script-hooks-and-storytelling`
- **Need retention surgery, 卡点 markers, or bilingual 中英混用 Fireship-style tech tutorial pacing?** -> `script-doctor`
- **Need a slide-by-slide teaching script a 16-year-old can follow?** -> `plain-script`
- **Already have a draft and just need clean spoken lines for recording/teleprompter?** -> `teleprompter-polish`
- **Need a UX/product design review story or portfolio case study?** -> `design-storytelling`
- **Need a startup/investor/demo pitch?** -> `pitch`

---

## 4. Folder Convention (Why Skills Live One Level Deep)

Antigravity auto-discovers skills by scanning `.agents/skills/<skill-name>/SKILL.md` **one level deep**.
Keeping each skill directly under `.agents/skills/<skill-name>/` guarantees automatic registration, while categorizing them here in `SKILLS_GUIDE.md` keeps discovery instant. Every skill internally organizes its assets into:
- `SKILL.md` — concise rules & workflow router
- `references/` — detailed SOPs, rubrics, source rules
- `templates/` — reusable checklists, prompt blueprints, shot sheets
- `scripts/` or `assets/` — optional executable helpers or visual assets

---

## 5. Missing-Skill Gate (Mandatory)

If a video or task requires a capability **not listed above** (for example: Premiere Pro/DaVinci color-grading workflow, 3D Blender pipeline, podcast multi-cam editing, or a specific brand visual guide):
1. **Stop before improvising** that missing step.
2. Tell the owner which parts *are* covered and which exact skill is missing.
3. Ask for the learnings/SOP/references, add the new skill under `.agents/skills/<skill-name>/`, update this `SKILLS_GUIDE.md`, and then execute.
