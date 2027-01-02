# AI summaries

- Status: Shipped 2026-03-12, [PR 4](https://github.com/jessiegibson/deep-state/pull/4)
- Works on: Mac, iPhone

## Requirement

Source: [Roadmap](../current_roadmap.md) 3.1, dated 2026-02-19.

> After transcription, generate a structured summary of the meeting: key topics, action items, decisions made. This should run on-device if possible (using a local model) to maintain the privacy-first approach.

## What shipped

- RUN SUMMARY on any transcript, with six templates: general meeting, daily standup, sales call, interview, lecture, action items only.
- Five providers: Anthropic, OpenAI, Gemini, KIMI and Ollama.
- The summary saves into `transcript.md`. Running again replaces the last one.

## Changed from the requirement

- On-device is a choice, not the default. Ollama runs locally. The default is Anthropic, a cloud service with your own API key.
- A summary never runs by itself. You press RUN SUMMARY.

## Later changes

- 2026-12-25, [PR 33](https://github.com/jessiegibson/deep-state/pull/33): a new summary no longer sends the old summary along with the transcript.

## Open

- Settings shows a FORMATTING PROVIDER choice. No code uses the setting.
