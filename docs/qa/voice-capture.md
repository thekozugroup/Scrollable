# Native voice capture

The published Mac guide describes immediate recording, Pause and Resume, a checkmark or Command-Return to save, and discard via X or closing the widget. Those are the reference behaviors for this change. [Resurf voice notes](https://resurf.so/guides/voice-notes)

Scrollable routes existing Voice and Record actions into a nonmodal panel. Opening Voice again brings the existing session forward. The session holds its recorder and delegate until finalization, shows elapsed recorded time, and preserves the paused duration. Save waits for successful audio finalization before handing the file to the existing temporary import path. Discard and window close stop and remove an unsaved file. After explicit Save, closing is disabled until import completes. Save and Retry retain the vault and Space selected when the recording started.

If microphone access is denied, the panel offers a link to macOS Microphone settings and a Retry action. Recording setup, resume, encoding, and finalization errors are visible. Existing transcription behavior is outside this change.

The in-process fixture generated synthetic audio and used a simulated recorder. It dispatched a synthetic Command-Return to the production SwiftUI controls in a never-ordered panel, and verified pause/resume duration, one import after successful finalization, discard cleanup, empty-save protection, and failed-finalization cleanup. It did not request microphone access, change TCC, record a user, or exercise the real recorder callbacks or physical popup clicks. The real microphone and permission retry remain native acceptance checks.

## Preview 13 controlled comparison

The public guide describes starting Voice through the capture shortcut, immediate recording, pause and resume, Command-Return to save, and close or X to discard. It also describes automatic transcription after save. The guide does not specify the denied-permission screen. These statements are published behavior, not a live build-144 comparison.

Preview 13 source and a synthetic in-process test confirm denial and restriction states, explicit retry, cancellation during authorization, pause and resume, Command-Return to save, and Escape to discard. The fixture used the packaged Preview 13 helper and a disposable vault: after a forced import error, Retry Save retained and imported the same synthetic AIFF bytes to the original Space, recorded the capture as `audio`, and reopened it as 800 frames at 8 kHz. It did not play the audio, use a real recorder, trigger a permission prompt, or verify the graphical panel in either build. Preview 13 offers manual on-device transcription in the reader; automatic transcription and reference transcript presentation remain gaps.

An audio-device inventory reported only the built-in MacBook Pro microphone as an input and the built-in speakers as output; no loopback or test input was reported. No input stream was opened and no permission state changed. Actual denied/approved behavior, device recording, playback, and a paired build-144 comparison remain unverified pending a controlled test and GUI access.

## Automatic on-device transcription

Settings → Voice offers an opt-in for new recordings. After audio saves, Scrollable requests Apple's Speech Recognition authorization on first use and requires a recognizer that supports on-device processing. The resulting transcript is saved only if the capture has not changed since creation. A failed or interrupted transcription leaves the saved audio available for manual transcription. The synthetic fixture covers a successful transcript, duplicate suppression, denied transcription, and a concurrent user edit using a disposable vault; it does not request speech authorization or run a real recognizer. Automatic jobs do not resume after the app exits. The reference guide describes automatic transcription but does not establish parity for these failure states. [Resurf voice notes](https://resurf.so/guides/voice-notes) · [Apple Speech authorization](https://developer.apple.com/documentation/speech/asking-permission-to-use-speech-recognition) · [Apple on-device requirement](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest/requiresondevicerecognition)

## Bounded live-test preflight

For the requested build 144 and Preview 15 comparison, neither app appeared in macOS Microphone settings before the test. The build-144 reference Library showed 0 active captures, 29 in Trash, and Sync off for this device. No recording or microphone permission prompt was initiated, and no privacy or Sharing setting was changed.

A disposable native control verified that an independent Accessibility click could activate Save while a separate watchdog was armed to terminate the control after 2.2 seconds. PID-targeted Command-Return did not activate that control. This preflight does not verify either production recorder's Save target or cover a user-controlled permission prompt that could start recording immediately after approval. The live comparison remains open until permission handling and an independently timed production stop can be coordinated without leaving an unsupervised start-on-grant request.

A follow-up guarded Preview 15 attempt found the menu-bar Voice item through Accessibility. The menu action returned success; an independent watchdog terminated the verified task-owned process 2.2 seconds after it was armed. The permission prompt and recorder state were not observed during that interval. Afterward the disposable vault contained zero captures and no `.m4a` file was found in the task scratch; Microphone settings still did not list Scrollable. This does not prove whether recording briefly began, so the candidate's three-second allowance is treated as consumed. No permission or Sharing setting was changed. The build-144 live check remains unattempted.

The build-144 follow-up confirmed 0 active captures, no Spaces, 31 entries in Trash and Sync off on this Mac. The [receipt test](reference-receipt.md) accounts for the two additional synthetic Trash entries since the earlier preflight. The permission prompt and the production Save control could not be verified together within an independently enforced three-second window. The task closed the reference app without invoking Voice, and its allowance remains unused.

### Preview 234 microphone preflight

System Settings opened to Privacy & Security → Microphone. Its Accessibility tree did not expose a Resurf or Scrollable permission row. No app permission state was inferred, no switch was changed, and neither production recorder opened. The paired live checks still require verified app-level permission states and a confirmed stop path within the approved three-second limit.

The current Swift fixture passed simulated denial, restriction, retry, approval and cancellation while authorization was pending. It also passed Command-Return, pause and resume, single save, discard, recovery of the exact audio bytes after a failed save, and stale-edit protection for automatic transcription. The recorder and authorization decisions were injected. The fixture used no microphone hardware.

## Audio and Voice Note classification

Build 144's public CLI imported a synthetic WAV as `audio` into a disposable vault. `capture list --type audio` included it and `capture list --type voiceNote` returned zero results. The publisher documents Voice Note and Audio as separate capture types and describes Transcript and Notes tabs for Voice Note. Scrollable's capture filter already exposes both types, but its recorder currently saves as `audio`. A paired recording is still needed to verify Build 144's saved type and reader states. This check used generated silence and did not access the microphone. [Voice notes guide](https://resurf.so/guides/voice-notes) · [CSV type guide](https://resurf.so/guides/csv-format)

After Preview 211, Scrollable's recorder saves new captures as `voiceNote`. Standalone file imports still use `audio`. The CLI listed one synthetic capture under each type. The reader sends both kinds through the existing audio player and waveform preview. Existing Audio captures retain their type because the earlier stored records do not identify which came from the recorder. Native comparison of the separate Transcript and Notes tabs and the two live microphone checks remains open.

## Voice Note reader in Preview 212

Scrollable presents a saved transcript and an independent capture note in two tabs under the audio player. The Notes tab uses the existing capture-note editor and its version check. A disposable native capture with different synthetic text in each field exercised both tabs. Peek continues to use the waveform, and ordinary Audio continues to use the previous transcript controls. Build 144's exact screen layout, AI note generation and live microphone handling remain open. [Resurf voice notes](https://resurf.so/guides/voice-notes)

## Voice settings in Preview 261

The retained Build 144 Voice pane shows a Transcription card with two choices above Language and Model. Scrollable uses that order. On-device uses macOS Speech Recognition and the system language by default. Cloud offers auto-detection and five explicit languages. It sends saved M4A recordings up to 25 MB to OpenAI's transcription endpoint after the user connects OpenAI and enables automatic uploads. Replacing or removing the OpenAI credential clears upload consent. Removing it also returns the pane to On-device. [Resurf voice notes](https://resurf.so/guides/voice-notes) · [OpenAI transcription API](https://developers.openai.com/api/reference/resources/audio/subresources/transcriptions/methods/create)

The offscreen native render test verified the On-device and Cloud sections, the model, the separate opt-in and a French language selection. Offline provider fixtures verified the address, multipart audio bytes, the language hint, cancellation before credential access, and rejection of unmanaged paths, symbolic links and hard links. The native automatic job still writes through a capture revision check. The manual reader fallback uses macOS Speech Recognition.

Build 144's local model downloads, service-backed Cloud workflow, reader re-transcription and live microphone states remain open. Scrollable currently uses one cloud model and keeps automatic transcription off until enabled. This comparison used no microphone and sent no audio to a provider.

## Voice Note re-transcription in Preview 262

The Transcript tab uses the selected transcription mode for Voice Notes. Cloud asks for approval before sending the selected recording. After recognition, the reader previews the proposed text with Replace Transcript and Discard. Replacing a transcript checks the active library, managed attachment path, original text and current capture revision. The reader displays the committed body, including when opened through the CLI. Standalone Audio keeps its on-device append behavior. [Resurf Voice notes and AI guide](https://resurf.so/guides/voice-ai)

The native fixture used synthetic audio and the packaged Rust helper. It verified replacement, rejection of a stale proposal, preservation of the recording bytes, and standalone Audio append. Live recognition, the reference reader's confirmation and a paired reader screen comparison remain open.

The Build 144 public CLI imported a synthetic M4A in a disposable native vault. It listed one Audio capture and zero Voice Notes. That route leaves the reference Voice Note reader unverified. No microphone was used.

## Local Voice models in Preview 263

In Build 144, the Voice model menu listed Tiny English (39 MB), Base English (142 MB), Small English (466 MB), and Base multilingual (142 MB), with Base English selected. The language menu listed Auto detect, English, Spanish, French, German, and Hindi. Opening and closing each menu left the selected values in place.

Scrollable presents the four choices, offers download, progress, cancellation and removal, and verifies each downloaded size and SHA-256 before installation. The weights are pinned to an upstream Whisper model revision. Tiny English uses the upstream Q8 file and shows 42 MB in the menu. The build also offers an Apple Speech option for existing settings. English models use English. The Base multilingual model accepts the selected language or auto-detects it. [Whisper model sources](https://huggingface.co/ggerganov/whisper.cpp/tree/5359861c739e955e79d9a303bcbc70fb988958b1)

A native fixture downloaded and verified Tiny English, converted a synthetic M4A to 16 kHz mono PCM, transcribed it through the Rust helper on Apple silicon, and removed the test model. It recognized “Design inspiration starts with a quiet moment and a clearer idea.” The input said “clear idea.” The settings fixture verified the initial model row, language, legacy selection, and rejection of a bad checksum. Live microphone, paired speech accuracy, the larger downloads and Intel inference remain open. The local engine currently limits recordings to 30 minutes.

## Voice card layout in Preview 264

Compared a 660-point light-appearance settings render with the retained Build 144 Voice pane. The card's left edge, top, bottom and two row dividers are visually within two pixels at the 480-pixel comparison scale. The Language and Model menus use trailing downward chevrons. Both Scrollable modes render the Language, Model, privacy text and automatic-transcription control. The compact Download button, tile artwork, dark appearance and extra automatic-transcription control remain differences or unchecked states.

## Disconnected Cloud and dark Voice in Preview 265

Build 144 listed Connect for OpenAI in Providers. Clicking Cloud kept On-device selected and inserted an informational line above the Language divider. Accessibility exposed the line as text. In dark appearance the Voice card and the Download button had lighter fills than the window background. The reference theme was restored to System after inspection.

Scrollable shows the disconnected message in that position and clears it on an On-device selection or when leaving Voice settings. The existing automatic Cloud consent remains separate. The dark render checks the hint, the local model controls and the local privacy line. No provider connection was made, and no recording was opened. Live connected Cloud, exact dark color matching and the microphone acceptance checks remain open.

In the downloaded Preview 265 app, a clean test library opened in dark appearance. A foreground Cloud click kept On-device selected, exposed the message as text and left the local privacy line visible. Clicking On-device cleared the message. The fixture rendered dark and light states and packaged MCP and local replica checks passed.

## Default Voice controls in Preview 267

The retained light Build 144 Voice pane showed Base English as not downloaded, with no automatic-transcription row. The 660 × 660-point Scrollable render now matches that control hierarchy. The mode symbols are closer in size, with a different laptop outline. The comparison uses a retained foreground reference and an offscreen candidate. The private side-by-side image has SHA-256 `d0a18bb18b1b5d4bd6aba2f36be75541cb87d0d8a1b226753bba8c70fc862450`.

The native fixture verified that the switch is hidden before configuring local transcription. Its dark render with the disconnected Cloud hint also omitted the switch. The fixture checked an existing automatic-transcription preference and a synthetic configured Cloud mode. The switch is available when a local model is installed or macOS Speech Recognition is selected. Existing opt-ins stay visible so the user can turn them off after removing a model. Cloud continues to require explicit upload consent. A paired configured Voice pane and microphone approval and denial recovery remain open.

## Generated voice fixtures in Preview 305

Build 144 preview reported one valid row for a `voiceNote` CSV with a generated WAV and separate Markdown, and again for a row with generated AAC and no Markdown. Both imports created zero captures and reported one failed row. A CSV control with the same AAC and type `audio` failed at the same stage. The public file command accepted that AAC as Audio. Public Get confirmed its attachment metadata, and the synthetic capture returned to recoverable Trash. The active reference library returned to nine captures. [Publisher CSV format](https://resurf.so/guides/csv-format)

Scrollable imported the WAV row, retained the file bytes, and opened the saved transcript and personal note in separate reader tabs. MCP returned both text fields. The inspector now shows **Voice note** using the same label as the library filter. The light Voice settings comparison measured the reference Download button at 85.5 × 30 points and Scrollable's at 86 × 30. Preview 305 aligns its text and outline more closely and uses the circular Voice sidebar glyph. No model was downloaded and neither microphone acceptance check was exercised.
