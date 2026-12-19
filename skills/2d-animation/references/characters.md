# Characters

## Model sheet

- Fix the character design before the first scene: face, hair, clothes, colours, proportions, and one identity colour.
- Make one model sheet per character: front view, side view, face expressions, and hand poses.
- List the character's height, build, and key features in words, so a new scene can copy them exactly.
- Use a placeholder such as [CHARACTER NAME] when the user has not named a character. Never invent a name and treat it as the user's choice.
- Keep the same rig, the same colours, and the same voice in every scene and every video with that character.

## Rigs

- A rig is a set of bones, meshes, and controls that move a flat drawing.
- In Rigby2D, AutoRig turns a layered PSD or SVG into bones, bending meshes, and IK in one step. Keep the layers named clearly: head, jaw, torso, upper arm, forearm, hand, thigh, shin, foot.
- Add bones for the head, the jaw, the arms, and the legs. Add controls for the face: eyes, brows, mouth, and cheeks.
- In the hand-drawn code method, build a rig as a function that draws the character from joints: shoulder, elbow, wrist, hip, knee, ankle, neck, and head.
- Draw the character in layers: sketch, then ink, then colour, then polish. Check each layer before the next.
- Test a rig with a pose sheet: walk, run, sit, stand, wave, point, carry, look left, look right, happy, sad, surprised, and angry. If a pose fails, fix the rig before you animate.

## Talking characters

- Make the voice file first. Lip-sync needs the audio first.
- Add a mouth with visemes: closed, open, wide, narrow, and rounded.
- In Rigby2D, drop the voice file in and run lip-sync from the audio. It uses on-device Whisper transcription, so the audio stays on the local machine.
- Check the mouth on a 3 second test. Add a blink, a small head move, and a hand move.
- Keep the eyes looking at the camera when the character speaks to the viewer. Look away only when the story says to look away.
- Use one voice for one character. Match the voice language to the script language.

## Silent characters

- Acting is the dialogue. Use the face, the hands, and the whole body to show what the character wants and feels.
- Give each beat one clear emotion. Do not mix two emotions in one shot.
- Use anticipation before a big move, and a reaction after it. The reaction is often more important than the action.
- Keep the character's silhouette readable. If the silhouette does not read, the pose does not read.

## Consistency across videos

- Save the model sheet, the rig, the palette, and the voice with the project.
- Reuse them in the next video with the same character. Do not make a new character for each video.
- If the user wants a new look, make a new model sheet first and get approval before you animate.
