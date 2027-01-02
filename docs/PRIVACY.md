# Privacy Policy

**Last updated: 1 January 2027**

This policy explains what Deep State Meeting Agent ("the app") does with your information. It applies to the app on macOS, iOS, and iPadOS, published by Solo AI ("we", "us").

**The short version.** The app has no user accounts and no server of ours. Your audio recordings, screen recordings, screenshots, and transcripts are written as files to a location you choose — a folder on your device, or your own iCloud Drive. We do not collect them, cannot access them, and never see them. There is no analytics, no advertising, and no tracking of any kind.

## Information we collect

**We collect nothing.** The app does not create an account for you, does not ask for your name or email, and does not transmit your content or usage to us. We operate no backend service that receives data from the app.

Everything described below is data the app creates and stores *on your own device or in your own iCloud account*, under your control.

## What the app records

The app records only after you tell it to. You press Record, or on a Mac you mark one meeting from your calendar for auto-start, and recording begins when that meeting begins. During the last minute before an auto-start, the Record screen shows a countdown with a Cancel button. Recording continues while you use other apps, and stops when you press Stop. On a Mac, macOS shows its own indicator whenever the microphone or screen capture is active. Each recording is saved in its own folder, in the location you choose: a folder on your device, or your own iCloud Drive.

There are four separate kinds of capture. Each one is described below.

### Microphone audio

The app records your voice through your device's microphone. This requires microphone permission. The audio is saved as a file in the recording's folder and used to produce a transcript.

### Device audio (Mac only)

On a Mac, the app also captures the sound playing on your computer, such as other people speaking on a video call. It does this in both Audio Only and Screen + Audio modes, so a call recorded on headphones includes both sides of the conversation. To record your microphone alone, set Call Audio to Mic Only before you record. Device audio is mixed with your microphone audio into the saved audio file.

macOS grants device audio through its Screen & System Audio Recording permission. In Audio Only mode the app uses that permission for sound alone: macOS requires a small screen capture stream to deliver the audio, and the app discards that stream once the audio is extracted. No video is saved. If you deny the permission, Audio Only records your microphone alone.

### Screen recordings (Mac only)

When you choose **Screen + Audio** mode, the app records a video of the display you select, together with your microphone and device audio, and saves it as a video file. The screen recording is never transmitted to us or to any third party, and we have no ability to access it. We do not analyze the contents of your screen recordings: no text recognition, no image recognition, nothing read from what is shown on screen.

### Screenshots (Mac only)

Automatic screenshots are off unless you turn them on. When on, the app saves a still image of the display at the interval you pick, from every 15 seconds to every 5 minutes, while you record in either mode. During a recording you can also save a single screenshot with the Capture Now button or the Control-Command-S shortcut, even when automatic screenshots are off. You can create screenshots later from the video of a saved screen recording, in your Library.

To avoid saving hundreds of identical images when a slide stays on screen, the app compares each automatic screenshot with the last one it kept, using a 16 by 16 pixel grayscale thumbnail, on your device. This comparison detects only whether the screen changed. It does not read text, recognize faces, or identify anything shown on screen. Screenshots are saved as JPEG images in a screenshots folder inside the recording's folder, with a list of their capture times. They are never transmitted to us or to any third party.

Screenshots use the same macOS Screen & System Audio Recording permission as screen recordings.

### iPhone and iPad

On iPhone and iPad, the app records microphone audio only. It does not record the screen, take screenshots, or capture device audio.

## Transcripts

To produce a transcript, the recorded audio is processed by a speech recognition model that runs **on your device**. If that model is unavailable, the app uses Apple's built-in speech recognition, set to run on your device only. Your audio is not uploaded for transcription.

Transcripts are saved as plain Markdown text files next to the recording.

You may delete any recording, screenshot, or transcript at any time by deleting its files. We retain no copy, because we never receive one.

## Calendar information

Calendar access is optional, and only the Mac app asks for it. If you grant it, the app reads the events left in your day and lists each one's title and start time. You can pick an event to title a recording, or mark one for auto-start. The app does not show, save, or send the names of the people invited.

Your calendar is read on your device and is never sent to us. If you use an event's title for a recording, the app saves that title in the transcript file. If you decline calendar access, the rest of the app works normally, and you title and start recordings yourself.

## Where your files are stored

You choose the storage location when you first set up the app, and can change it at any time in Storage Settings:

- **A folder on your device** that you select. The app can write only to the folder you picked.
- **Your iCloud Drive**, in the app's own container within your personal Apple Account. This is what lets recordings appear on your other devices. Files stored there are governed by [Apple's privacy policy](https://www.apple.com/legal/privacy/); we have no access to your iCloud account.

Recordings are saved as ordinary files. You can open, move, back up, or delete them with Finder or the Files app without involving the app.

## Retention and deletion

Your recordings stay until *you* delete them. The app never deletes them on its own and never expires them. To delete a recording, remove its folder — that is the complete and final deletion, because no other copy exists. We hold no backup and cannot recover a deleted recording for you.

## Network connections the app makes

The app connects to the internet in only two situations:

1. **Downloading the transcription model.** The app downloads the speech recognition model it runs locally from Hugging Face, the service that hosts it. This starts the first time you open the app. If the app needs Apple's built-in speech recognition instead, your device downloads the speech files for it from Apple. None of your content is sent.
2. **The optional AI summary feature**, described below, and only if you have set it up and asked for a summary.

Apart from these, the app does not communicate over the network. It does not phone home, check in, or report usage.

## Optional AI summaries

The app can generate a written summary of a transcript using an external AI provider. **This feature is off unless you turn it on**, and turning it on requires you to supply your own API key for a provider you have your own relationship with.

When you explicitly ask for a summary of a specific transcript:

- The **text of that recording's transcript file** is sent to the provider you selected — currently one of Anthropic, OpenAI, Google Gemini, Moonshot (KIMI), or a local Ollama instance.
- **Your audio, video, and screenshots are never sent.** Only the text of the transcript file, which holds the title, the date, your meeting notes, and the transcript.
- Nothing is sent unless you press the button for that specific transcript.
- The provider's handling of that text is governed by their privacy policy and your agreement with them, not ours. We are not a party to it and receive nothing.

If you choose the **Ollama (Local)** option, the model runs on your own machine and the transcript does not leave your device. If you never configure an API key, this feature stays inactive and no transcript is ever sent anywhere.

Your API keys are stored in your device's Keychain. We never see them.

## Sharing with third parties

We do not sell, rent, share, or disclose your information — because we do not have it. There are no advertisers, data brokers, analytics vendors, or partners of any kind receiving anything from this app.

The only circumstance in which any of your content reaches a third party is the optional AI summary feature described above, which you must deliberately configure and invoke, and which sends only the text of the transcript file, including its title and your meeting notes.

## Analytics and tracking

None. The app contains no analytics SDK, no crash reporting service of ours, no advertising identifier, and no tracking across apps or websites. We do not build a profile of you.

If you choose to send Apple crash and usage data through your device's own settings, that goes to Apple under Apple's terms; it is anonymized and contains none of your recordings.

## Children

The app is not directed at children under 13, and we do not knowingly collect information from anyone — including children — because we do not collect information at all.

## Your rights

Privacy laws such as the GDPR and CCPA give you rights to access, correct, export, or delete personal data a company holds about you. We hold none, so there is nothing for us to produce or erase. Your recordings are already in your possession, in open file formats, and you can copy or delete them at will.

If you would like this confirmed in writing for your records, email us and we'll respond.

## Recording other people

Laws about recording conversations differ by country, state, and province — some require the consent of everyone involved. The app does not notify other participants that you are recording. Complying with the law where you are, including telling people when required, is your responsibility.

## Changes to this policy

If we change this policy we'll update the date at the top of this page and, for anything material, note the change in the app's release notes. Because the app collects nothing, changes are most likely to be clarifications rather than expansions of what we do.

## Contact

Questions about this policy or about your data:

**YOUR_SUPPORT_EMAIL**

---

Deep State Meeting Agent is made by Solo AI. Not affiliated with Apple Inc.
