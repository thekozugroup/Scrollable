# Preview 17 native receipt and social route

The final build 17 app passed deep, strict signature verification. A disposable copy ran with a separate preferences home and an empty synthetic vault.

Library Command-N → Note → Save opened **Capture Saved**. Typing plain text into **Add a note, #tag, Space, or reminder** and pressing Return enabled **Undo**. Closing the receipt and selecting the capture showed the text under **Capture Note** in the inspector. **Edit Note…** opened the dedicated editor with that text prefilled. Saving a replacement updated the inspector. The packaged helper read back `user_note: "QA17 edited receipt annotation"` and the original `body: "Synthetic body remains unchanged."`. This matches the build 144 observation that plain receipt text occupies a separate field from the original note body. [Reference receipt](reference-receipt.md)

The synthetic `scrollable://social` URL opened a **Save X Post** sheet for `@qa`, `https://x.com/qa/status/144`, and one photo. The sheet offered **Cancel**, **Save Link**, and **Save Photos**. Clicking **Cancel** returned to Library with one capture. Neither save action was invoked. Source inspection places the download behind the save action. This was a route and review check without a network trace.
