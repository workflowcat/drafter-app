# Voice and calls

Drafter takes dictation on the Right Option key, once on (menu: Voice on Right Option; off on a new Mac, so ⌥ characters
stay), and records calls and long notes. All speech is read on your Mac
by local models in `engine/voice.py`. [Architecture](architecture.md) shows how the voice process fits in.

## Takes

A take is one stretch of dictation.

| Key | What it does |
|---|---|
| Right Option | Starts a take. Press again to end it. |
| Hold Right Option | Push to talk: the take ends when you let go. |
| Esc | Drops a short take. It never drops a long note or a call. |
| ↵ | During a take: puts the words heard so far into the field, without sending; listening goes on. After it: puts the take in. |
| ⇧ Right Option | Starts a recording: a long note, or records a call when another app holds the microphone (it also takes the strip's call offer; Tab never does). |
| Right Option twice | The last take again at the caret (`againTap`). |
| A key while Right Option is held | Before any words: the take is dropped and the key goes to the app (⌥ characters). |

- When a take ends, its words wait in the strip, and ↵ puts them in at the caret (`voiceInsert` "enter", the
  default; "live" types the words into the field as you speak). Any other key, or 45 s, leaves the take in the
  window; Right Option twice puts it in later. With no text field in focus, it goes to the clipboard.
- A take ends by itself after 45 s with no new words.
- `app/Rules.swift` handles spoken corrections ("no wait", "scratch that"), spoken lists and closing words.
- Select text, then talk: your words replace the selection, or an instruction rewrites it. A rewrite may use the
  connected model only when the `rework` switch is on (see [Privacy](privacy.md)).
- Every take is kept in `data/takes.jsonl`, with its recording in `data/audio/` for 14 days. When rules changed a
  take, the text as heard is kept too, as `raw`.

## The strip

The strip (`app/Pill.swift`) hangs from the notch, or floats under the menu bar on a screen without one. While you
talk it stays small: the character and the time beside the camera and one short line with the newest words heard,
so you can see they arrive. Nothing is typed into the field while you talk. Its bottom edge swells with your voice.
It keeps one width from the first word to the end: when you stop, the same notch says "Finishing", then the note
grows down under its line (up to four small lines, with where Return puts it and Insert and Drop), or says "In the
field" and goes with a short fade up into the camera housing. During a long note or a call, the strip shows
the time, levels for both sides and a live outline.

## The two readers

Only one speech model is loaded at a time. The voice process runs under its own memory guard (2.8 GB).

| Reader | Role | When |
|---|---|---|
| Parakeet | Fast. Live drafts while you talk and the final text of most takes | Loaded when voice is on, kept for 4 hours without a take (`DRAFTER_VOICE_IDLE`) |
| Whisper | Careful. A second pass over loud takes and a fallback for whole recordings | Loaded for the pass, then dropped; Parakeet loads back at once |

- `engine/voice_language.py` (`fast_language`) locks a take to Ukrainian or English when more than 60% of its
  letters are in one script. Otherwise the reader detects the language.
- A stretch with almost no sound is not read at all (`has_speech`). Readers tend to invent words like "Okay." in
  silence.
- A careful result that loses more than half the words of the fast one is not used.
- Names from your dictionary (`data/words.json`) go into Whisper's prompt as a hint.

## Recording a call

```mermaid
flowchart LR
    A[another app holds the mic] --> B[strip offers to record]
    B -- Tab or Record --> C[two sides written to disk]
    C --> D[call ends]
    D --> E[each side read again]
    E --> F[transcript and call note]
```

1. When another app holds the microphone and a call app runs, the strip offers to record for 30 s. Tab or Record
   starts it. Drafter never starts a recording by itself. Esc lets the offer go. ⇧Esc turns offers off for that app.
2. Your microphone and the Mac's own sound (the other side, through ScreenCaptureKit) are kept apart. `Tape` in
   `app/Call.swift` writes `me.pcm` and `them.pcm` (WAV files, `app/WavFile.swift`) on the microphone's capture queue, so a busy main thread cannot
   stop the files growing. When call audio is missing, it writes silence, so both sides keep one timeline.
3. A call ends on ⇧ Right Option, when the call app quits, or when the app lets go of the mic and nobody speaks.
4. At the end, both sides are finished in place, without a second copy, as `me.wav` and `them.wav` in `data/calls/<time>/`. Each side is read again in full
   (`read_file` in `engine/voice.py`). Your lines that echo the other side are dropped (`Transcript.echoless`).
5. A closed recording carries an `.unread` marker until `transcript.txt` is written. On the next start,
   `Spool.recover` reads a marked folder again, at most twice.

A long note works the same way with one side only.

## Side warnings

While a recording runs, the strip says when a side is not heard. `CallHealth.warning` in
`app/CaptureRules.swift` decides the line. Examples: the microphone gives no sound, the microphone is muted, call
audio did not start, or no sound comes from the other side. Before this, a call could end with nothing on either
side and no warning.

## A full disk

Every write of sound is checked, and the free space where it goes is looked at every 30 s (`app/DiskRules.swift`).

- Under about an hour of sound plus 200 MB, the strip and the record window say how much is left: "Disk almost full:
  about 12 minutes left". A recording may still start. A side that is not heard is said first, until ten minutes are left.
- The recording ends by itself while 4 MB are still free, or at a write that fails: "Disk full. Saved up to 14:32."
  What is on the disk is kept, finished and read as usual. Nothing is deleted to make room. The 4 MB are for finishing
  the files and saving the transcript: a disk filled to its last byte refuses both.
- With less than that free, or a folder that cannot be written, a recording does not start and says so.
- If the files or the transcript still cannot be saved, the sound stays, marked unread: the next start finishes it, and
  Read again reads it.
- At the next start a recording left half done is finished: its own side, and an other side left behind after the
  note was read, which marks the note to be read again with both sides. A side that cannot be read is kept, never taken
  for silence.
- What you typed is never dropped silently. My notes in the record window stay in the box and say "Your notes could not
  be saved: they stay here"; each change tries again, and at the end they go on the clipboard. A journal edit, a combined
  draft, a recording's title, points or edited line, a speaker's name, name forms and the note under a screenshot go on the clipboard when they cannot be written.
- A dictation's sound is written after the take. If it does not fit, a line at the screen's top right says how much was
  saved; the words go into the field as always. A nearly full disk is said there at most once an hour.

## Call notes

`engine/notes.py` turns a recording into a note in `data/notes/`: a title, a summary and a To do list.

- The live outline in the strip is rebuilt every 75 s from everything said so far.
- The outline and the final summary use the connected model (its fast model) only when the `callNotes` switch is on
  and the Mac is online. Off, the local text model writes them. Only the transcript text is sent, never audio.
- With the `shots` setting on (off by default; Settings: "Screenshots while recording"), `app/Shots.swift` keeps
  screenshots in the recording's shots folder, on this Mac only. It takes one when the screen changes and then stands
  still. `app/Transcript.swift` writes `brief.md`: what was said in time order, with each screenshot where it was
  taken. You can hand that file to a coding agent.
- **Screen video while recording** in Settings > Calls is off by default (`callScreenVideo`). It saves local
  `screen.mp4` for Call Studio, at most one changed frame per second and a still frame every five seconds.
  Capture skips paused calls, excluded apps, secure input, and locked or sleeping displays. Drafter windows stay hidden.
  Video uses the recorded audio clock, even dimensions up to 1280 pixels wide, and H.264 at a target 500 kbps.
  It stops before 250 MB or at four hours; audio continues. Only a finalized video becomes available for replay.
- Call Studio shows video duration and an end marker when audio runs longer. Dragging the timeline pauses playback;
  release seeks both tracks and resumes only when playback was active.
- The Calls & notes page in the window (`app/Recordings.swift`) lists every recording, searches all of them and
  has Read again (⌘R).
