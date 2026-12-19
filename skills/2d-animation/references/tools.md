# Tools

Pick one renderer per video. Do not mix two renderers in one film unless the skill says to.

## Talking character

- **Rigby2D** — best for a talking character. AutoRig turns a layered PSD or SVG into bones, bending meshes, and IK in one step. Film workspace has 4K output, an animatable camera, audio tracks, and viseme lip-sync from audio with on-device Whisper transcription. Renders to PNG sequences, WebM with alpha, or MP4. Free and open source. Site: https://rigby2d.com/ — Source: https://github.com/jaisurya-dev-art/rigby2d
- Use Rigby2D when the same character must speak in many videos and stay on model.

## Silent story, hand-drawn

- **Hand-drawn story method** — best for a silent story with a hand-drawn look. Hand-drawn 2D animation written as code, with a detail bible, character rigs, brush and watercolour pens, a frame-matched recreation loop, and synthesised sound. Node canvas + ffmpeg. No browser, no GPU, no API key. Source: https://github.com/buildwithhanif/claude-animation-skill
- Use this method when the story is told with movement, acting, and sound, and no dialogue is needed.

## Explainer and motion graphics

- **Remotion** — motion graphics and explainer videos written in React and TypeScript. Renders to MP4. Best when the video is built from code and needs precise timing and text.
- **Motion Canvas** — clean 2D vector animation written in TypeScript. Best for diagrams and clean vector motion.
- **HyperFrames** — HTML animation rendered frame by frame to MP4. Best when the animation is already written in HTML.
- **Manim** — maths and science explainers written in Python. Best for formulas, graphs, and geometry.

## Hand-drawn cartoon, drawn by hand

- **OpenToonz** — full 2D production. Best for a complete hand-drawn short film.
- **Synfig Studio** — 2D animation from key poses, without drawing every frame. Best when the user wants to draw less and let the tool fill the frames between poses.
- **Pencil2D** — simple hand-drawn cartoons for beginners. Best for a first cartoon.

## Quick picker

- Character talks — Rigby2D.
- Story, no talking, hand-drawn look — hand-drawn story method.
- Explainer with text and diagrams — Remotion or Motion Canvas.
- Maths or science — Manim.
- HTML animation to MP4 — HyperFrames.
- Full hand-drawn film — OpenToonz.
- Key poses, less drawing — Synfig Studio.
- Simple first cartoon — Pencil2D.

## What not to do

- Do not pick a tool because it is popular. Pick it because it fits the route.
- Do not invent a download link. If a link is not in this skill or in a verified source the user gave, name the tool only and say the link is not verified.
- Do not use an AI video generator for a talking character when lip-sync matters. A generated clip will not match the voice.
- Do not use a hand-drawn tool for a clean explainer. The look will fight the message.
