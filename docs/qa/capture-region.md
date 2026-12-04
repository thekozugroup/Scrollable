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
