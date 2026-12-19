# Workflow

## 1. Brief

- Ask for the video type: talking, silent story, explainer, or hand-drawn cartoon.
- Ask for the idea in one or two lines, or take the script the user pastes.
- Ask for the character, the voice, the language, and the size only when that route needs them.
- Name the route and the renderer and say why, before you build anything.
- Use a placeholder such as [CHARACTER NAME] when the user has not named a character.

## 2. Logline and beat sheet

- Write a logline: a character wants something, but something stops them, so something happens.
- Copy `templates/beat-sheet.md` and fill it in.
- Use 5 to 7 beats for a 30 second video. Add one beat for about every 5 seconds of extra length.
- Give each beat one shot, one action, one place, and one read.
- Write the reads: one thing the viewer must understand, with a start time and an end time.
- Show the beat sheet to the user before building when the user is waiting.

## 3. Script

- For a talking video, write short spoken lines first. Keep each line under 12 words in English and under 10 words in Bengali.
- For a silent story, write actions, reactions, and sound cues. Write no dialogue.
- For an explainer, write one claim per scene and one visual that proves it.
- Give every line or action a face, a body pose, and a hand action.

## 4. Voice first for talking videos

- Make the voice file before you animate the mouth.
- Use one voice for one character. Match the voice language to the script language.
- Save the voice with the video name and the date. Listen to it once.
- Ask the user to approve a new voice before the full render.

## 5. Key poses first for silent videos

- Block key poses as stills at each shot's storytelling moments.
- Check the sheet: a grid of still frames from the whole film.
- If a pose does not read as a still, fix the pose. Motion will not save it.
- Add motion between poses one shot at a time, in order.

## 6. Build

- Keep one source file per scene. Reuse characters, colours, and sounds.
- A film is a pure function `frame(ctx, t)`. The same time must give the same pixels every time.
- Reseed random numbers per element so still parts do not jitter.
- Add easing, arcs, anticipation, and overlapping action. See `motion.md`.
- Add detail surface by surface: base, then texture, then edge. See `detail.md`.

## 7. Check loop

- Sheet: check poses, colours, and composition.
- Strip: 12 consecutive frames around a fast action. Check that the action reads.
- Verify: the same frame rendered in order and out of order must be identical.
- 3 second test: watch it, fix the mouth, the timing, or the pose.
- Full render: watch it once from start to end before you send it.
- Never overwrite a good file with a failed encode. Render to a new file first.

## 8. Deliver

- Send the MP4 as a file link. List the title, the length, and the size.
- Send the voice file separately when the user wants to check it.
- Offer a title, a description, and hashtags for YouTube when the user wants to upload it.
- Offer one change at a time when the user wants a different version.
- Save the project files beside the MP4 so the video can be changed later.
