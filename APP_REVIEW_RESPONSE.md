# App Review Response — Submission 9e44fb4b-a619-4ceb-9437-537b42eb24c6

Rejection date: 2026-08-19 · Version reviewed: 0.8 (20260626)

Five issues were raised. Three are fixed in code (2.4.5(i), 5.1.1(iv), 5.2.5); two need
action outside the repo (1.5 Support URL, 2.1 screen-recording questionnaire).

Apple's note applies to all of it: **do not upload a new binary just to answer questions.**
2.4.5(i) and 2.1 are answered by replying in App Store Connect. The binary changes below
ride along with the next build, which requires a Developer Reject first.

---

## 1. Guideline 2.4.5(i) — unused entitlements — FIXED IN CODE

Apple flagged three entitlements with no matching functionality:

| Entitlement | Verdict | Where it came from |
| --- | --- | --- |
| `com.apple.security.network.server` | Not used — removed | `ENABLE_INCOMING_NETWORK_CONNECTIONS = YES` |
| `com.apple.security.files.downloads.read-write` | Not used — removed | `ENABLE_FILE_ACCESS_DOWNLOADS_FOLDER = readwrite` |
| `com.apple.security.device.camera` | Not used — removed | `ENABLE_RESOURCE_ACCESS_CAMERA = YES` + entitlements file |

None of the three had a call site. The only `AVCaptureDevice` usage in the app is
`.audio` (microphone); there is no video capture path at all.

The important part: two of the three were **not in `MeetingAgent.entitlements`**. They were
injected at build time by Xcode's `ENABLE_*` build settings in `project.pbxproj`, which is
why an earlier cleanup of the entitlements file did not remove them from the shipped binary.

Verified on the built product:

Remaining entitlements, all with a live call site:

- `com.apple.security.app-sandbox` — required for Mac App Store distribution
- `com.apple.security.device.audio-input` — microphone recording (`AudioRecorder`)
- `com.apple.security.files.user-selected.read-write` — user-chosen save folder
- `com.apple.security.network.client` — WhisperKit model download; optional LLM summary
- `com.apple.security.personal-information.calendars` — `CalendarManager`, meeting titles
- iCloud container / ubiquity / CloudDocuments — iCloud Drive sync of recordings

### Suggested reply in App Store Connect

> Thank you for the review. All three entitlements were unused and have been removed from
> the binary:
>
> - `com.apple.security.network.server` — the app never listens for incoming connections.
> - `com.apple.security.files.downloads.read-write` — the app writes only to a folder the
>   user explicitly chooses, or to its iCloud container.
> - `com.apple.security.device.camera` — the app has no camera or video-capture feature.
>   All capture is microphone audio and, optionally, ScreenCaptureKit screen recording.
>
> All three were injected by Xcode build settings rather than declared in our entitlements
> file, which is why they persisted after an earlier cleanup. The next build will contain
> only: app-sandbox, audio-input, user-selected file access, network client (for
> on-device transcription model download), calendars, and our iCloud container.

---

## 2. Guideline 5.1.1(iv) — permission pre-prompts — FIXED IN CODE

Two specific complaints, both in `MeetingAgent/Views/OnboardingView.swift`:

1. The button read **"GRANT PERMISSION"**. → now reads **"CONTINUE"**.
2. A **BACK** button let the user leave the explanation screen without the system prompt
   ever firing. → BACK is removed from onboarding entirely; `CONTINUE` on a permission
   step always calls the system request before advancing.

The explanation copy was also rewritten to state plainly what the data is used for and that
macOS will ask next, rather than reading as a pitch for granting access.

Applies to all four permission steps (microphone, screen recording, speech recognition,
calendar), not just the two Apple named.

---

## 3. Guideline 5.2.5 — "macOS" in the app name — FIXED IN CODE + ASC ACTION NEEDED

Root cause found: the macOS target's **Release** configuration had drifted to
`PRODUCT_BUNDLE_IDENTIFIER = com.soloai.meetingAgentMacOS` while Debug kept
`com.soloai.deepState`. Archive builds are always Release, so uploads landed on the
duplicate App Store Connect record named "Deep State Meeting Agent MacOS" — the name Apple
is objecting to. On top of that, `PRODUCT_NAME = $(TARGET_NAME)` made `CFBundleName`
literally "Deep State Meeting Agent MacOS".

Fixed in the project file:

- Release `PRODUCT_BUNDLE_IDENTIFIER` → `com.soloai.deepState` (matches Debug)
- `PRODUCT_NAME` → `"Deep State Meeting Agent"` on both configs
- Product reference and scheme `BuildableName` updated to match

Verified: `CFBundleName` and `CFBundleDisplayName` are both "Deep State Meeting Agent",
`CFBundleIdentifier` is `com.soloai.deepState`.

**This is the second time this drift has happened** (first: commit `89e787c`, 2026-07-21).

### Still needs doing in App Store Connect

- Rename the app record so the name contains no "macOS" / "Mac OS" / "MacOS".
- Confirm the next upload attaches to the `com.soloai.deepState` record, not the duplicate.
- Delete or abandon the orphaned duplicate record.

---

## 4. Guideline 1.5 — Support URL — NEEDS A REAL PAGE

`https://github.com/jessiegibson/deep-state` is not a support page. Apple wants a page a
user can land on and get help from.

Cheapest fix that satisfies review: a GitHub Pages site, or even a public repo page whose
README is a genuine support document. It must include:

- What the app does, in a sentence
- A contact method that reaches a human — a support email address is enough
- Basic help: how to grant permissions, where recordings are saved, how to change the
  save location, how to report a bug
- A link to the privacy policy

Then update the Support URL field in App Store Connect. No binary change needed.

---

## 5. Guideline 2.1 — screen-recording questionnaire — REWRITTEN 2026-12-17

Rewritten against `main` at ff2d547 plus the 2026-12-17 onboarding and privacy policy
changes. The earlier draft was wrong on two points after PR #17 and PR #22 merged
(2026-11-11): it said Audio Only uses no screen capture, and it said the app takes no
screenshots. Both are now false. If the earlier draft was already sent, open the reply
with the correction line below so the answers and the binary never disagree.

Replace `PRIVACY_POLICY_URL` with the published privacy page before sending.

> **Correction to our earlier reply.** Since our previous answers, the build under
> review adds two features that use the same macOS Screen & System Audio Recording
> permission: optional screenshots, and capture of device audio in Audio Only mode. The
> answers below describe the current build in full and replace our earlier answers.
>
> **Please describe all app features which use screen recording.**
>
> Three user-started features use the macOS Screen & System Audio Recording permission:
>
> 1. Screen recording. In "Screen + Audio" mode the app uses ScreenCaptureKit to record
>    a video of the display the user selects, saved as a QuickTime movie.
> 2. Screenshots. Off by default. When the user turns Screenshots on, the app saves a
>    still JPEG image of the display at an interval the user picks (15 seconds to
>    5 minutes) while a recording is running, in either mode. The user can also extract
>    still images from the video of a screen recording they already saved.
> 3. Device audio. In both modes the app captures the sound playing on the Mac, such as
>    the other participants on a call, so a call recorded on headphones includes both
>    sides. In "Audio Only" mode macOS requires a screen capture stream to deliver this
>    audio. The app runs that stream at 320x180 and about 1 frame per second, extracts the
>    audio, and discards the video. No video is saved in Audio Only mode.
>
> Every feature starts only when the user presses Record and stops when they press Stop.
> There is no background, hidden, or automatic capture. The permission is optional: if
> the user declines, Audio Only still records the microphone, and the onboarding screen
> says so.
>
> **What data does the app collect via screen recording?**
>
> Only what the user chose to record, saved as files in the user's own storage:
>
> - A video file of the selected display (Screen + Audio mode).
> - JPEG still images of the display, if Screenshots is on, with a JSON file listing
>   their capture times.
> - The sound playing on the Mac, mixed with the microphone into the recording's audio
>   file and used to produce a text transcript on the device.
>
> The app does not analyze screen content. There is no text recognition, no image
> recognition, and no metadata extraction. The only processing of screenshot pixels is
> a duplicate check: each new screenshot is reduced to a 16x16 grayscale thumbnail and
> compared with the last one kept, on the device, so an unchanged slide is not saved
> hundreds of times. The check answers only "did the screen change". The thumbnail is
> never stored or transmitted.
>
> **For what purposes are you collecting this information?**
>
> Solely to give the user a record of their own meeting: a video and stills they can
> review, and a searchable transcript of both sides of the conversation. The app is a
> personal meeting-notes tool. We do not use the data for analytics, advertising, model
> training, or profiling, and we never receive it.
>
> **Will the data be shared with any third parties?**
>
> No. Screen recordings, screenshots, and audio never leave the user's Mac or their own
> iCloud Drive. The app has no backend server and we receive no user content.
> Transcription runs on the device. The app has one optional feature, AI summaries, which
> is off until the user adds their own API key for a provider they choose. When the user
> presses the summary button for a specific transcript, the app sends the text of that
> transcript only, never audio, video, or screenshots, to that provider. Choosing the
> local Ollama option keeps even the transcript on the Mac.
>
> **Where will this information be stored?**
>
> Only where the user chooses during setup: a local folder they pick with the system file
> picker, or the app's own container in the user's personal iCloud Drive. Each recording
> gets its own timestamped folder of ordinary files (video, audio, transcript, and a
> `screenshots` folder when used). The user can move or delete them in Finder at any
> time. We have no access to either location.
>
> **Which are the relevant sections of your privacy policy?**
>
> "What the app records", with its subsections "Device audio (Mac only)", "Screen
> recordings (Mac only)", and "Screenshots (Mac only)", plus "Optional AI summaries" and
> "Sharing with third parties". PRIVACY_POLICY_URL
>
> **Please quote the specific language.**
>
> From "Device audio (Mac only)": "In Audio Only mode the app uses that permission for
> sound alone: macOS requires a small screen capture stream to deliver the audio, and the
> app discards that stream once the audio is extracted. No video is saved."
>
> From "Screen recordings (Mac only)": "The screen recording is never transmitted to us
> or to any third party, and we have no ability to access it. We do not analyze the
> contents of your screen recordings: no text recognition, no image recognition, nothing
> read from what is shown on screen."
>
> From "Screenshots (Mac only)": "Screenshots are off unless you turn them on. [...] This
> comparison detects only whether the screen changed. It does not read text, recognize
> faces, or identify anything shown on screen. [...] They are never transmitted to us or
> to any third party."
>
> From "Optional AI summaries": "Your audio, video, and screenshots are never sent. Only
> the text."

### Check before sending

- Every quote above matches `docs/PRIVACY.md` word for word. If the policy changes,
  re-quote it.
- The published privacy page shows the 17 December 2026 version, not the August one.
- `ScreenRecorder.audioOnlyCapture` still runs at 320x180, about 1 fps. If someone changes
  it, update answer 1.
- Screenshots still default to OFF (`ScreenshotCapture.isEnabled = false`).

## Order of operations

1. Reply in App Store Connect to 2.4.5(i) and 2.1 — no binary needed.
2. Publish the support page and privacy policy; update both URLs in App Store Connect.
3. Rename the app record to drop "MacOS".
4. Developer Reject the current submission.
5. Bump `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`, archive, and confirm the upload
   attaches to `com.soloai.deepState`.
6. Before archiving, reset TCC so onboarding can be retested from a clean state:
   `tccutil reset All com.soloai.deepState`
