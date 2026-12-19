# Skill Authoring Standard & New Skill Template

Every skill in `.agents/skills/<kebab-case-name>/` MUST follow this structure so Antigravity discovers it automatically and any agent can scan and load it instantly.

## Standard Folder Layout

```text
.agents/skills/<skill-name>/
├── SKILL.md          # Required: YAML frontmatter + concise core workflow (<120 lines)
├── references/       # Detailed SOPs, source rules, rubrics, examples
├── templates/        # Copy-paste templates, checklists, shot sheets
└── scripts/          # Optional deterministic helpers (when automation exists)
```

## Naming Rules

- Folder & `name`: `kebab-case`, descriptive of the **capability**, never generic (`skill1`, `misc`).
- Reference files: descriptive `kebab-case.md` (e.g., `long-form-sop.md`, `tts-voice-selection-and-pacing.md`).
- Template files: explicit `-template.md` or `-checklist.md` suffix.

## `SKILL.md` Boilerplate

```markdown
---
name: <kebab-case-name>
description: >-
  <Third-person summary of WHAT the skill does and WHEN to trigger it.
  Include specific keywords, formats, tools, and tasks so retrieval is instant.>
---

# <Skill Title>

<1-2 sentence core principle.>

## When to Use
- ...

## Workflow / Rules
1. ...

## References & Templates
- [Reference Name](./references/example.md)
- [Template Name](./templates/example-template.md)
```
