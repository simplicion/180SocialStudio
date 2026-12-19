# Sound

Sound is made from the same timeline as the picture. A sound cue must have a time, a source, and a reason.

## Voice

- Make the voice file before you animate the mouth.
- Use one voice for one character. Match the voice language to the script language.
- Keep spoken lines short: under 12 words in English, under 10 words in Bengali.
- Save the voice with the video name and the date. Listen to it once before you use it.
- Ask the user to approve a new voice before the full render.
- If a voice sounds wrong, change the voice or the line. Do not change the mouth to fit a wrong voice.

## Lip-sync

- In Rigby2D, drop the voice file in and run lip-sync from the audio. It uses on-device Whisper transcription.
- Check the mouth on a 3 second test. Fix the voice timing first, then the mouth keys.
- Do not hide bad lip-sync with fast cuts.

## Sound effects

- Make a cue list from the picture timeline: every footstep, hit, drop, door, and laugh gets a time.
- Use short, clear effects. One effect per action. Do not stack three effects on one action.
- Use hit-stop, screen shake, and a spark or ring only for a real hit, not for every move.
- Keep effects quieter than the voice. The voice is the most important sound.

## Music

- Pick one music bed for the whole video. Do not change the music in every scene.
- Use a simple bed: pads and bells for calm, ukulele for friendly, chiptune for a game feel.
- Keep the music under the voice. Lower it when a character speaks, raise it when no one speaks.
- Loop the bed cleanly. A bad loop is worse than no music.

## Mix

- Mix in this order: voice loudest, effects next, music quietest.
- Normalise the final mix so the loudest part does not clip.
- Render the final MP4 with AAC audio.
- Listen to the full mix once, on headphones and on a phone speaker, before you send the video.
