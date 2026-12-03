# macOS onboarding

## Resurf reference

Observed in the supplied Resurf 2.16.0 (144) GUI. The welcome window measured 820 × 580 points. The left 529 points held illustrations or interactive previews. The right rail used 28-point horizontal insets and bottom-aligned 38-point pill buttons.

Reference screenshots were captured locally during QA. They are excluded from the public source tree.

| Screenshot | Observed screen |
| --- | --- |
| `original-welcome.png`, `welcome-small.png` | Welcome with a moving masonry pattern, centered app mark, introduction, and Get started. |
| `original-step2.png` | Capture tutorial with six carousel options, Try it, Launch at login, Skip, and Next. Get started also revealed an empty library behind the welcome window. |
| `original-step3.png` | Screen capture was already reported as on. Continue advanced without changing permissions. |
| `original-step4.png` | Optional AI setup offered five providers, a credential field or local Ollama, and Continue without AI. |
| `original-step5.png` | Optional community links for Discord and X, with Skip. |
| `original-step6.png` | Seven-day Pro trial decision with purchase, license activation, and Start using Resurf. Inspection stopped here. |

The visible library had Library, Inbox, Starred, Tags, Trash, and Spaces in the sidebar. Its empty state offered Add capture and displayed ⇧⌘C. The onboarding steps before the trial offered no folder picker, so Resurf could not be directed to the requested synthetic vault through this flow. The underlying library path was unverified.

## Scrollable setup

The app presents `WelcomeView(model:onComplete:)` in an 820 × 580 point window. The preview uses 529 points. The 291-point action panel has 28-point horizontal insets and bottom-aligned 38-point buttons. Six dots show progress through setup.

| Step | What you can do |
| --- | --- |
| Welcome | Start guided setup or use **Skip to library** to open the current default vault. |
| Capture tutorial | Browse six lessons for the global shortcut and capture menu. Press ⇧⌘C on the Shortcut lesson to confirm that Scrollable received it. The tutorial shortcut test creates no capture. |
| Screen capture | Check the macOS authorization state. **Request screen access** is the only control that prompts for permission. You can continue with access off and enable it later from System Settings under Privacy & Security. |
| Connect AI | Configure the Library Assistant in the same settings form as the main app, or skip AI setup. Provider settings and keys use the existing preferences and Keychain. |
| Library location | Keep the folder displayed by default or choose another with the native folder picker. |
| Finish | Open the selected folder or return to the location step. |

The finish and skip actions use the same store check. Scrollable switches to the vault and calls `onComplete` after the check succeeds. If it fails, the finish screen shows the error and offers retry or a folder change. The app owns window presentation and completion state.

## Manual checks

- Step through all six pages. Verify the window stays 820 × 580 points and the progress dots follow the current page.
- Switch between all six tutorial lessons. Press ⇧⌘C on the Shortcut lesson and check for confirmation.
- Enter and leave the screen capture page without clicking Request screen access. Verify that macOS does not prompt. Request access explicitly and check the status when returning from System Settings.
- Open the AI page and verify that its settings match the Library Assistant preferences. Continue with the Assistant disabled.
- Cancel the folder picker and verify the displayed folder stays the same. Choose or create a folder, then open it.
- Try a folder the store cannot open. Verify the error remains visible and use **Change folder** to recover.
- On a fresh setup, use **Skip to library** and verify that it opens the default vault.

## Packaged verification

The generated window initially measured 820 × 612 points because the native titlebar added height. A subsequent build measured 1640 × 1160 pixels on the 2× display. Skip to library then produced a 2560 × 1600-pixel library. The capture tutorial, screen-access status, optional provider pane, skip-without-credentials and local folder confirmation were exercised without requesting new permission. A simulated global capture shortcut produced no visible tutorial acknowledgment in that run. The shortcut check remains open.

## Final-screen offscreen comparison

A 3 December 2026 offscreen `NSHostingView` fixture rendered the production `WelcomeView` directly at its final step, using the normal `LibraryModel`. The fixture did not invoke an action or open a foreground window. The retained reference image is `qa-private/resurf-2.16.0-144/original-step6.png`; the candidate is `qa-private/comparison/onboarding-final-candidate.png`. The reference image is 820 × 580 pixels; the candidate is 1640 × 1160 pixels at 2×, representing the same 820 × 580-point content size. Measurements below use points with the candidate divided by two; they are approximate visual measurements, not accessibility-frame measurements.

| Element | Reference | Scrollable candidate |
| --- | --- | --- |
| Preview / action rail boundary | x ≈ 529 | x = 529 |
| Rail content left edge | x ≈ 558 | x ≈ 557 |
| Main preview card | x ≈ 95, y ≈ 130, width ≈ 340, height ≈ 180 | x ≈ 95, y ≈ 141, width 340, height 176 |
| Rail heading top | y ≈ 115 | y ≈ 111 |
| Lowest primary button | y ≈ 474, height ≈ 38 | y ≈ 514, height 38 |

The final preview now uses a compact local-library card and supporting checklist in the same broad area as the reference's offer card and feature list. It displays the selected vault path. The rail adds a short explanation above the folder and open controls. These are Scrollable-specific content and use system symbols; no reference assets or offer copy were copied.

The reference screen offers a seven-day trial, purchase, license entry and activation, and a continue action. Scrollable offers folder change and open-library actions instead; it does not offer those commercial or licensing behaviors. The reference's primary button sits about 40 points higher because it has legal text below; Scrollable's remains bottom-aligned. The reference has no progress dots on this screen, while Scrollable retains its six setup dots. The candidate has no native titlebar in this fixture, so traffic lights and window-corner behavior are not compared.

The fixture verifies final-step rendering and the 820 × 580-point layout, not the actual button actions, a purchase or activation flow, or the visual result under long localized text and dark appearance. Existing `openLibrary` code checks the selected store before calling completion; its success and failure behavior was not exercised in this render. `startAtFinish` is an internal fixture entry point and defaults to the normal welcome step for the app.
