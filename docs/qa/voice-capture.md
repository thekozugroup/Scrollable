# Native voice capture

The published Mac guide describes immediate recording, Pause and Resume, a checkmark or Command-Return to save, and discard via X or closing the widget. Those are the reference behaviors for this change. [Resurf voice notes](https://resurf.so/guides/voice-notes)

Scrollable routes existing Voice and Record actions into a nonmodal panel. Opening Voice again brings the existing session forward. The session holds its recorder and delegate until finalization, shows elapsed recorded time, and preserves the paused duration. Save waits for successful audio finalization before handing the file to the existing temporary import path. Discard and window close stop and remove an unsaved file. After explicit Save, closing is disabled until import completes. A changed target vault discards the recording and reports why.

If microphone access is denied, the panel offers a link to macOS Microphone settings and a Retry action. Recording setup, resume, encoding, and finalization errors are visible. Existing transcription behavior is outside this change.

The in-process fixture generated synthetic audio and used a simulated recorder. It dispatched a synthetic Command-Return to the production SwiftUI controls in a never-ordered panel, and verified pause/resume duration, one import after successful finalization, discard cleanup, empty-save protection, and failed-finalization cleanup. It did not request microphone access, change TCC, record a user, or exercise the real recorder callbacks or physical popup clicks. The real microphone and permission retry remain native acceptance checks.
