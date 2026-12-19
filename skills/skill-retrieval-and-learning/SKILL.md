---
name: skill-retrieval-and-learning
description: >-
  Retrieve, audit, and update workspace skills before executing any video creation, editing,
  scripting, prompting, or new workflow task, and detect missing skills so the owner can
  supply learnings before proceeding. Use whenever starting a new video project, inspecting
  a new task type, onboarding new research documents/SOPs into `.agents/skills/`, or when
  an existing skill needs updating with new learnings.
---

# Skill Retrieval, Gap Detection & Continuous Learning

This workspace operates on a **retrieve-first, gap-aware** skill model. Never improvise a specialized workflow before checking existing skills and documentation.

## Phase 1: Retrieve Before Working

Before executing any video, script, animation, edit, voiceover, image, prompt, or SEO task:
1. **Understand the request/video**: Break down every stage required (e.g., prompt design, hook/script, storytelling, 2D/motion animation, voice/TTS, AI images, stock/AI video assembly, editing, SEO/packaging).
2. **Discover matching skills instantly**: Read [../../SKILLS_GUIDE.md](../../SKILLS_GUIDE.md) first for the full task-to-skill router and disambiguation matrix, then check workspace documentation (`Skills resaech/`, `Reference/`, project folders).
3. **Read the matching `SKILL.md` files** (and any linked `references/` or `templates/`) in full before writing outputs or running production steps.

## Phase 2: Gap Detection & Owner Gate

If a required capability, style, platform workflow, or domain rule is **not covered** by any existing skill:
1. **Stop before improvising** on the uncovered part.
2. **Notify the owner clearly**:
   - Name what part of the video/task lacks a skill.
   - Summarize what existing skills *were* found and where the gap is.
   - Ask the owner: *"Hey, there isn't a skill in `.agents/skills/` yet for [missing capability]. Please add that skill or share the learnings/SOP/references for it so I can learn it, save it to `.agents/skills/`, and then start working."*
3. **Wait for the owner** to provide the learnings, confirm an existing skill to adapt, or explicitly tell you to proceed without a skill.

## Phase 3: Distill & Update Skills (Refilling the Library)

Whenever the user supplies new research files (`.docx`, `.pdf`, `.md`, transcripts, feedback) or asks to learn from a new workflow:
1. Read **every** file/source completely (one by one — never skim or skip).
2. Audit existing skills in `.agents/skills/` to decide whether to **update an existing skill** or **create a new skill**.
3. Structure each skill under `.agents/skills/<kebab-case-name>/` following [skill-authoring-standard.md](./references/skill-authoring-standard.md):
   - `SKILL.md` with accurate YAML `name` and trigger-rich `description` (third-person, clear "what" and "when").
   - `references/` for detailed SOPs, prompt templates, and checklists (progressive disclosure).
   - `templates/` for reusable checklists, shot sheets, and prompt blueprints.
   - `scripts/` or `assets/` if deterministic helpers exist.
4. Add the new/updated skill to [../../SKILLS_GUIDE.md](../../SKILLS_GUIDE.md) so it stays findable instantly, and verify all relative links resolve cleanly.
