# Set up Scrollable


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

Launch at login reads the main app's macOS login-item status. Enabling it requests registration only when the user changes the switch; disabling it unregisters the item. If macOS requires approval, the control offers Login Items settings and refreshes when the app becomes active. Errors remain visible with Retry. Apple documents the [service status](https://developer.apple.com/documentation/servicemanagement/smappservice/status-swift.enum) and [main-app registration](https://developer.apple.com/documentation/servicemanagement/smappservice/register()).
