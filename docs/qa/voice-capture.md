# Native voice capture

The published Mac guide describes immediate recording, Pause and Resume, a checkmark or Command-Return to save, and discard via X or closing the widget. Those are the reference behaviors for this change. [Resurf voice notes](https://resurf.so/guides/voice-notes)

Scrollable routes existing Voice and Record actions into a nonmodal panel. Opening Voice again brings the existing session forward. The session holds its recorder and delegate until finalization, shows elapsed recorded time, and preserves the paused duration. Save waits for successful audio finalization before handing the file to the existing temporary import path. Discard and window close stop and remove an unsaved file. After explicit Save, closing is disabled until import completes. A changed target vault discards the recording and reports why.

If microphone access is denied, the panel offers a link to macOS Microphone settings and a Retry action. Recording setup, resume, encoding, and finalization errors are visible. Existing transcription behavior is outside this change.

The in-process fixture generated synthetic audio and used a simulated recorder. It dispatched a synthetic Command-Return to the production SwiftUI controls in a never-ordered panel, and verified pause/resume duration, one import after successful finalization, discard cleanup, empty-save protection, and failed-finalization cleanup. It did not request microphone access, change TCC, record a user, or exercise the real recorder callbacks or physical popup clicks. The real microphone and permission retry remain native acceptance checks.

## Preview 13 controlled comparison

The public guide describes starting Voice through the capture shortcut, immediate recording, pause and resume, Command-Return to save, and close or X to discard. It also describes automatic transcription after save. The guide does not specify the denied-permission screen. These statements are published behavior, not a live build-144 comparison.

Preview 13 source and a synthetic in-process test confirm denial and restriction states, explicit retry, cancellation during authorization, pause and resume, Command-Return to save, and Escape to discard. The fixture used the packaged Preview 13 helper and a disposable vault: after a forced import error, Retry Save retained and imported the same synthetic AIFF bytes to the original Space, recorded the capture as `audio`, and reopened it as 800 frames at 8 kHz. It did not play the audio, use a real recorder, trigger a permission prompt, or verify the graphical panel in either build. Preview 13 offers manual on-device transcription in the reader; automatic transcription and reference transcript presentation remain gaps.

An audio-device inventory reported only the built-in MacBook Pro microphone as an input and the built-in speakers as output; no loopback or test input was reported. No input stream was opened and no permission state changed. Actual denied/approved behavior, device recording, playback, and a paired build-144 comparison remain unverified pending a controlled test and GUI access.
