# Resurf build 144 grouped X capture

Installed Resurf 2.16.0 (144) began with 0 active captures, no Spaces, 31 synthetic Trash entries, and Sync set to This Mac and off. Library **Create capture → Link** took one public [NASA Hubble post](https://x.com/NASAHubble/status/2125612514285146264). Submitting offered **Capture media or link?**, with **Capture link** (Command-L), **Capture media** (Command-Return), and **Remember my choice** unchecked. Selecting **Capture media** showed a receipt for **3 saved to Inbox**. The remembered choice was left unchecked.

Library displayed one stack titled **@NASAHubble** containing three images. The reader exposed the following order. Each image’s source was the same canonical X permalink above.

| Position | Managed filename suffix | Dimensions | Inspector size | Anonymous CDN URL corresponding to the post's photo position |
| --- | --- | --- | --- | --- |
| 1 | `_1.jpg` | 4646 × 3401 | 3.5 MB | [Photo 1](https://pbs.twimg.com/media/HX-xRqfW4AIqOnw?format=jpg&name=large) |
| 2 | `_2.jpg` | 4779 × 3429 | 3.1 MB | [Photo 2](https://pbs.twimg.com/media/HX-xSw-WoAA6ueL?format=jpg&name=large) |
| 3 | `_3.jpg` | 4863 × 3391 | 3.3 MB | [Photo 3](https://pbs.twimg.com/media/HX-xT37WwAEjoqa?format=jpg&name=large) |

The filenames were `file_x_2125612514285146264_N.jpg`. The CDN URLs were identified from the public post's same-status photo links and returned anonymous HTTP 200 to HEAD. They specify the large rendition. The reference app's locally managed image bytes were not compared with those CDN renditions.

Only the three task-created captures were moved to recoverable Trash through Inbox. Final Library had 0 active items, no Spaces, and Trash had 34. The test app quit. No settings, login, default handlers or repository media were changed.

## Scrollable Preview 19

The verified downloaded app opened a synthetic deep link containing the same post URL and ordered CDN links. **Save Photos** reported three photos. Library showed one **@NASAHubble** stack. The bundled helper returned **Photo 1**, **Photo 2**, and **Photo 3** in order, all with the exact post URL. This passes the grouped capture result. Browser discovery and the direct single-Link detection flow are separate checks.

A follow-up exercised the production Swift downloader and packaged Rust helper with the same URLs and verified a second save reused the same three IDs. The large rendition was about 2048 pixels wide. Changing only the public CDN size parameter to `name=orig` returned 4646 × 3401, 4779 × 3429, and 4863 × 3391, in the same order as build 144. The Chromium source now requests that rendition after URL validation. The original app's file bytes, native filename conventions, and photo downloads from other platforms remain separate comparisons.

The temporary apps and vaults were removed. The project retains dimensions, ordered URLs, and test results.

## Scrollable Preview 20 native Link flow

In a fresh disposable vault, Library **Create capture → Link** took the public NASA Hubble permalink directly. **Save** found **@NASAHubble · 3 photos** and offered **Save Photos**, **Save Link**, and **Cancel**. Cancel preserved the URL, tag, and body in the draft and left the library empty.

Resubmitting and choosing **Save Photos** created one **@NASAHubble** Stack with three distinct images in the same order and at the same pixel dimensions as build 144. All three records kept the canonical X URL and test tag. The first record also retained the synthetic draft body. General settings displayed **Ask each time**, **Save photos**, and **Save link**. No setting was changed.

The test covered the direct native entry point and grouped result. Live browser-tab capture, exact managed bytes and filenames, other social sites, and video remain open. The test process and its disposable vault were removed.

### Media-choice screen comparison

In a paired cancellation run, build 144 presented a standalone Link panel measuring approximately 380 × 172 points. Back and Close were in the header. The footer placed **Capture link** (Command–L) to the left of **Capture media** (Command–Return). **Remember my choice** was unchecked. Close returned directly to Library.

Preview 20 presented a macOS alert with the handle and photo count. Its accessibility order was **Save Photos**, **Save Link**, and **Cancel**, plus an unchecked **Remember my choice**. A pixel capture of this alert returned blank, so its size and spacing were unverified. Cancel returned to the preserved Link draft. Canceling that draft returned to Library.

Both vaults remained empty of active captures. The reference retained 34 synthetic entries in Trash. Both task-launched apps and disposable files were cleaned up.

### Standalone Scrollable media choice

The next Scrollable build used a native utility window. A screen capture showed a 420-point-wide panel with a system title bar, a Back button, the unchecked **Remember my choice** control, and **Save Link** before **Save Photos**. Build 144's observed window was about 380 points wide and placed Back in the header.

With the same public X post, Command–Left Bracket returned to the draft and preserved its URL and synthetic tag. The system Close button discarded the draft and returned to an empty Library. Command–Return saved three tagged images into the `@NASAHubble` stack. A subsequent Command–L saved one separate link to the same post. Vault readback confirmed three images and one link, all with the same source. The fixture also covered a vault change, close without writing, and saving with the remembered photo choice. The live check left Remember my choice off. The candidate receipt described the first saved capture. Build 144 showed an aggregate count.

### Build 144 grouped receipt

Starting with 0 active captures and 34 synthetic Trash entries, a second build 144 run saved all three photos from the same X post. The receipt read **3 saved to Inbox** and offered **Show 3 in Inbox**, Dismiss, **Space, note or tag**, Pin and Remind. The receipt tag `qa-group-receipt` appeared on all three captures. **Show 3 in Inbox** selected all three and previewed the third. The three test captures were moved to recoverable Trash, leaving 0 active and 37 in Trash. Sync was off and preferences stayed unchanged. Batch pinning and reminders were outside this reference check.

### Preview 24 grouped receipt

The signed Preview 24 app showed **3 saved to Inbox** and **Show 3 in Inbox** after saving the same post. A Library run selected all three Inbox rows and displayed the image preview after opening the receipt. A separate standalone run accepted the same receipt tag, and vault readback confirmed it on all three images. Opening from the onboarding tutorial returned to the tutorial. Skipping onboarding then showed Library without the batch selected.

The native fixture verifies tagging and undo for two new photos when a third result is already stored. The Rust regression forces the second patch to fail its revision check and confirms rollback of the first patch. The candidate applies other receipt actions to the same newly saved IDs. Those actions still need a paired batch comparison.

### Group pin and onboarding follow-up

Build 144 changed the grouped receipt from **Pin** to **Unpin**. All three Inbox rows displayed pin icons and Starred showed 3. Command–Z in Inbox left all three pinned. The reminder menu opened and was canceled without scheduling. The three synthetic test items were moved to recoverable Trash. Library returned to 0 and Trash reached 40.

The Scrollable onboarding fixture exercised the same vault-opening route as **Open library** and **Skip to library**. Opening the current vault preserved the grouped selection for Library. Opening another vault cleared it. Rejecting a regular file as a vault kept the current selection and left onboarding open.

A Preview 25 build with a test bundle identifier opened the onboarding tutorial from a fresh preferences domain. It saved the same three photos through **Try it**, pinned them from the receipt, and opened **Show 3 in Inbox**. **Skip to library** entered Inbox with all three rows selected and Starred at 3. Readback confirmed all three photos were pinned. macOS relaunched the test app without the intended vault override, so this run created a new default vault. It contained exactly the three public test photos and was moved into tracked scratch after the app quit. The unique test preference domain was removed.
