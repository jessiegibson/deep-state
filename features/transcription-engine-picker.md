# Transcription engine picker

- Status: Planned, not built. Written 2027-01-01.
- Works on: Mac

## Requirement

Jessie, 2027-01-01.

> Can we add a drop down in the settings to select the transcription service so that we can test the accuracy between Apple Speech and Whisper, small? Does Apple Speech & Whisper handle other languages?

Language selection is a separate feature. See roadmap 2.5.

Exact job text for the factory, written 2027-01-01.

````text
Transcription engine picker in Settings (macOS target only)

Goal
Settings gets a dropdown that picks which engine transcribes: Whisper Small or Apple Speech.
The user changes it, presses RETRANSCRIBE on a recording in the Library, and compares the new
transcript.md with the old text the app already keeps in transcript.previous.md.

Behavior
- New card in Settings, right after GENERAL, titled TRANSCRIPTION. One dropdown labeled
  "Engine" with two choices: "Whisper Small" (default) and "Apple Speech". One caption under
  it: "Used for new recordings, imports and RETRANSCRIBE. Both run on this Mac."
- The Whisper label comes from WhisperModelPreference.selected.displayName
  ("Whisper \(displayName)"), so the name stays true if the model changes.
- The choice persists in UserDefaults under "pref_transcription_engine". A missing or unknown
  value means Whisper.
- The engine is read at the start of every transcription. No restart needed.
- The chosen engine runs first and the other one is the fallback. With Whisper chosen,
  the order and the results stay as they are today.
- Every successful transcript body starts with one line naming the engine that produced the
  text, then a blank line, then the transcript:
      _Transcribed with Apple Speech_
  When the fallback produced the text, the line says so:
      _Transcribed with Whisper Small (Apple Speech returned no transcript)_
  Without this line a silent fallback would make the comparison wrong.
- Placeholders for no speech and for failure carry no engine line.
- noSpeech and failed keep today's rule: when neither engine produces text, a clean Whisper
  run means noSpeech, and a Whisper error or an unloaded model means failed with that reason.

Where the code goes
- New MeetingAgent/Transcription/TranscriptionEngine.swift, macOS only: the enum (whisper,
  appleSpeech), its display name, and the stored preference, in the style of
  WhisperModelPreference.
- MeetingAgent/Transcription/WhisperTranscriber.swift: split the Whisper attempt into its own
  method, then choose the order from the preference. Put the order, fallback, engine line and
  outcome rule in a small function that takes the two engines as closures, so tests need no
  model. Keep the status messages through onStatus, and name the engine that is running.
- MeetingAgent/Shared/LLMSettingsView.swift: the card, inside #if os(macOS), because the iOS
  target compiles this file too. Use a SwiftUI Picker with .pickerStyle(.menu), .nbCard() and
  NBDesign tokens. No new styles.
- Callers (MeetingManager, FileImportService) do not change.

Rules
- Whisper still loads at app start, whichever engine is chosen. It is the fallback.
- No #available checks. The floor is macOS 26.
- No new package or product.
- Update features/transcription-engine-picker.md: status, date, PR, and any change from this
  text.

Tests (MeetingAgentTests)
- Preference: nothing stored gives whisper, an unknown value gives whisper, a stored
  appleSpeech reads back. Use a separate UserDefaults suite, never .standard.
- Whisper chosen and Whisper returns text: Apple is not called, line names Whisper.
- Apple chosen and Apple returns text: Whisper is not called, line names Apple Speech.
- Apple chosen and Apple returns nil: Whisper runs, line names Whisper and the fallback.
- Apple chosen and Apple throws: same as nil.
- Neither returns text: clean Whisper run gives .noSpeech, Whisper error gives .failed with
  that error, and neither carries an engine line.
- TranscriptFile.replacingTranscriptSection keeps notes and summary when the new body starts
  with an engine line.

Out of scope for this job
Choosing a language, other Whisper sizes, other engines, iOS, showing two transcripts side by
side, scoring accuracy.

Done when
Build and all tests pass for the macOS scheme. By hand: switch to Apple Speech, retranscribe
one recording, and transcript.md starts with "_Transcribed with Apple Speech_" while the old
text sits in transcript.previous.md.
````
