# Screen-region capture

Both checks used a synthetic 820 × 560 pt window with four colored quadrants labeled REGION QA. The reference Library began with 0 active items and 14 synthetic items in Trash. Scrollable ran from a signed Preview 11 copy with its own vault and preferences.

| Check | Resurf 2.16.0 build 144 | Scrollable Preview 11 |
| --- | --- | --- |
| Entry | Session Command-Shift-2 surfaced the capture panel. Choosing Screenshot showed “Screenshots need screen recording,” with Check again and Open Settings. | Session Command-Shift-2 started the macOS selector. |
| Escape | The permission notice was closed. The selector was not reached. | Escape removed the selector. The vault held 0 captures. |
| Select, review, save | Blocked at the permission notice. | Two session mouse drags fully inside the fixture ended the selector. The Library remained visible with 0 captures and no review or error in accessibility. |
| Saved pixels | Unverified. | Unverified. No capture row was created. |

No permission settings were changed. The Scrollable selector test used screen points (550, 240)–(1150, 620) and (580, 260)–(1120, 590), within fixture bounds (454, 146)–(1274, 706). The result establishes selector entry and Escape behavior. The cause of the absent review after selection remains unverified.

## Signed Preview 12 without screen recording access

After onboarding, session Command-Shift-2 opened a **Screenshot** dialog with **Screenshots need screen recording**, **Cancel**, **Check Again**, and **Open Settings**. **Check Again** left the dialog open while access remained off. **Cancel** returned to the empty Library. The selector, review, save, and pixel readback were unavailable in this permission state. No permission was requested or changed.

## Live paired save with screen access available

After the user granted Resurf access, the mounted build 144 was reopened. Screenshot from Quick Capture started the selector and Escape dismissed it without creating an item. Session Command-Shift-2 then opened the selector again. The session mouse drag from (565, 548) to (1165, 648) stayed within the synthetic window (454, 146)–(1274, 706). The **Media** dialog showed **1 file selected**. Clicking **Capture** produced a receipt, and Library and Inbox each showed one new capture. **Share → Save a copy…** exported its 1202 × 202 px PNG. The decoded image showed the red and green fields and both synthetic labels. SHA-256 was `ecdcd7035c63fa22d99f14d199e57c7511edaef51b44b03b2e2064dd94c75d83`.

The signed Preview 12 copy also opened the selector from session Command-Shift-2 in this run. The same bounded drag opened **Capture Media** with one file. Clicking **Save** temporarily disabled the review controls. The review then closed and Library showed one capture. The disposable vault contained one image row and its managed PNG was 1202 × 202 px. The decoded image showed the same synthetic red and green fields and labels. Its PNG SHA-256 was `39f40be19aa611919c8d9a5ec4d5113be6c3520e4fcda11eb373212b5b0408fe`.

No permission settings were changed during either run. Only the reference screenshot was moved to recoverable Trash, returning Library to zero. Scrollable used a disposable vault and preferences.
