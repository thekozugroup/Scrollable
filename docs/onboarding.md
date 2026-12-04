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

An independent offscreen render of the production final step matched the build 144 reference at 820 × 580. Both place the primary action in the right rail, with its label centered at approximately x = 675 points. The Scrollable label sits 40 points lower. Scrollable retains setup progress dots and shows the selected library folder. Build 144 shows trial, pricing and license controls.

The comparison is complete. Visual and behavioral equivalence remain unmet. Both screens offer a way to finish onboarding, but Scrollable opens a local library and offers a folder change. The reference offers purchase and license activation. The render verified visible controls and layout. Button activation and live window appearance were outside the fixture. No Swift change was indicated. Screenshots and fixture evidence are private.
