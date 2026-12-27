# SpeakerKit spike

Answers the question in REGRESSION_REGISTER.md Part 4 before any feature code: does
SpeakerKit (pyannote v4 on Core ML) label real meeting audio well enough?

Run on an Apple Silicon Mac with Xcode 26:

```bash
cd scripts/speakerkit-spike
swift run -c release spike "/path/to/2026-12-20 10-00-00/audio.m4a"
```

First run downloads the Whisper small model and the SpeakerKit models from Hugging Face.
Output goes to `audio.speakers.md` next to the recording, as timed turns:

```
**Speaker 1** [00:00:04]: The quarterly numbers look strong.
**Speaker 2** [00:00:09]: Agreed, let's revisit the timeline.
```

Pass `--speakers 3` to fix the count when checking whether clustering, not detection,
is the weak part.

Pass criteria from the product brief, on 3 recordings (2-person call, 3+ call, in a room):

- speaker count right in at least 2 of 3
- at least 18 of 20 turns, checked by ear, carry the right speaker

A miss stops the feature here. Another engine gets the same test.
