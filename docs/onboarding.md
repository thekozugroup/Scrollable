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

Present `WelcomeView(model:onComplete:)` in its own window. The view uses the observed split geometry, a native SF Symbol, and original masonry artwork. Get started opens the local library setup screen. The path defaults to `model.vault`. Choose folder opens a native directory picker with folder creation enabled. Open library checks the selected directory with the existing store, switches the model to it, and calls `onComplete` after success. The parent owns window presentation and completion state.

## Manual checks

- Get started opens setup and shows the model’s vault path.
- Canceling the picker preserves the displayed path. Choosing or creating a folder updates it.
- Opening a writable folder initializes or opens its database, switches `model.vault`, and transitions to the library.
- A directory the store cannot open leaves setup visible with an error. Choosing a working folder allows retry.
