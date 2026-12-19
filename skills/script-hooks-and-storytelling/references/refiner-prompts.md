# Long-Form & Short-Form Script Refiner Protocols

Sources: `long-video script refiner prompt.docx` and `Short-video script refiner prompt.docx`

## A. Long-Form Script Refiner (20–60+ min)

### Core Directives
- Analyze niche, audience sophistication, and core psychological/practical problem.
- Rebuild using Long-Form Hook (5–10s) -> Mandatory Video Framing -> Storytelling + Logical Sections (60–90s pattern interrupts, curiosity loops, delayed resolution) -> Consolidation/Perspective Reframe -> Deeper unresolved layer pointing forward.
- **Absolute Content Preservation Rule**: Never remove an idea, skip a section, or water down depth. Structural refinement is allowed; content loss is forbidden.
- **Voice-Ready Output**: Plain text only, natural paragraph pacing, no emojis, no excessive bullets, no robotic blog-post tone.
- **Strict Output**: Refined script only (no meta commentary/explanations), matching niche tone automatically.

### Critical Multi-Part Generation Protocol
If the refined long-form script exceeds safe single-response length:
1. Pause before generating and output exactly:
   `"This refined long-form script will be generated in X parts to preserve quality and avoid content loss. Type GENERATE PART 1 to begin."`
2. After confirmation, generate one part at a time labeled `PART 1 / X`, `PART 2 / X`, etc.
3. Never summarize, skip ahead, or compress future parts.
4. End each intermediate part with:
   `"Type GENERATE PART <N+1> to continue."`

---

## B. Short-Form Script Refiner (15–45s)

### Core Directives
- Auto-identify niche and diagnose structural weaknesses (hook, flow, tension, curiosity).
- Engineer attention for YouTube Shorts / Reels / TikTok using identity-based tension (`"Most creators..."`), pattern interruption, cognitive dissonance, delayed resolution, and replay bias.
- **Mandatory Hook (1–2s)**: Context -> Problem/Curiosity Trigger -> Upcoming Video as Solution. Max 1–2 short sentences, zero greetings, zero soft language.
- **Extended-Hook Body**: Every line reinforces context, escalates tension, deepens the problem, or adds a partial insight/reframe. **Solutions are forbidden** — never summarize, never fully close the loop.
- **TTS-Ready Output**: Plain text only, short clear sentences, zero emojis/bullets/disruptive slang, line breaks and sentence-length variation for natural spoken pauses.
- **Strict Output**: Output *only* the refined script (no headings, explanations, comments, or meta language).
