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

Visual parity covers the noncommercial setup screens. Trial, signup, billing, subscription, license activation and paid-account screens are outside scope. Scrollable keeps its own local-library completion and folder validation.

## Scrollable setup

The app presents `WelcomeView(model:onComplete:)` in an 820 × 580 point window. The preview uses 529 points. The 291-point action panel has 28-point horizontal insets and bottom-aligned 38-point buttons. The Capture tutorial uses page dots for its lessons.

| Step | What you can do |
| --- | --- |
| Welcome | The window shows Scrollable's app icon over a moving masonry preview. **Get started** opens guided setup. The illustration respects Reduce Motion. |
| Capture tutorial | Browse the lessons for the global shortcut and capture menu. **Skip** opens the default vault. **Launch at login** is optional and can also be changed in Settings → General. |
| Screen capture | Check the macOS authorization state. **Request screen access** is the only control that prompts for permission. You can continue with access off and enable it later from System Settings under Privacy & Security. |
| Connect AI | Choose one of five providers or continue without AI. Connect and verify tests the selected model with a short prompt and saves a hosted provider's key in macOS Keychain after verification. Ollama uses a local model. |
| Community | Open Scrollable’s public issue tracker or release notes. The primary community action also advances to Library location. Skip and Return advance directly. |
| Library location | Keep the folder displayed by default or choose another with the native folder picker. |
| Finish | Open the selected folder or use Change folder to pick another directly. |

The finish and skip actions use the same store check. Scrollable switches to the vault and calls `onComplete` after the check succeeds. If it fails, the finish screen shows the error and offers retry or a folder change. The app owns window presentation and completion state.

**Get started** opens the capture tutorial with a separate Library window behind it. The tutorial keeps focus. The backdrop does not process pending captures, share drafts, or reader links. Completing or skipping setup removes the backdrop and opens the interactive Library after the vault check.

Launch at login reads the main app's macOS login-item status. Enabling it requests registration only when the user changes the switch; disabling it unregisters the item. If macOS requires approval, the control offers Login Items settings and refreshes when the app becomes active. Errors remain visible with Retry. The synthetic fixture exercises these transitions without registering a real login item; actual system approval remains a manual check. Apple documents the [service status](https://developer.apple.com/documentation/servicemanagement/smappservice/status-swift.enum) and [main-app registration](https://developer.apple.com/documentation/servicemanagement/smappservice/register()).

## Manual checks

- Step through all seven Scrollable pages. Verify the window stays 820 × 580 points and the progress dots follow the current page.
- Switch between all seven Scrollable tutorial lessons. Press ⇧⌘C on the Shortcut lesson and check for confirmation.
- Enter and leave the screen capture page without clicking Request screen access. Verify that macOS does not prompt. Request access explicitly and check the status when returning from System Settings.
- Open the AI page and check the five providers and the model field. Choose **Continue without AI** to reach the community page without changing Assistant preferences.
- On the community page, verify the project links and use **Skip** or Return to continue without opening a browser.
- Cancel the folder picker and verify the displayed folder stays the same. Choose or create a folder, then open it.
- Try a folder the store cannot open. Verify the error remains visible and use **Change folder** to recover.
- On a fresh setup, choose **Get started**, then **Skip**. Verify that it opens the default vault.

## Packaged verification

The generated window initially measured 820 × 612 points because the native titlebar added height. A subsequent build measured 1640 × 1160 pixels on the 2× display. Skip to library then produced a 2560 × 1600-pixel library. The capture tutorial, screen-access status, optional provider pane, skip-without-credentials and local folder confirmation were exercised without requesting new permission. A simulated global capture shortcut produced no visible tutorial acknowledgment in that run. The shortcut check remains open.

## Final-screen offscreen comparison

The production finish view rendered at 820 × 580 points, with a 529-point preview, a 291-point action rail, and 28-point horizontal rail insets. A nonactivating panel rendered the candidate at 2×. Vision recognized labels in both images and normalized their coordinates to points from the upper-left corner.

| Label center | Scrollable | Build 144 |
| --- | --- | --- |
| Rail heading | x=634.7, y=125.0 | x=674.0, y=124.0 |
| Secondary action | Change folder x=674.6, y=447.8 | Activate license x=676.0, y=445.0 |
| Finish action | Open library x=675.2, y=493.7 | Start using Resurf x=675.0, y=494.6 |

The finish screen replaces its previous checkmark and readiness wording with a folder mark and an explicit local vault path. Change folder opens the existing native picker directly. Open library uses the same checked vault-open route as Skip to library. The fixture invoked that production route and verified that a regular file fails without completing onboarding, while a valid synthetic directory opens and invokes completion. The picker and button clicks remain foreground checks.

The reference includes trial, purchase, license, and legal controls. Scrollable has no corresponding license routes, and its preview and rail describe the local library instead. The screenshots establish action geometry and visible controls, not an exact visual match.

- Reference PNG, 820 × 580 pixels: `6118de58500bafe666e88a6680234bdd75983d29c584080814397540b9e1c28b`.
- Candidate PNG, 1640 × 1160 pixels: `2f9ebae087b674eb81a02ac0ac7bdbde4b5716e7a2390c58616111f140c01525`. The hash records this run and can change with the fixture path or display scale.

The production source is `mac/WelcomeView.swift`. The [fixture](../tests/onboarding_final_fixture.swift) runs after display-sort checks in `scripts/test-preview-mac.sh /absolute/path/to/scrollable`. It verifies the candidate's finish and folder-action positions, visible vault path, and successful and unsuccessful opens. Set `SCROLLABLE_REFERENCE_ONBOARDING_PNG` to a private 820 × 580-point reference PNG to additionally compare finish-action centers. The public runner requires no reference image.

### Signed Preview 12 session shortcut

From a clean preferences home, **Get started** opened **Capture from anywhere**. A session-level Command-Shift-C opened the standalone **Quick Capture** panel. Escape dismissed it, and the lesson showed **Shortcut received**. **Next** advanced to **Set up screen capture**, which reported access off. Continuing without access, skipping AI setup, and confirming the disposable vault opened an empty Library.

### Build 144 tutorial evidence limit

The preserved **Capture from anywhere** screenshot shows the Shift–Command–C lesson, **Try it**, and **Next**. It does not show a shortcut invocation, dismissal, or acknowledgment. The following screen was also preserved, but the evidence does not establish that it was reached after invoking the shortcut. The mounted app has already completed onboarding, and no supported disposable onboarding profile was verified. The paired shortcut check remains open. The signed Preview 12 result above covers invocation, dismissal, acknowledgment, and progression in Scrollable.

A follow-up inspected the installed build's Help, application and workspace menus and its General, Capture and Shortcuts settings. None exposed a tutorial replay. The publisher documents first launch and resuming unfinished setup. The test left preferences, permissions, license and captures unchanged. [Resurf first-run guide](https://resurf.so/guides/start-guide)

Preview 35 restores visible **Shortcut received** feedback. An offscreen fixture rendered the native lesson before and after the same notification posted by the registered capture shortcut. The acknowledgment appeared only after the event. The Build 144 tutorial interaction remains open.

### First-run isolation preflight

The unmodified Build 144 bundle declares App Sandbox, an application group and iCloud entitlements. A new local macOS user with no Apple Account would give the app separate preferences, containers and a GUI session. The guest account is disabled on the QA Mac. This audit created no profile and did not verify a launch. The reference shortcut remains unverified.

The later disposable macOS VM download was canceled at the user's request. No VM booted or mounted the host's Resurf library. Native reference testing continues on the existing Mac.

### Screen access recovery

If the onboarding request leaves access off, **Open System Settings** opens the macOS screen-recording pane used by the screenshot flow. Returning to Scrollable checks the authorization state again. **Continue without access** still advances to AI setup. The screenshot permission fixture exercises cancellation and readiness with simulated authorization.

### Preview 65 offscreen check

The finish action was 0.1 points right and 0.9 points above the action in the preserved Build 144 image. The production open route rejected a regular file, completed for a valid vault, retained the pending receipt when opening the same vault, and cleared it after changing vaults. The fixture used isolated preferences and invisible windows. The reference's first-run interaction and the differing finish actions remain open.

### Preview 137 library selection during validation

The finish action remained 0.1 points right and 0.9 points above the preserved reference action. The native fixture switched the active library while an older open request was validating its folder. The active and saved library path kept the newer selection, and the older request left setup open. A request already stale at entry skipped validation. Regular-file rejection, valid-folder completion, and the pending receipt checks also passed.

### Preview 174 Welcome and Capture tutorial

Compared the production light appearance renders at 820 × 580 points with the preserved Build 144 Welcome and first Capture tutorial. The primary pills began at y = 514 points in both apps. Thresholded bounds differed by at most two points in size. The Welcome preview uses a moving grayscale wall with the Scrollable mark. The tutorial centers the shortcut card, reveals the neighboring lesson, and uses a native login-item switch.

The native fixture rendered both pages, acknowledged a simulated shortcut, verified one Library backdrop, and advanced through simulated screen permission changes into AI setup. The reference shows six lesson dots. Scrollable exposes seven lesson pages. The unsigned fixture reports its unavailable login-item status. Live reference onboarding and dark appearance remain open.

### Preview 175 Screen Capture and AI setup

The Screen Capture page shows the observed 380 × 240-point permission illustration with the Scrollable mark, current authorization and an independent Continue action. The on-state render placed its primary action at y = 514 points, matching the retained light reference within two points of width. The permission fixture simulated grant and revocation and observed a single accessibility announcement per change.

Connect AI presents the five reference providers in full-width rows. Choose a hosted provider to enter its key and model ID. Choose Ollama to enter an installed local model ID. The onboarding and Settings connection routes use the same verification-before-save path. **Continue without AI** leaves the provider configuration unchanged. The fixture rendered all five provider rows and passed the provider request, response and save-order checks. Live credentials and paired dark appearance remain open.
