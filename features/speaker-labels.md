# Speaker labels

- Status: Planned, not built. Checked 2027-01-01.
- Works on: Mac
- Replaces: [speaker-diarization-v1.md](speaker-diarization-v1.md)

## Next step

Test SpeakerKit by ear on 3 real recordings. [PR 34](https://github.com/jessiegibson/deep-state/pull/34), open, holds the test tool. Build starts only after a pass:

- The speaker count is right in at least 2 of the 3 recordings.
- At least 18 of 20 turns have the right speaker in each recording.

## Decisions, from the product brief of 2026-12-26

| Choice | Default | Why |
|---|---|---|
| When labels appear | After the recording | Live labels need a paid Argmax product |
| Only one voice found | No labels | A solo note reads better as plain text |
| Real names | Second job | Names on top of wrong labels are worse than no names |
| iPhone app | Later | The Mac transcript code changes first |

Three jobs, in order:

1. Speaker labels in the transcript.
2. Rename Speaker 1 to a real name in the Library. The app rewrites every turn.
3. Label your own voice as You, from the microphone track.

Not planned: recognizing a voice across meetings, and labels while recording.

## Requirement for job 1

Exact job text for the factory, written 2026-12-27.

````text
Speaker labels in the transcript (macOS target only)

Goal
After a recording, import or retranscribe finishes, transcript.md shows who spoke when:

## Transcript

**Speaker 1** [00:00:04]: The quarterly numbers look strong.

**Speaker 2** [00:00:09]: Agreed, let's revisit the timeline.

Everything runs on the Mac after the recording ends. No change to the iOS target.

Engine
SpeakerKit from the package the app already pins, argmax-oss-swift exactVersion 1.0.0.
Add the SpeakerKit library product to the macOS app target. Never a *-cli product
(REGRESSION_REGISTER.md guard under Part 4). SpeakerKit assigns a speaker per word, so
WhisperKit must run with DecodingOptions(wordTimestamps: true) on this path. Merge with
DiarizationResult.addSpeakerInfo(to:) using the default .subsegment strategy. Reference
implementation that prints the exact output shape: scripts/speakerkit-spike/Sources/spike/main.swift.

Where the code goes
- MeetingAgent/Transcription/WhisperTranscriber.swift: pass wordTimestamps, keep the
  TranscriptionResult segments (with words) alongside the formatted text so diarization
  has timings. Do not change what TranscriptFormatter emits for the plain path.
- New MeetingAgent/Transcription/SpeakerLabeler.swift: owns the SpeakerKit instance
  (load once, like WhisperTranscriber does for WhisperKit), takes the audio URL plus the
  WhisperKit TranscriptionResult list, returns [SpeakerTurn] (speaker index, start, end,
  text). Merges consecutive segments by the same speaker into one turn.
- MeetingAgent/Recording/MeetingManager.swift: call the labeler after WhisperKit succeeds
  in stopAndTranscribe, stopAudioOnly, file import and retranscribe. The labeled text
  goes through the same TranscriptFile.replaceTranscript path the plain text uses.

Rules
- Labels appear only when 2 or more speakers are found. One speaker, a SpeakerKit error,
  the SpeechAnalyzer fallback path, or missing word timings all save the plain transcript
  exactly as today. Diarization failure is logged and never fails the save.
- Timestamps are hh:mm:ss from the start of the audio.
- Model download for SpeakerKit happens on first use with a status message through
  onStatus, the same way WhisperKit reports "Transcribing with AI...". Status text:
  "Finding speakers...".
- The pyannote weights are CC-BY-4.0. Add one attribution line to the About or Settings
  view: "Speaker detection: pyannote (CC-BY-4.0) via Argmax SpeakerKit". Use NBDesign
  tokens, no new styles.
- No #available checks. Floor is macOS 26.
- Update CLAUDE.md transcript.md format block to show the new label shape and the
  "one speaker means no labels" rule. Add a REGRESSION_REGISTER.md entry under Part 4
  saying the spike passed and the date.

Tests (MeetingAgentTests)
- SpeakerLabeler turn merging: three segments speaker 0, 0, 1 become two turns, text
  joined with one space, start from the first segment, end from the last.
- Clock formatting: 4.9 -> 00:00:04, 3661 -> 01:01:01.
- Single speaker result returns nil so the caller keeps the plain text.
- TranscriptFile.replacingTranscriptSection keeps notes and summary when the new body
  contains **Speaker N** lines (regression guard for the section splitter).

Out of scope for this job
Renaming speakers, labeling your own voice as You, live labels while recording, iOS.
Those are jobs 2 and 3 in the product brief.

Done when
xcodebuild build and test both pass for the macOS scheme, a 2-person recording made in
the app saves a transcript with Speaker 1 and Speaker 2 lines, and a solo recording saves
the same plain transcript it saved before this job.
````
