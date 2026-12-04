# Similar captures inspector

## Resurf 2.16.0 Build 144

Selecting one saved note in Library exposed **Info** and **Similar**. Shift–Command–Backslash opened Similar, then closed the inspector on repetition. Command–Backslash closed and reopened the inspector on its current tab. Turning off **Show beside Info** in Settings → Experiments hid the tab and disabled its shortcut. Regular Info remained visible. Turning the setting on restored the tab.

With the model absent, Similar offered **Turn on** and displayed the download size. The test cancelled one download and returned to the setup state. On the second run, the app downloaded its Text + images model and read three synthetic notes. The two notes about a woodland hiker were related. The unrelated observatory note showed the empty state. Clicking the related row opened the other hiker note in the main reader. **Show all in library** displayed one result with a removable **Like this** filter and **Best match** sorting. **Select** was visible. The resulting selection from that action was outside the reference check.

The four synthetic test notes went to recoverable Trash. Library returned to zero active captures, and Trash increased from 83 to 87. The reference model was removed and **Use in library search** returned to Off. **Show beside Info** returned to On.

## Scrollable implementation

The native inspector exposes Info and Similar for one selected capture. Settings controls visibility. The comparison uses Apple Vision for still images and Apple text embeddings for the saved text of other captures. **Turn on** enables on-demand local comparison. Results can open in the reader or populate a temporary, removable **Like this** filter. The Library can select the displayed matches for its existing batch actions. The Rust store intersects the ranked IDs with Library filters, rechecks that captures are active, and keeps the order across pages.

Reference and candidate models, ranking for broader media and larger libraries, link cover comparison, result score calibration, persistent smart views from **Like this**, and native screen measurements remain open. [Resurf release notes](https://resurf.so/changelogs)

## Packaged Preview 71 results

Scrollable returned only the other hiker note in the text fixture. The related row opened its saved text in the reader. **Show all in library** displayed one capture, with **Best Match** and a removable **Like this** filter. Clearing it restored six captures. In the three-image fixture, the identical image ranked first and the differently colored image ranked second. The source image stayed out of the results. **Select** selected both image matches in Library and exposed the existing **Send to Agent** action. Turning the setting off kept Info visible and disabled the Similar shortcut. Turning it back on restored Similar.

The Rust fixture verifies that the related-ID filter preserves rank and pagination, skips trashed results, and rejects an invalid ID list. The Swift fixture checks source exclusion and reruns both meaning-search corpora. The paired text check compares one related result. Image comparison was exercised in Scrollable only.

## Image ranks and saved Like This filters

The shared fixture used three synthetic 240 × 170 PNG images. Two showed the same shapes with a three-pixel shift. The third used a blue checkerboard. After indexing the three images, Build 144 excluded the anchor, ranked the shifted image first, and included the checkerboard second. Both rows were labeled **Saved the same day**. This fixture verifies ordering and inclusion in this setup. The labels leave open how much the ranking relied on visual similarity versus recency.

Build 144 saved the **Like this** filter under a user-entered Smart Space name. The reopened view showed two captures in the same order and retained the anchor label. After moving the anchor to Trash, the view persisted with zero matches and a generic anchor label. The anchor and both comparison images went to recoverable Trash. Library returned to zero and Trash increased from 87 to 90. The model was removed and meaning search returned to Off. The empty test Smart Space `QA Like This 1204` remains in the reference sidebar.

Scrollable persists the anchor capture ID in the existing local Smart Space filter, and ranks active captures on open and during Library refresh. The saved filter survives a local backup and restore. An absent or trashed anchor produces an empty result set. The user can remove the filter through the chip or Smart Space editor.

Preview 72 showed the same two image results in order, both in Similar and after reopening the saved Smart Space. After moving the anchor to Trash, the Smart Space stayed in the sidebar and displayed zero captures. Reading the saved view through the packaged Rust helper showed only the anchor ID in its filters, with no serialized list of matches. The backup fixture restored the anchor filter. Local replicas still keep Smart Space definitions on the originating Mac. [Warm reopen observation](performance.md#warm-reopen-of-a-saved-image-smart-space)
