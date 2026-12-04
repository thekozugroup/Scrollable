# Capture tutorial comparison

The build 144 reference shows a 290 × 329 Shortcut card, a partial neighboring Copy card, six page indicators, and a Try it button. Scrollable now renders a Shortcut card and neighboring preview, with six accessible page controls and keyboard navigation. The visible Copy text is limited to the portion observed in the reference; other lesson descriptions remain Scrollable's existing guidance.

Try it opens the same global capture picker as the existing shortcut. Saving from that picker uses the active library captured when the draft opens. The onboarding folder chooser occurs later; a capture saved before changing folders remains in the library where it was saved.

The offscreen native fixture rendered the tutorial without a foreground window and detected Shortcut, Try it, and the introduction. It does not exercise button activation, save a capture, or establish pixel-level parity. No screen-recording or login-item setting was changed in this check.

## Signed Preview 13 native Try it

The signed universal build 13 app, Share extension, and widget each reported build 13. Source was `676db8646793c1fcd561051cd3ab1a9ca402788e`. The first launch went straight to Library. A fresh launch with a disposable preferences home and a process-local `-finishedWelcome NO` argument opened Welcome.

On **Capture from anywhere**, clicking **Try it** opened standalone **Quick Capture**. A CUA N keystroke left the picker open. Clicking **Note** opened **New Note**. Saving a synthetic title and body returned to the tutorial. **Launch at login** stayed unchecked and was never clicked. Next, continuing without screen access, skipping AI, and opening the same vault completed onboarding. Library showed the tutorial note, and a read-only vault check confirmed the saved title and body.

## Preview 62 feedback

**Try it** opens Quick Capture. The **Shortcut received** acknowledgment is driven by the global shortcut event. The offscreen SwiftUI fixture confirmed the acknowledgment is absent at first and appears after the event. This fixture did not activate **Try it**. The paired first-run interaction in Build 144 remains open.
