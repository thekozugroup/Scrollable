# Similar captures inspector

## Resurf 2.16.0 Build 144

Selecting one saved note in Library exposed **Info** and **Similar**. Shift–Command–Backslash opened Similar, then closed the inspector on repetition. Command–Backslash closed and reopened the inspector on its current tab. Turning off **Show beside Info** in Settings → Experiments hid the tab and disabled its shortcut. Regular Info remained visible. Turning the setting on restored the tab.

With the model absent, Similar offered **Turn on** and displayed the download size. The test cancelled one download and returned to the setup state. On the second run, the app downloaded its Text + images model and read three synthetic notes. The two notes about a woodland hiker were related. The unrelated observatory note showed the empty state. Clicking the related row opened the other hiker note in the main reader. **Show all in library** displayed one result with a removable **Like this** filter and **Best match** sorting. **Select** was visible. The resulting selection from that action was outside the reference check.

The four synthetic test notes went to recoverable Trash. Library returned to zero active captures, and Trash increased from 83 to 87. The reference model was removed and **Use in library search** returned to Off. **Show beside Info** returned to On.

## Scrollable implementation

The native inspector exposes Info and Similar for one selected capture. Settings controls visibility. The comparison uses Apple Vision for still images and Apple text embeddings for the saved text of other captures. **Turn on** enables on-demand local comparison. Results can open in the reader or populate a temporary, removable **Like this** filter. The Library can select the displayed matches for its existing batch actions. The Rust store intersects the ranked IDs with Library filters, rechecks that captures are active, and keeps the order across pages.

Reference and candidate models, ranking for broader media and larger libraries, link cover comparison, result score calibration, persistent smart views from **Like this**, and native screen measurements remain open. [Resurf release notes](https://resurf.so/changelogs)

### Library history in Preview 315

In a disposable vault, the foreground replay entered a Space, returned to Library, selected an image, and opened its Similar results in Library. Preview 314's Back jumped to the earlier Space. Preview 315's Back restored the unfiltered Library and its three captures, including the anchor. Forward reopened the two ranked results with the original mode and **Best Match**. Clearing the filter restored the three captures. The universal candidate passed for Visual and Composition. One Composition attempt stayed in Visual after the scripted control press. A fresh run verified the Composition filter label and Forward behavior.

The retained Build 144 evidence above verifies **Show all in library**, **Like this**, and **Best match**. It does not record the Back/Forward sequence. The installed reference offers no isolated native vault selector and the populated reference Library has previously exited with a duplicate capture ID. This check establishes the Scrollable regression fix. [Reference Library evidence](library-organization.md)

## Packaged Preview 71 results

Scrollable returned only the other hiker note in the text fixture. The related row opened its saved text in the reader. **Show all in library** displayed one capture, with **Best Match** and a removable **Like this** filter. Clearing it restored six captures. In the three-image fixture, the identical image ranked first and the differently colored image ranked second. The source image stayed out of the results. **Select** selected both image matches in Library and exposed the existing **Send to Agent** action. Turning the setting off kept Info visible and disabled the Similar shortcut. Turning it back on restored Similar.

The Rust fixture verifies that the related-ID filter preserves rank and pagination, skips trashed results, and rejects an invalid ID list. The Swift fixture checks source exclusion and reruns both meaning-search corpora. The paired text check compares one related result. Image comparison was exercised in Scrollable only.

## First-use cancellation in Preview 273

Build 144 returned to **Turn on** when the initial model download was canceled. The foreground replay used a disposable one-image library and a copy of each Scrollable bundle with a test-only delay before candidate lookup. Preview 272 showed **Compare captures** after canceling. Preview 273 returned to **Turn on**. Completing a comparison with zero candidates showed **No similar captures found.** The inspector reopened in the enabled state. The GitHub-downloaded application executable repeated this flow in a fresh fixture bundle. An existing opt-in still uses **Compare captures** when a later comparison is canceled. The test exercises Scrollable's on-demand setup state using the retained live Build 144 download observation. [Reference setup](#resurf-2160-build-144)

## Image ranks and saved Like This filters

The shared fixture used three synthetic 240 × 170 PNG images. Two showed the same shapes with a three-pixel shift. The third used a blue checkerboard. After indexing the three images, Build 144 excluded the anchor, ranked the shifted image first, and included the checkerboard second. Both rows were labeled **Saved the same day**. This fixture verifies ordering and inclusion in this setup. The labels leave open how much the ranking relied on visual similarity versus recency.

Build 144 saved the **Like this** filter under a user-entered Smart Space name. The reopened view showed two captures in the same order and retained the anchor label. After moving the anchor to Trash, the view persisted with zero matches and a generic anchor label. The anchor and both comparison images went to recoverable Trash. Library returned to zero and Trash increased from 87 to 90. The model was removed and meaning search returned to Off. The empty test Smart Space `QA Like This 1204` remains in the reference sidebar.

Scrollable persists the anchor capture ID in the existing local Smart Space filter, and ranks active captures on open and during Library refresh. The saved filter survives a local backup and restore. An absent or trashed anchor produces an empty result set. The user can remove the filter through the chip or Smart Space editor.

Preview 72 showed the same two image results in order, both in Similar and after reopening the saved Smart Space. After moving the anchor to Trash, the Smart Space stayed in the sidebar and displayed zero captures. Reading the saved view through the packaged Rust helper showed only the anchor ID in its filters, with no serialized list of matches. The backup fixture restored the anchor filter. Local replicas still keep Smart Space definitions on the originating Mac. [Warm reopen observation](performance.md#warm-reopen-of-a-saved-image-smart-space)

## Visual style baseline

The native fixture renders three subjects (house, sailboat, tree) in three styles (grayscale outline, bright poster, sepia print). It runs the production Apple Vision Revision 2 search against nine images saved through the Preview 83 Rust helper. Each anchor has two same-style targets with different subjects and two same-subject targets with different styles. The search excludes the anchor and returns up to three matches.

| Match category | Ranked first | Retrieved in top three |
| --- | ---: | ---: |
| Same style, different subject | 5/9 | 14/18 |
| Same subject, different style | 4/9 | 13/18 |

All three outline anchors ranked their own subject in a different style first. All three print anchors ranked a different subject in the print style first. An identical copy ranked first for the outline house and disappeared after Trash. The fixture reports relevance counts and asserts source exclusion, uniqueness, exact-copy ordering and Trash filtering. Style counts stay observational until a held-out design corpus is available. This is a Scrollable baseline on macOS 27.2, with no reference score or latency measurement. [Native fixture](../../tests/image_similarity_style_fixture.swift)

The next relevance check needs design references with shared palette, type, texture or composition across subjects, including examples where color alone gives the wrong match. Compare ranking on held-out groups before changing the default.

## CLI and MCP image similarity in Preview 84

`scrollable capture similar ID --vault PATH` and `scrollable_find_similar_images` both rank active image captures using Apple Vision Revision 2. An optional `preference` filter selects explicit `like`, `dislike`, or `neutral` candidates before ranking. The default limit is three, with up to 20 requested. A result supplies the capture ID, title, preference, capture URI, and ascending distance. The distance is the model's visual distance. Use the capture URI and Get to inspect actual examples and notes. Querying never accesses arbitrary paths supplied by the client.

The native style fixture uses the app's in-process ranker and the separate bundled Swift ranker over the same Rust-managed image bytes. It compares the ordered result IDs after moving an exact copy to Trash, then compares the complete CLI and MCP data for liked and disliked candidates. The Rust test also checks tool discovery, invalid limits and arguments, a trashed or absent anchor, non-image input, and a bundle missing its ranker. The held-out design corpus and ranking changes remain open.

Build 144's native Similar inspector remains the reference for the app workflow. The public Build 144 helper rejected `capture similar` and its isolated read-only MCP listing advertised Find, Get and Read. The Scrollable CLI and MCP image query is an extension for agent access. [Native style fixture](../../tests/image_similarity_style_fixture.swift) · [Transport fixture](../../tests/image_similarity_agents.rs)

## Composition relevance in Preview 88

The original design-card fixture crosses three layouts with four subjects. It uses an editorial serif layout, a bold block poster, and a technical grid. Held-out query subjects are citrus and field notes. Each query compares with the other 11 cards, including three compatible layouts and two same-subject images in other layouts. Alternating light and dark palettes provide same-color examples from different layouts and inverted-palette examples from the same layout. The stress variant gives every card the same color pair, then shifts and scales the held-out layouts.

| Fixture and method | Same layout first | Same layout across top three | nDCG@3 |
| --- | ---: | ---: | ---: |
| Alternating palettes, Apple Vision | 2/6 | 8/18 | 0.412 |
| Alternating palettes, color histogram | 6/6 | 6/18 | 0.469 |
| Alternating palettes, Composition | 6/6 | 18/18 | 1.000 |
| Shared palette, shifted layouts, Apple Vision | 1/6 | 7/18 | 0.323 |
| Shared palette, shifted layouts, color histogram | 6/6 | 18/18 | 1.000 |
| Shared palette, shifted layouts, Composition | 6/6 | 18/18 | 1.000 |

Composition ranked an inverted-palette same-layout card first on all six alternating-palette queries. The histogram ranked none of those first. The tests use programmatically drawn cards with a shared layout family per class. The stress fixture also shows that palette proportions can identify these particular layout families. Natural references and differences within each layout family need further evaluation. No claim about matching aesthetics, photography or arbitrary design styles follows from these fixtures. [Scoring fixture](../../tests/image_style_relevance.swift)

Composition uses an 8 × 8 spatial description of normalized luminance contrast and horizontal and vertical edges. Native and agent searches keep separate composition cache namespaces. The default Vision score and its public model identifier remain available. The extra Composition option appears in the image reader menu. MCP accepts `mode: "composition"`. The CLI accepts `--mode composition`. Both report `scrollable-composition-v1`. Compare distances only within a model. [Agent fixture](../../tests/image_similarity_style_fixture.swift)

## Paintings with crossed artist and subject labels

Nine public-domain Metropolitan Museum of Art reproductions cross three artists with landscapes, portraits, and still lifes. The object set was fixed before scoring. Each original photograph is rated against the other eight using Scrollable's production thumbnailing and distance functions. For each query, two images share the artist across different subjects and two share the subject across different artists.

| Mode | Same artist first | Same subject first | Nearest same artist outranks nearest same subject | Crossed pairwise wins for same artist | Artist nDCG@3 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Vision | 0/9 | 9/9 | 0/9 | 4/36 | 0.256 |
| Composition | 0/9 | 6/9 | 1/9 | 10/36 | 0.120 |

Artist identity is a proxy for some traits of style. No preference labels or human similarity judgments were collected. Composition reduced first-place subject matches without improving same-artist top-three retrieval. This sample supports keeping Composition as a layout option and checking style with a larger corpus of graphic designs labeled across both style and subject before changing the default or testing preference prototypes.

The source images are the Met API's `primaryImageSmall` representations. The API marked all nine as public domain. The groupings below allow a repeat run without storing the image files in this repository. [The Met Open Access policy](https://www.metmuseum.org/policies/terms-and-conditions)

| Artist | Subject | Met object | Image SHA-256 |
| --- | --- | --- | --- |
| Cézanne | landscape | [435877](https://www.metmuseum.org/art/collection/search/435877) | `e0bbcef82fa9c86a08ebb3e76a9ad4ef5c5562c67913ea23cf935245bab98a44` |
| Cézanne | portrait | [435876](https://www.metmuseum.org/art/collection/search/435876) | `6f4871b72ed7b7b68994eae47f57cea065d3e7750a9d3b8db99a3f5d254e9423` |
| Cézanne | still-life | [435882](https://www.metmuseum.org/art/collection/search/435882) | `0b9fba184d463349df09b8c6e7ecfcff89bc1c1db31e526551250fcadf884f0e` |
| Renoir | landscape | [459113](https://www.metmuseum.org/art/collection/search/459113) | `2248b3bb135940592620606573e5a7a2099dc18bbb2feab70442d9fbee6501fc` |
| Renoir | portrait | [459112](https://www.metmuseum.org/art/collection/search/459112) | `3b679aa346908f308394e17982c70c6d393dc2fadbdb07c31dadd5870f90146b` |
| Renoir | still-life | [438012](https://www.metmuseum.org/art/collection/search/438012) | `7da84301a5fb8c3690be157d2ae8ed91b695a6e4711b5e0bfa6f8ecfe08d9d95` |
| Van Gogh | landscape | [436535](https://www.metmuseum.org/art/collection/search/436535) | `af0e3486621c210b54932d055294051b5601aa3362af4b84ab97e2831f8163bc` |
| Van Gogh | portrait | [436532](https://www.metmuseum.org/art/collection/search/436532) | `03e6bb58feb2e091dbd56adb601b3fccba17386402d5676c994b806058a797da` |
| Van Gogh | still-life | [436528](https://www.metmuseum.org/art/collection/search/436528) | `2df23777df020586fddefd46891b24ae5eda2094b6b2e5d03a12c236eed4f248` |


## Library Composition in Preview 90

Select a saved image, open **Similar**, and choose **Composition**. **Show all in library** and **Select** carry the comparison and source capture to the Library. A Smart Space saves those inputs and recomputes the matching images when opened. Smart Spaces saved before this option use Visual. The backup stores the mode with the anchor and both remain local to the vault.

The native fixture reopened the saved Composition filter and verified that Library returned the same ordered IDs as direct Composition. It also decoded an earlier filter and verified the earlier Visual order. The Rust fixture checked validation, vault reopen and backup. This option extends Scrollable's layout search. [Synthetic layout scores](#composition-relevance-in-preview-88) · [Painting comparison](#paintings-with-crossed-artist-and-subject-labels)

## Cross-theme poster relevance in Preview 94

A reviewer visually labeled 12 archival WPA posters before any ranking. Three layout styles cross four poster themes. A single emblem uses one dominant isolated motif. Layered graphics combine overlapping shapes, lettering, or fragments. An illustrated scene depicts a setting with depth cues. Each query has three relevant different-theme peers and two same-theme peers with a different layout. Every image served as a query against the remaining eleven. The candidate used production thumbnailing and distance functions on macOS 27.2. The same-style labels describe the whole poster layout and individual motifs, scan borders, and of-the-period printing can affect the scores.

| Mode | Same style first | Same theme first | Same style in top three | Style nDCG@3 | Same-style peer outranks same-theme peer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Vision | 5/12 | 5/12 | 10/36 | 0.304 | 34/72 |
| Composition | 3/12 | 2/12 | 12/36 | 0.319 | 32/72 |

The downloaded Preview 94 helper returned the direct rank order on all 24 CLI/MCP mode and query combinations. In four additional comparisons, CLI and MCP returned the same one explicitly liked or disliked poster for both modes. Composition retrieved two more same-style matches in the top three. Vision put a same-style match first more often. These results keep Vision as the default and Composition optional. The sample has one annotator and one collection. Evaluate independent judgments and a second design collection before changing the default. Preference clustering remains after the core parity milestone.

Images are credited to the Library of Congress, Prints & Photographs Division, WPA Poster Collection. Item records provide reproduction IDs. JPEG links and hashes identify the exact scored inputs. The repository carries no image copies. [Library of Congress collection and reuse](https://www.loc.gov/free-to-use/wpa-posters/)

| Theme | Style | Catalog item | JPEG | SHA-256 |
| --- | --- | --- | --- | --- |
| Nature | Emblem | [Spare our trees](https://www.loc.gov/item/98517129/) | [3b48810r](https://tile.loc.gov/storage-services/service/pnp/cph/3b40000/3b48000/3b48800/3b48810r.jpg) | `fcca9adbe20c467e076a055fbe0bd4cbd7be924ee4a85f855811034f441e72f8` |
| Nature | Layered | [Fire wrecks a forest](https://www.loc.gov/item/98508191/) | [3b48759r](https://tile.loc.gov/storage-services/service/pnp/cph/3b40000/3b48000/3b48700/3b48759r.jpg) | `b6c1b0573be3e65c8b483547caa9547a0fb2feea4769c1f60a22783f3468a6f8` |
| Nature | Scene | [The national parks preserve wild life](https://www.loc.gov/item/98518597/) | [23061r](https://tile.loc.gov/storage-services/service/pnp/ppmsca/23000/23061r.jpg) | `14211380fcc4d3d2bfd463f0d38de157b066438bc6b0f54d8f234d96d871241b` |
| Reading | Emblem | [Funny side up](https://www.loc.gov/item/98517851/) | [3b48716r](https://tile.loc.gov/storage-services/service/pnp/cph/3b40000/3b48000/3b48700/3b48716r.jpg) | `0713b9338fd3d0e865ff46e139330f9428ce39f16cf548e455244dd081d60244` |
| Reading | Layered | [In March read the books you've always meant to read](https://www.loc.gov/item/98507722/) | [3f05175r](https://tile.loc.gov/storage-services/service/pnp/cph/3f00000/3f05000/3f05100/3f05175r.jpg) | `6ff8228a1216f275716b39a2fba2ff8edad0e88f4f1ea67ecc35a4301512c0d3` |
| Reading | Scene | [January — A year of good reading ahead](https://www.loc.gov/item/98510133/) | [3f05186r](https://tile.loc.gov/storage-services/service/pnp/cph/3f00000/3f05000/3f05100/3f05186r.jpg) | `b2bb5130ce82da242209d611cd4110160cdbb0f064617385c547d3dab33569ef` |
| Arts events | Emblem | [Bands on parade](https://www.loc.gov/item/98508363/) | [3f05169r](https://tile.loc.gov/storage-services/service/pnp/cph/3f00000/3f05000/3f05100/3f05169r.jpg) | `280b4ba53e1ab2a06e50cbd851c50e46591505b52aeedec6eb18139bc1990bcf` |
| Arts events | Layered | [Photography exhibition](https://www.loc.gov/item/98507251/) | [3b48827r](https://tile.loc.gov/storage-services/service/pnp/cph/3b40000/3b48000/3b48800/3b48827r.jpg) | `068b9b6e0a0b0b2489f06ab30d0014b470a1d8c9551ec983878fd6e302c1bdf9` |
| Arts events | Scene | [Noah, a human comedy](https://www.loc.gov/item/98516610/) | [3f05380r](https://tile.loc.gov/storage-services/service/pnp/cph/3f00000/3f05000/3f05300/3f05380r.jpg) | `8e9c34159f657dd62492b56c4500fe7f4d54a18d7f1eaa8391b846fccba85ace` |
| Health and safety | Emblem | [Keep your teeth clean](https://www.loc.gov/item/92517367/) | [38343r](https://tile.loc.gov/storage-services/service/pnp/ppmsca/38300/38343r.jpg) | `9938532ab0c52ad68cb035d72818d6fd3fb9e438cce070e70ff37c0f41a546b0` |
| Health and safety | Layered | [Work with care](https://www.loc.gov/item/98517388/) | [3b49002r](https://tile.loc.gov/storage-services/service/pnp/cph/3b40000/3b49000/3b49000/3b49002r.jpg) | `b4d55242a2664c24e8c5ecbdceceb0303f222d42fd5aa0a1cb562bc214b7b382` |
| Health and safety | Scene | [As old as creation — Syphilis is now curable](https://www.loc.gov/item/98516350/) | [3b48847r](https://tile.loc.gov/storage-services/service/pnp/cph/3b40000/3b48000/3b48800/3b48847r.jpg) | `6d860cc4beab18a743d65c46e94895107bf13e0d8fef23bf0d94676ed0560e25` |

### Build 144 native replay

The 12 downloaded JPEGs matched the hashes above. The reference CSV preview reported 12 valid rows. The import reported 12 failures and added no captures. Native Media saved one file and then the other eleven as separate captures. With the reference threshold left at its existing value, the Text + images model read 13 captures, 12 with images. The extra capture was the pre-existing synthetic quote. It appeared in none of the recorded Similar result lists.

| Mode | Same style first | Same theme first | Same style in top three | Style nDCG@3 |
| --- | ---: | ---: | ---: | ---: |
| Build 144 Similar | 1/12 | 6/12 | 2/36 | 0.064 |
| Scrollable Vision | 5/12 | 5/12 | 10/36 | 0.304 |
| Scrollable Composition | 3/12 | 2/12 | 12/36 | 0.319 |

Build 144 showed an empty state for three anchors and labeled every displayed match **Saved the same day**. Scrollable filled three results for every anchor. The table measures what users see, with absent results counting as misses. It cannot isolate reference model distance from recency or inclusion rules. Raw pairwise distances were unavailable for Build 144.

| Anchor ID | Build 144 results in display order |
| --- | --- |
| 92517367 | 98517388, 98517851 |
| 98507251 | 98517129 |
| 98507722 | 98510133 |
| 98508191 | 98517129, 98510133 |
| 98508363 | Empty |
| 98510133 | 98517129, 98508191, 98507722 |
| 98516350 | Empty |
| 98516610 | Empty |
| 98517129 | 98508191, 98510133, 98517388, 98518597, 98507251 |
| 98517388 | 92517367, 98517851, 98517129 |
| 98517851 | 92517367, 98517388 |
| 98518597 | 98517129 |

The 12 images moved to recoverable Trash. Library returned to the one pre-existing test quote, and Trash increased from 93 to 105. The task-downloaded model and its index were removed through Settings. Use in library search returned to Off. Sync was off for this device.

## Five native still-image results in Preview 96

Build 144 displayed five related images for Spare our trees. Preview 96 raises the native Similar inspector and its linked Library results from three to up to five still images. Reopening a Like This Smart Space uses the same ranking and mode. The CLI and MCP default to three and accept a limit up to 20. The image reader keeps its compact three-image list.

With the same 12 JPEGs in a disposable local vault, the foreground Swift fixture showed five Visual and five Composition results for that anchor. **Show all in library** produced the five Composition rows in their inspector order. Saving the filter as a Smart Space, navigating away and reopening kept that order. The native regression also checked source and Trash exclusion, saved Visual defaults, and agreement of the top three with CLI and MCP. The two native apps shared a five-result case. Enrollment thresholds and the complete ordering can still differ.

## Space membership and selection in Preview 173

The local app opened Similar from an anchor in a regular Space. Two other synthetic PNGs appeared, one inside that Space and one outside it. **Hide** removed only the capture already in the Space. **Select** left the current Library destination and its anchor in place. Selecting the remaining result and opening **Send to Agent** showed a one-capture sheet. After Done, **Show all in library** opened both matches with **Like this** and **Best Match**. The Swift fixture checked that Space filtering preserves image rank order and uses the saved Space ID.

Build 144 quit on opening its populated Library during this checkpoint. Its regular Space and Starred views were available. A fresh paired selection comparison remains open.

### Hidden matches and scoped selection in Preview 323

The downloaded app compared a synthetic image to one match inside its Space and one outside. Hide removed the inside row. Select and Actions → Star starred only the outside capture. The anchor stayed selected in its Space. The CLI and MCP each returned only the inside match when using the stable Space ID in both Visual and Composition.

After adding the outside match to the same Space, Preview 322 showed **No similar captures found** when both results were hidden. Preview 323 showed the hidden count and **Show**. Show restored both rows. After both candidates moved to the disposable vault's Trash, a fresh comparison showed the empty results message. The private 52 KiB inspector crop at `qa-private/comparison/preview323-similar-space.png` has SHA-256 `132371d2a2fba72eb79ba8aaed9282e2ba009f0086f0e63aa82cbddb9f6eb317`.

Build 144 opened an existing empty regular QA Space. It exited when the populated QA Like This Smart Space opened. The retest did not add captures to its native vault. Direct Build 144 Hide and Select behavior remains unverified.

## Save date and Similar labels in Build 144

Four synthetic PNGs used one anchor, two slight shifts of the same geometric composition, and a purple and yellow checkerboard. All were captured in one batch on December 4. With the Text + images model, the anchor's Similar inspector showed Near A, Near B, and Contrast in that order. All three displayed **Saved the same day**. The model reported five captures read, four with images. The fifth active capture was the synthetic quote used in the earlier QA.

| Created date changed in Info | Ordered results from Anchor | Same-day labels shown |
| --- | --- | --- |
| None | Near A, Near B, Contrast | All three |
| Near A moved to November 4 | Near A, Near B, Contrast | Near B and Contrast |
| Contrast also moved to November 4 | Near A, Near B, Contrast | Near B |

Changing dates removed the same-day label while preserving membership and order in this fixture. This test holds image bytes constant and does not measure tie-breaking, which may need a larger candidate set. Build 144's Created calendar closes and saves when a day is chosen. The two edits appeared in Info immediately and changed the captures' updated timestamps. This is a calendar-day check. Timestamp precision and time-zone behavior were outside the comparison.

The four images went to recoverable Trash. Library returned to the pre-existing synthetic quote. Trash increased from 105 to 109. The downloaded model and index were removed and Use in library search returned to Off.

## Creation date editing in Preview 97

Preview 97 opens a native calendar from **Created** in Info. Selecting another day preserves the existing local clock time when possible. The Rust write updates the creation and modification timestamps together and rejects a conflicting edit from a stale picker. The local replica format already carries creation timestamps and requires no schema migration. Imported source metadata stays in the receipt. CLI and MCP summaries use the edited date when its seconds differ from the original receipt.

In the foreground Swift fixture, the keyboard selected December 3 for Near A. After refreshing the fixture by navigating away and back, the grid placed it last and Info showed December 3. The independently downloaded CLI and MCP helper read that date and ordered it first on ascending creation sort. The Rust regression also checks imported subsecond order before editing, stale writes, an idempotent retry, date filtering, propagation to an existing local peer, and a reopened backup. Exact reference time-of-day behavior and live cross-device sync remain open.

## Same-day labels in Preview 98

Similar displays **Saved the same day** when the anchor and result share a day in the current calendar. It uses capture creation dates for image and text matches. A successful creation-date edit triggers a fresh comparison in the inspector. Date matching does not affect the similarity score or result limit.

The image fixture set the first Visual match to the same UTC calendar day as the anchor, then moved it to the previous day. Its label changed from present to absent while the ordered five IDs stayed identical. In the foreground fixture, Visual displayed four labeled rows and the backdated nearest image without a label. Composition also displayed the same-day labels. The paired Build 144 backdating check showed the same label behavior for the two changed captures. Native reference text labels and display across time-zone changes remain open.

## Second poster review in Preview 99

A second reviewer classified numbered contact sheets without seeing the first labels, themes, or rankings. The two reviews agreed on 10 of 12 posters. The second reviewer classified *Noah, a human comedy* as Layered because the animals and boat overlap with little depth. The reviewer classified *Fire wrecks a forest* as Scene with low confidence because the silhouettes and smoke suggest depth. All 12 JPEG hashes matched the recorded inputs.

| Mode | Independent same style first | Independent same style in top three | Independent style nDCG@3 |
| --- | ---: | ---: | ---: |
| Build 144 recorded native order | 1/12 | 4/32 | 0.121 |
| Scrollable Vision | 1/12 | 6/32 | 0.178 |
| Scrollable Composition | 4/12 | 12/32 | 0.364 |

Scoring treats matches as relevant when they share a style across themes. It counts at most three possible hits per query. Scrollable's isolated ranker replay reproduced the original-label scores above. Composition led top-three nDCG under both label sets. The default remains Vision pending a second design collection. The second review uses the same 12 images, so the result measures label sensitivity within this collection.


## Poster Parade holdout

The Library of Congress [Poster Parade](https://www.loc.gov/free-to-use/poster-parade/) supplied 19 JPEGs outside the earlier WPA corpus. The fixture crosses sport, commercial products, travel, entertainment and public campaigns. Two reviewers labeled numbered contact sheets independently before any scoring and agreed on 17 images. Each query compared with the other 18. A relevant match shares a style across themes. Each query contributes at most three possible hits.

| Review | Mode | Same style first | Cross-theme same style in top three | Style nDCG@3 | Same theme first |
| --- | --- | ---: | ---: | ---: | ---: |
| A | Vision | 2/19 | 11/54 | 0.174 | 9/19 |
| A | Composition | 3/19 | 13/54 | 0.218 | 6/19 |
| B | Vision | 1/19 | 9/49 | 0.133 | 9/19 |
| B | Composition | 3/19 | 12/49 | 0.226 | 6/19 |

Composition improved cross-theme style rank under both reviews. Only 3 of 19 queries placed a same-style match first, so this set supports using Composition for layout exploration while keeping Vision for general visual matching. This is a candidate-only holdout. The earlier WPA table contains the paired Build 144 results. The thumbnails and distances came from the same Swift code used by the shipped agent and CLI helper, with its feature cache redirected to disposable scratch.

| Theme | Catalog record | Scored JPEG | Review A / B | SHA-256 |
| --- | --- | --- | --- | --- |
| sport | [Join NSA, National Ski Association / Herbert Bayer.](https://www.loc.gov/resource/cph.3g04515/) | [JPEG 07](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/7.jpg) | layered / layered | `6d8bb202df4cbcd39f5f6862263b81f160676f0c16f11d44d1b83ca93a9e2bc2` |
| sport | [Jantzen / Binder.](https://www.loc.gov/resource/cph.3g06298/) | [JPEG 08](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/8.jpg) | scene / scene | `e00ccc4022a3ad4d3e6e327b1f3e06ba087b075cb9d6e634a1b86ecc3945d3eb` |
| public campaigns | [You--Buy a Liberty bond lest I perish / C.R. Macauley.](https://www.loc.gov/resource/cph.3g08032/) | [JPEG 09](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/9.jpg) | emblem / emblem | `025f3eb32c9083643dfc88ec3beee5298f2fccc22685a3d4ed51921cc54fa6d2` |
| public campaigns | [Join the Navy, the service for fighting men / Babcock.](https://www.loc.gov/resource/cph.3g09568/) | [JPEG 10](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/10.jpg) | emblem / emblem | `6fac506e780f7482325bac5294a68dd5b3678e01a5dc7974d0f8180b11de98bd` |
| public campaigns | [Gold zerschlächt Eisen. Bringt eurer Gold zur Goldankaufstelle...](https://www.loc.gov/resource/cph.3g11526/) | [JPEG 11](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/11.jpg) | layered / layered | `cee4b7998513e0086013c2222bc0788d3aaa27e10bd1141e85a6171b73d5cf65` |
| products | [Pâtes aux œufs et aux légumes. Nouilles, macaronis. Ferrari, Opéra, Paris](https://www.loc.gov/resource/cph.3g12092/) | [JPEG 12](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/12.jpg) | layered / layered | `a75a98ace2066375a6092c3dfb574b1a2fae6e2d3aced68dd9b0174dc09deeff` |
| entertainment | [Kellar in his latest mystery](https://www.loc.gov/resource/cph.3g12759/) | [JPEG 13](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/13.jpg) | emblem / layered | `3a3b291dff56a59345ec11f1aaba0e9c19671c787ad02f0da6f991132d59e458` |
| products | [Aetna dynamite](https://www.loc.gov/resource/cph.3g13310/) | [JPEG 14](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/14.jpg) | layered / layered | `07ac7229af2b7882cfad55deaeec5ff550d15083b485e73ab867d995835ea338` |
| travel | [Chicago, Braniff International Airways](https://www.loc.gov/resource/cph.3g13495/) | [JPEG 15](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/15.jpg) | layered / layered | `62bee140abf0d0a439c9e1b77dda9a5fae407f19620726c1731e1dbad6d549f6` |
| sport | [Patin-bicyclette -- Richard-Choubersky / PAL.](https://www.loc.gov/resource/cph.3g13915/) | [JPEG 16](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/16.jpg) | scene / scene | `48a506e5b7c468db4b275ae82a225213b6dcab339a94c55d0951e8d1b58bd49e` |
| public campaigns | [I want you for U.S. Army: nearest recruiting station / James Montgomery Flagg.](https://www.loc.gov/resource/ppmsc.03521/) | [JPEG 20](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/20.jpg) | emblem / emblem | `da01444b711acf6175e9b0f8291a4d02677b6f4579c4ca82e7f5b0de394fa65d` |
| entertainment | [Edison's greatest marvel--The Vitascope](https://www.loc.gov/resource/ppmsc.03761/) | [JPEG 21](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/21.jpg) | scene / scene | `a70faaaba0f6b0e88d0a6f8cd130cc32eb865a8ec8f9cc9edb1f24f50d17c99b` |
| travel | [Fly TWA New York / David.](https://www.loc.gov/resource/ds.06845/) | [JPEG 22](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/22.jpg) | scene / scene | `43bd62a6437b41ea92f77705e3cb1d2d675ff24dc1b957809e521dda7f8e9ef0` |
| products | [Chocolat Klaus / L. Capiello.](https://www.loc.gov/resource/ppmsca.10085/) | [JPEG 23](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/23.jpg) | emblem / emblem | `266ae6db9b40233d1b145a9daa122ca1974bff3e5f47cb7064879eeede97a52a` |
| travel | [Washington, D.C. - Braniff International Airways](https://www.loc.gov/resource/ds.11698/) | [JPEG 24](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/24.jpg) | layered / layered | `37d964292e1b802174ba8b58731756abf58a1920a972e12f622e7944c31a7784` |
| products | [Lloyd J. Harriss Pies](https://www.loc.gov/resource/ppmsca.12815/) | [JPEG 25](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/25.jpg) | scene / scene | `68eb778ef9d90718bb40a0b6e81d8c2c7b312b17ebd9b5f61086f63995b9e9f2` |
| public campaigns | [War gardens over the top. The seeds of victory insure...](https://www.loc.gov/resource/ppmsca.50988/) | [JPEG 29](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/29.jpg) | layered / emblem | `a6a057e7d9d249420fa937ca37032b0c79b9d89277d01a33e654fa4fca02623e` |
| entertainment | [The Barnum and Bailey greatest show on earth](https://www.loc.gov/resource/ppmsca.54863/) | [JPEG 30](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/30.jpg) | scene / scene | `e939d7d166336296de5f28b45455623cdcb7860a73d685a02448ebc115481ec6` |
| entertainment | [Forepaugh & Sells Brothers great shows consolidated...](https://www.loc.gov/resource/ppmsca.54904/) | [JPEG 31](https://www.loc.gov/static/portals/free-to-use/public-domain/poster-parade/31.jpg) | scene / scene | `a7a53e68ea2b3d39b0d034b1b7d6275783c06d2c47b500b4459fc8fdadf72427` |

| Anchor | Vision top three | Composition top three |
| --- | --- | --- |
| 07 | 08, 22, 13 | 31, 14, 13 |
| 08 | 07, 16, 31 | 16, 14, 24 |
| 09 | 20, 16, 25 | 20, 11, 16 |
| 10 | 20, 29, 13 | 23, 24, 21 |
| 11 | 23, 16, 15 | 31, 20, 09 |
| 12 | 31, 25, 23 | 31, 21, 30 |
| 13 | 23, 31, 16 | 22, 31, 30 |
| 14 | 16, 22, 15 | 08, 16, 24 |
| 15 | 24, 16, 23 | 31, 09, 29 |
| 16 | 15, 31, 23 | 08, 31, 24 |
| 20 | 09, 24, 10 | 11, 09, 31 |
| 21 | 29, 30, 16 | 22, 31, 30 |
| 22 | 14, 07, 10 | 13, 21, 31 |
| 23 | 15, 16, 11 | 10, 31, 24 |
| 24 | 15, 20, 16 | 31, 10, 16 |
| 25 | 12, 31, 20 | 24, 08, 16 |
| 29 | 21, 10, 24 | 13, 31, 15 |
| 30 | 31, 16, 21 | 31, 21, 22 |
| 31 | 16, 30, 12 | 30, 21, 24 |

The native ranking helper returned the same top three through CLI and MCP for all 38 mode and anchor combinations. Four additional cases agreed after filtering the candidate pool to explicit likes or dislikes, with both modes tested. These checks used a synthetic vault with the same 19 saved images.

## Interface layout and palette holdout

The corpus uses 24 original 960 × 600 interface screenshots. Each of four subjects (architecture, gardening, travel, and music) appears in an editorial split layout, a catalog grid, and a sidebar dashboard, each rendered in a light and a dark palette. Text, illustration, and some geometry vary by subject. Labels were set by rendering inputs before any ranking. Same-subject images remained in the candidate pool.

A broad match shares the layout and changes the subject. A strict match also changes the palette. For each mode, all 24 images served as anchors. Top 1 and Top 3 count queries with at least one qualifying match at that depth. Mean nDCG@5 rewards placing matches earlier.

| Mode | Broad top 1 | Broad top 3 | Broad nDCG@5 | Strict top 1 | Strict top 3 | Strict nDCG@5 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Visual | 8/24 | 22/24 | 0.667 | 0/24 | 9/24 | 0.271 |
| Composition | 16/24 | 24/24 | 0.815 | 0/24 | 0/24 | 0.220 |

Visual found a different-subject dashboard first for all eight dashboard anchors. Composition did the same for all eight catalog and all eight editorial anchors. Visual placed a strict match in the top three on five catalog and four editorial queries. Composition first admitted strict matches at ranks four and five. Several experimental edge and rank-weight changes gained strict hits while losing broad coverage. Both production modes retain their previous scoring. This test measures layout and theme sensitivity with generated labels. Independent style judgments and an enabled Build 144 visual replay remain open.

The native ranker and the downloaded Preview 104 CLI agreed on 48/48 ordered top-five lists. CLI and MCP agreed on 144/144 lists, including 96 restricted to explicit likes or dislikes. Anchor, trashed-image and note exclusion also passed. Installed CLI testing exposed a helper-discovery failure through the symlink created by `install cli`. Preview 105 resolves the symlink to the app before locating the bundled ranker.

## Stable CLI and MCP image candidates

Preview 108 reads candidate IDs and managed filenames in one SQLite statement before invoking the native ranker. A concurrent edit can no longer shift candidates between offset pages. The helper rechecks each returned capture against the current vault and preference filter. If a ranked capture becomes ineligible during the search, the response can contain fewer than the requested number. Visual and Composition distance functions are unchanged.

Preview 112 uses that snapshot in the native inspector, reader, and saved Like This views. The native ranker rechecks active state and the managed filename before returning each result. Native and agent ranking now share file loading, feature extraction, and cache validation. Both skip symbolic links and images outside the decoder's byte and pixel limits.

Preview 113 carries the scored managed filename back from the native helper. CLI and MCP skip a candidate if its current filename differs. A controlled test replaces one image between scoring and response assembly and verifies that only the unchanged match remains. The managed filename stays internal to the ranker.

Preview 121 applies the Library's preference filter to image candidates before ranking Like This results. This matches how CLI and MCP apply a preference. The native lookup checks preference again when it resolves each ranked capture. If a capture changes preference during the search, it can drop out without another result taking its place. Clearing the preference restores unfiltered ranking. The fixture selects a liked image outside the unfiltered Visual top five and a disliked image outside the Composition top five, then checks for each image in the filtered Library and through CLI and MCP. [Preference regression fixture](../../tests/image_similarity_style_fixture.swift)

Preview 122 resolves the source image and ranked candidates in one post-ranking read of the active library. Moving the source to Trash or replacing its managed original discards the ranking. The native surface clears those matches. MCP and CLI return a structured error when the source disappears or changes. A replaced candidate still drops out on its own. The tests cover a ranker that commits each change before returning its scores, and a native search issued from a stale view of a trashed image. [Rust transport fixture](../../tests/image_similarity_agents.rs) · [Native fixture](../../tests/image_similarity_style_fixture.swift)

Preview 135 applies the Rust Library filters before ranking Like This images. The native fixture applies a tag, Starred and a Words query separately to an image outside the unfiltered top five. Each finds the image, and clearing the filter restores the prior ranking. The same run verifies preference filtering, Visual and Composition, and ordered CLI and MCP results. A query that uses meaning search still passes through the Library meaning stage after image ranking. Build 144 filter composition and ranking equivalence remain open.

Preview 136 runs Library Meaning before visual ranking when Like This uses an image anchor. The selected Words/Meaning mode determines which candidates can reach the five-image limit. The source counts describe the eligible image pool before that limit, so switching to Words still reports meaning-only candidates. The native fixture uses a controlled meaning helper to return one visually distant image. It verifies that the image appears in All and Meaning, disappears in Words, and responds to threshold changes. A separate fixture verifies cancellation of the previous meaning request and keyword fallback. This exercises how the two searches combine. The Build 144 meaning corpus and paired visual ranking remain separate open checks.

### Explicit Meaning before image ranking in Preview 236

Preview 235 could return zero results when a user combined an explicit Meaning chip with Like This. The candidate image search first kept five results and then searched for meaning within those five. The native regression reproduced the problem with one eligible distant image outside the unfiltered five. The saved-filter path in Quick Search had the same ordering.

Preview 236 resolves the explicit Meaning filter before ranking visual candidates in the Library and when opening a saved Smart Space in Quick Search. The Rust vault restricts the image input to the returned IDs. The anchor remains excluded and the five-result limit still applies after ranking. The comparison uses controlled synthetic images and an injected meaning ranker to establish filter order.

Build 144 opened the existing **QA Like This 1204** Smart Space in Quick Search with zero captures. The Experiments pane showed the Text + images model unavailable, zero indexed images, and **Use in library search** off. Opening Inbox hit the previously observed duplicate capture ID. The comparison did not modify the reference captures, enable indexing, or download the model. A populated paired order for Like This with Tag, Starred, Words or Meaning remains open. [Reference vault behavior](https://resurf.so/guides/vault)

## Recolored poster replay

The 19 Poster Parade JPEGs matched their recorded SHA-256 values. Each poster was used as an original-color anchor, and again after grayscale conversion, luminance inversion, and blue/peach duotone conversion. The gallery used the original files and excluded the anchor's own poster. This kept exact copies out of the ranked list. The two existing human reviews defined related results as the same style across different themes. This replay tests palette changes on already labeled designs. Independent naturally recolored designs remain a separate comparison. [Library of Congress Poster Parade](https://www.loc.gov/free-to-use/poster-parade/)

| Anchor color | Visual nDCG@5, A / B | Composition nDCG@5, A / B | Contrast-normalized Vision nDCG@5, A / B |
| --- | ---: | ---: | ---: |
| Original | 0.223 / 0.164 | 0.227 / 0.238 | 0.255 / 0.208 |
| Grayscale | 0.251 / 0.195 | 0.227 / 0.238 | 0.269 / 0.210 |
| Inverted luminance | 0.251 / 0.220 | 0.227 / 0.238 | 0.269 / 0.210 |
| Blue/peach duotone | 0.182 / 0.141 | 0.227 / 0.238 | 0.275 / 0.209 |

The contrast probe encoded absolute distance from the median luminance, scaled by the 5th-to-95th percentile span, before Apple Vision. The probe improved duotone scores over unmodified Vision. It ranked higher than Composition under review A and lower under review B for every palette. The optional edge-input probe also varied by reviewer and palette. Both shipped scoring modes retain their existing distances. The Build 144 ranks earlier in this document come from a different poster set, so this is a Scrollable-only comparison.

## Result cutoff against Build 144

Tested whether a single distance cutoff could reproduce which results appeared for the 12 WPA posters in the earlier Build 144 review. Verified every JPEG hash and scored all 132 directed pairs in each Scrollable mode. For each held-out anchor, selected the cutoff that maximized F1 on the other 11 anchors. This tests membership against recorded display lists. It does not measure independent style judgments, since the same images recur across splits and Build 144 supplied no pairwise scores.

| Mode | Displayed pairs recovered | Extra pairs | Missed pairs | Exact result sets | Empty sets recovered |
| --- | ---: | ---: | ---: | ---: | ---: |
| Visual | 10 | 29 | 10 | 3/12 | 2/3 |
| Composition | 18 | 91 | 2 | 1/12 | 0/3 |

These cutoffs do not reproduce reference membership. The production rankers retain their current behavior. The reference still has an observed empty-results case that Scrollable's nearest-image ranking does not reproduce.

### Synthetic admission controls in Preview 273

Two generated 240 × 170 PNG families used an emblem layout and a block layout. Each had a three-pixel shift, an opposite-palette version with the same shapes, and a same-palette distractor with different shapes. The Preview 272 CLI and MCP produced identical orders and distances. Visual ranked the shifts first at distances 0.05531 and 0.14912. Composition ranked the opposite-palette variants first at 0.00002 and 0.00004. Both modes ranked the distractors last. With just the anchor and distractor, both modes still returned the distractor. With just the anchor, both returned zero results. This run used separate disposable libraries and did not open or index the installed reference library.

These controls reproduce Scrollable's current admission behavior. They provide no new Build 144 cutoff or evidence that a global distance is suitable across styles. The paired evidence still consists of the retained poster and generated-image observations. Ranking stays unchanged.

### Controlling the result count on the 12 paired posters

The Preview 253 helper replayed the same 12 SHA-256-verified posters used for the native Build 144 test. The two Scrollable modes each returned all 11 eligible images from a disposable Library. CLI and MCP gave the same order in all 24 lists. For each anchor, the analysis then kept as many Scrollable ranks as Build 144 had displayed. The three reference empty lists therefore matched by construction. Production result limits and scoring stayed in place.

| Mode | Exact order with reference count | Exact order for nonempty reference lists | Reference results recovered | Same first result among 9 anchors |
| --- | ---: | ---: | ---: | ---: |
| Visual | 5/12 | 2/9 | 9/20 | 2/9 |
| Composition | 4/12 | 1/9 | 5/20 | 1/9 |

For the existing different-theme style labels, nDCG@3 was 0.064 for Build 144, 0.201 for the shortened Visual lists, and 0.186 for the shortened Composition lists. The result count alone leaves substantial differences in which posters appear and where they rank. This compares against the prior live Build 144 results. A follow-up located the synthetic `QA Date Anchor.png` in Build 144 Quick Search but did not reach its populated inspector with the existing Library filter in place. The follow-up added no new reference ranks. [Paired poster corpus](#cross-theme-poster-relevance-in-preview-94)

## Independent print holdout and exact-copy ties in Preview 142

This holdout used 12 different late nineteenth-century prints from the Library of Congress Artist Posters collection. The four images per designer came from three designers. All images retain their source colors. Designer identity is a style proxy. A single visual review placed each image in a warm or cool group before running the rankers. Creator, subject, publisher and palette can correlate in this small set. [Library of Congress Artist Posters](https://www.loc.gov/pictures/collection/pos/)

| ID | Designer | Palette | Catalog image | SHA-256 |
| --- | --- | --- | --- | --- |
| 01 | Bradley | cool | [The Chap-book](https://www.loc.gov/resource/ppmsca.42192/) | `80f0d63f663a22c3b22b1eca30ecf64a93c14612e4cb499342507a3f5039dfd7` |
| 02 | Bradley | warm | [When hearts are trumps](https://www.loc.gov/resource/ppmsca.42190/) | `5b3a236404ae9c57f97b15268cb48ceb3158294430f53c318583526036d18b44` |
| 03 | Bradley | cool | [Whiting's ledger papers](https://www.loc.gov/resource/ppmsca.42202/) | `acb1d086c0c7aaf5c7d04aa79b89cd7cdf2e7e4b6bd9fb651ad582187344fcf7` |
| 04 | Bradley | cool | [Chap Book Thanksgiving](https://www.loc.gov/resource/ppmsca.05938/) | `eaf72cd6a8fd5ed1ab4fd572a6fca5a7e67fbbd824216965e51a5673e42a150c` |
| 05 | Penfield | cool | [Harper's October 1894](https://www.loc.gov/resource/ppmsca.43088/) | `982ace8ff3b7caa1f991c7a193a912aa342ec7347a0c915e314d2a63d9fa9205` |
| 06 | Penfield | warm | [Harper's October 1893](https://www.loc.gov/resource/ppmsca.43077/) | `03af6d3237a61167125368c16431ef29b2df74f990458c5eb6c0edb29d6aacb4` |
| 07 | Penfield | warm | [Harper's January](https://www.loc.gov/resource/ppmsca.43089/) | `8742c3be63173f3c61d7ad6af1e5c15ff53d9c13e606a6510aa59e14a9bb2e4d` |
| 08 | Penfield | warm | [People we pass](https://www.loc.gov/resource/ppmsca.05950/) | `81c0e79f1b1e18a1df694f7ccf6c2e181abbaa9deafca17b5074d92194715a67` |
| 09 | Rhead | warm | [The Quartier Latin](https://www.loc.gov/resource/ppmsca.10092/) | `a499c3077b73040cb74ee702400551227c2ef0f6ad8f3287d3dcc7f02361c749` |
| 10 | Rhead | warm | [L. Prang holiday publications](https://www.loc.gov/resource/ppmsca.43212/) | `fdeb3bf8754851eec26134f1c469144fd9f239577ac6d866b64bfaabbad91d8d` |
| 11 | Rhead | cool | [Poster calendar for 1897](https://www.loc.gov/resource/ppmsca.43208/) | `33a86615635ed3c111fdc7f712c45841848c395b87eed91c1a4176cf3ea64df9` |
| 12 | Rhead | warm | [Harper's Bazar Easter](https://www.loc.gov/resource/ppmsca.43217/) | `60ece8b73f891c3dfb1a1e11a844360086b94a5d09dad6525ecd9064330ccf85` |

The input was the medium CDN JPEG for each reproduction number. Each image was an anchor against the other 11. A cross-palette hit had the same designer and a different palette group. Top-one and top-three are query counts.

| Mode | Same designer top 1 | Same designer top 3 | Same designer nDCG@5 | Cross-palette top 1 | Cross-palette top 3 | Cross-palette nDCG@5 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Visual | 9/12 | 12/12 | 0.663 | 5/12 | 11/12 | 0.659 |
| Composition | 4/12 | 8/12 | 0.437 | 3/12 | 5/12 | 0.424 |

Pairs with different subjects and publishers are still needed to isolate style preference. This holdout supplies no new Build 144 ranks. The 24 CLI and MCP rank lists agreed, and the source tie fix produced the same lists on the holdout.

With five other solid-color captures and one exact copy, all six Composition distances were zero. Preview 141 put the copy sixth because its ID sorted last. Preview 142 puts it first before taking the result limit. Only a distance tie prefers identical original bytes. Distances, preference filters and the public model identifier retain their existing meaning.


## Cross-subject poster holdout in Preview 170

Eighteen previously unscored images came from three Library of Congress collections. Each set supplied six examples. Two visual reviews assigned a dominant composition label before inspecting the ranks. They agreed on 13 of 18 images. The labels describe style at the level of isolated emblems, layered shapes or text blocks, scenes with depth, and typography-led work. [Advertising Food](https://www.loc.gov/free-to-use/advertising-food/) · [Travel Posters](https://www.loc.gov/free-to-use/travel-posters/) · [World War I Posters](https://www.loc.gov/free-to-use/wwi-posters/)

A relevant result shares the reviewer's style label and belongs to a different subject group, defined by collection in this sample. The stricter score also requires different visible commissioning or brand groups. The group labels are coarse, inferable from the poster face, and exclude unknown credits. The US federal group combines agencies and programs conservatively. This measures subject and sponsor changes. Printer and publisher attributions still need independent verification.

The Preview 170 packaged CLI and MCP returned identical scores, order, and metadata on 36 full result lists and four explicit like/dislike filter cases. The palette control used L1 distance on eight bins per sRGB channel after downsampling to 64 × 64. The random baseline is the expected score for a uniform ordering of the other 17 images. nDCG@5 excludes anchors with zero relevant results.

| Comparison | Eligible queries A / B | Visual nDCG@5 A / B | Composition nDCG@5 A / B | Palette nDCG@5 A / B | Random nDCG@5 A / B |
| --- | ---: | ---: | ---: | ---: | ---: |
| Different subject | 14 / 17 | 0.200 / 0.197 | 0.448 / 0.278 | 0.289 / 0.274 | 0.279 / 0.263 |
| Different subject and commissioning group | 12 / 15 | 0.099 / 0.153 | 0.327 / 0.215 | 0.314 / 0.240 | 0.245 / 0.245 |

Composition placed a relevant cross-subject match first for 10/14 and 7/17 queries, compared with 4/14 and 4/17 for Visual. Under the stricter definition these counts were 5/12 and 4/15 for Composition, 0/12 and 1/15 for Visual. Visual put the same subject first for 12/18 queries, Composition for 2/18. This supports keeping Composition available for exploratory style retrieval. Its advantage over the palette control under the stricter criterion depends on the reviewer. The shipped default stays in use. The earlier Build 144 observations cover a separate set. This fixture supplies no new Build 144 native ranks.

The scored files are the original JPEGs served on the collection pages. IDs H01–H06 are food, H07–H12 travel, and H13–H18 campaigns. The top five in each column are from the full gallery. Labels and ranks below make the scoring inputs inspectable.

| ID | Catalog | Scored image | Review A / B | Commissioning group | SHA-256 |
| --- | --- | --- | --- | --- | --- |
| H01 | [Catalog](https://www.loc.gov/resource/cph.3g09739/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/advertising-food/food-1.jpg) | typography / typography | US federal | `0824f5ccd7ea1583d5a3af02eeed0977d03800551ff319b8fef6b67c00452f01` |
| H02 | [Catalog](https://www.loc.gov/resource/cph.3b48160/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/advertising-food/food-5.jpg) | layered / emblem | Snider | `5c441170b0ea9762b0cccadaee538839232ceaa0665e9674e037658eafed23c0` |
| H03 | [Catalog](https://www.loc.gov/resource/ppmsca.05583/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/advertising-food/food-6.jpg) | layered / layered | Loring | `2b0c890646c5e859fd7bdd1f4adb13df258942a0edd77a4542d661f65be2546d` |
| H04 | [Catalog](https://www.loc.gov/resource/cph.3g09663/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/advertising-food/food-11.jpg) | scene / layered | US federal | `ecdc54f16a384dd327fb96a6da56d584595e427aa4dc48e5ec07d32479ccbdef` |
| H05 | [Catalog](https://www.loc.gov/resource/ppmsca.43806/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/advertising-food/food-42.jpg) | scene / scene | Rohe | `c788eaaf38930bccc89de6ebc6e52ba0b3031c47391c7272802e4feaf02e15ed` |
| H06 | [Catalog](https://www.loc.gov/resource/trmk.1t15762/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/advertising-food/food-43.jpg) | layered / layered | Brookmire | `38bb5659cd952487cbe044402a1d856afff9994f3ae8707b5e803be5c57b0aed` |
| H07 | [Catalog](https://www.loc.gov/resource/ppmsca.13399/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/travel-posters/13399u.jpg) | scene / scene | US federal | `99b55a166f177ff604d6123cd79315013ae6dab2373e2f02c91e384baac8b1f5` |
| H08 | [Catalog](https://www.loc.gov/resource/cph.3g05158/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/travel-posters/3g05158u.jpg) | scene / scene | US federal | `ca2b3c85165ad649a9874d8fed8db80d95adc7f8055c1cd1314742c694454f18` |
| H09 | [Catalog](https://www.loc.gov/resource/ppmsca.13396/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/travel-posters/13396u.jpg) | scene / scene | US federal | `226cb7ab52e4003ac5c61c9a14e3733340b71d8955df42c809163bf3e153e6dd` |
| H10 | [Catalog](https://www.loc.gov/resource/cph.3b48750/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/travel-posters/3b48750u.jpg) | layered / layered | US federal | `d5dfb191bebcc5b30aafa4bc4cfd727810f8a7e3f765ee364343eba40333e5f2` |
| H11 | [Catalog](https://www.loc.gov/resource/ppmsca.43496/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/travel-posters/43496u.jpg) | scene / scene | Unknown | `aa30eba6a2a609a694c0866861431c207f2f875c3a051586056479462d23c1f7` |
| H12 | [Catalog](https://www.loc.gov/resource/ppmsca.04892/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/travel-posters/04892u.jpg) | layered / layered | Sea Cliff | `83d2932667be3987dd422d01e19624715e10f6173664e90f962aed2a12f9425a` |
| H13 | [Catalog](https://www.loc.gov/resource/ppmsca.40823/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/wwi-posters/4.jpg) | layered / scene | YWCA | `db54282071be46840d8dc13b3a10420535af357b2bc14e5ae4997eb80ded8c58` |
| H14 | [Catalog](https://www.loc.gov/resource/ppmsca.05663/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/wwi-posters/9.jpg) | emblem / layered | Jewish Relief Campaign | `42e096fd0acd8d83a861d4c53f247acb8ea5e5a99ee7e1a94eaa4c9d18eb32d6` |
| H15 | [Catalog](https://www.loc.gov/resource/cph.3g12191/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/wwi-posters/13.jpg) | emblem / emblem | German loan campaign | `a20f1cbe4993da9a2022478dfb66ae069a42fdde69734fdd7c9c083fea43e66f` |
| H16 | [Catalog](https://www.loc.gov/resource/cph.3g09547/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/wwi-posters/15.jpg) | layered / layered | Unknown | `dda69281873bddaf94cb339609154bba22eac513dc8fc689d337e534e2888e7f` |
| H17 | [Catalog](https://www.loc.gov/resource/ppmsca.40831/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/wwi-posters/21.jpg) | scene / layered | American Library Association | `4fcba2682cc91b0b743968f731c630963e44c888676f1466abea083bf26c0da5` |
| H18 | [Catalog](https://www.loc.gov/resource/ppmsca.40832/) | [JPEG](https://www.loc.gov/static/portals/free-to-use/public-domain/wwi-posters/23.jpg) | emblem / emblem | American Red Cross | `19b658b353b6180c9af62656b7edd3148dcbc663ddba916a0265ff6145d019b2` |

| Anchor | Visual top five | Composition top five | Palette top five |
| --- | --- | --- | --- |
| H01 | H03, H16, H04, H08, H12 | H04, H02, H11, H03, H13 | H14, H09, H05, H03, H10 |
| H02 | H16, H03, H17, H07, H11 | H13, H03, H01, H05, H04 | H17, H13, H12, H10, H16 |
| H03 | H16, H01, H15, H11, H18 | H16, H05, H13, H17, H18 | H14, H09, H05, H07, H01 |
| H04 | H12, H05, H18, H14, H01 | H11, H05, H07, H03, H13 | H17, H16, H08, H02, H13 |
| H05 | H11, H06, H03, H04, H08 | H03, H07, H09, H11, H04 | H10, H18, H13, H14, H09 |
| H06 | H16, H17, H11, H05, H03 | H09, H11, H04, H08, H05 | H18, H11, H12, H15, H05 |
| H07 | H12, H10, H09, H16, H11 | H05, H15, H11, H14, H03 | H10, H13, H09, H14, H18 |
| H08 | H10, H12, H07, H13, H03 | H15, H11, H03, H09, H07 | H02, H04, H17, H11, H16 |
| H09 | H07, H11, H10, H17, H13 | H05, H11, H08, H10, H04 | H14, H05, H03, H01, H07 |
| H10 | H12, H07, H13, H08, H11 | H16, H03, H11, H05, H09 | H05, H13, H07, H14, H17 |
| H11 | H14, H07, H05, H10, H03 | H04, H07, H03, H05, H09 | H18, H05, H13, H15, H07 |
| H12 | H10, H07, H13, H08, H17 | H03, H05, H13, H04, H18 | H14, H15, H02, H18, H13 |
| H13 | H16, H10, H12, H08, H07 | H03, H16, H02, H05, H04 | H17, H10, H18, H05, H07 |
| H14 | H16, H11, H17, H18, H07 | H07, H11, H16, H03, H08 | H09, H05, H01, H12, H03 |
| H15 | H16, H14, H03, H07, H18 | H08, H07, H05, H03, H16 | H18, H12, H11, H14, H05 |
| H16 | H18, H13, H14, H17, H15 | H03, H10, H13, H17, H14 | H13, H04, H02, H03, H10 |
| H17 | H16, H14, H18, H12, H06 | H03, H05, H16, H13, H11 | H13, H02, H10, H07, H18 |
| H18 | H16, H14, H17, H03, H11 | H03, H05, H12, H11, H04 | H13, H11, H05, H15, H06 |

### Preview 228 layout relevance replay

The current image feature code reran the two 12-card synthetic layout fixtures. In the held-out alternating-palette comparison, Composition put a same-layout card first on 6/6 queries and achieved nDCG@3 of 1.000. Vision hit 2/6 with nDCG@3 of 0.412. In the held-out fixed-palette stress set, Composition hit 6/6 and Vision hit 1/6. These tests measure generated layout families. Real-design style labels and a new Build 144 ranking comparison remain open.

### Preview 247 native and agent layout replay

Each of the 12 cards in both layout fixtures became an anchor in a separate disposable vault. The native ranking actor and the released CLI and MCP returned the same ordered capture IDs for all 144 combinations of anchor, Visual or Composition, and all, like-only or dislike-only preferences. CLI and MCP item payloads also agreed. Every filtered result carried the requested preference, and every list excluded the anchor.

On the six held-out alternating-palette queries, Composition ranked an opposite-palette card with the same layout first in 6/6 cases. Vision did so in 0/6. Composition ranked the same layout first in 6/6 held-out fixed-palette queries. Regression assertions now enforce the Composition results on both fixtures. This checks synthetic layout separation and consistency across entry points. Real-design ranking under palette and publisher changes, and the Build 144 Similar comparison, remain open. [Regression fixture](../../tests/image_style_relevance.swift)

### Preview 247 real poster palette and publisher controls

All 18 Preview 170 source JPEGs matched the listed SHA-256 digests. The Preview 247 CLI and MCP agreed on the full 17-result order and item payloads for all 36 anchor and mode combinations. The two existing style reviews stayed separate. The palette baseline used L1 distance across three eight-bin sRGB histograms from 64 × 64 images.

The first comparison kept matches from a different subject collection and commissioning group. It also required palette distance above the median for that anchor. The second substituted the catalog's named publisher for the commissioning group. Relevance used the original style labels and ranking stayed over the full gallery in both comparisons. Queries with no relevant result were excluded from nDCG@5.

| Relevance requirement | Eligible A / B | Visual nDCG@5 A / B | Composition A / B | Palette A / B |
| --- | ---: | ---: | ---: | ---: |
| Different subject, commissioner and above-median palette distance | 7 / 13 | 0.095 / 0.145 | 0.175 / 0.132 | 0.000 / 0.000 |
| Different subject and named catalog publisher | 4 / 6 | 0.327 / 0.200 | 0.077 / 0.000 | 0.472 / 0.135 |

The palette baseline's top five are all below its own median by construction. A separate matched-palette control picked the different-style candidate closest to each relevant poster's palette distance from the anchor. It accepted pairs whose distance differed by at most 0.15 on the summed three-channel L1 scale of 0 to 6. With different subject and commissioner, Visual ranked the same-style poster first in 7/20 pairs for review A and 16/33 for B. Composition did so in 9/20 and 14/33, and Palette in 10/20 and 21/33. The catalog-publisher slice had only two matched-palette pairs per reviewer, drawn from two anchors each.

Eight catalog records named a publisher in **Created / Published**. The replay grouped H02 with H13 under the US Printing family, H07 with H09 under National Park Service, and H08, H10 and H12 under the WPA Federal Art Project. H15 lists Hermes. This conservative grouping leaves different founding or imprint identities unresolved. The remaining ten records did not name a publisher in that field and were ineligible for the catalog-publisher comparison. These results do not establish a real-design advantage across reviewers. Production scoring stayed unchanged. This run collected no new Build 144 ranks. [Poster sources and labels](#cross-subject-poster-holdout-in-preview-170)

### Space-scoped image search in Preview 314

Pass `space` to MCP or `--space` to the CLI to limit image matches to one Space by name or stable ID. The anchor may be outside that Space. Candidates are filtered before ranking and checked again after ranking. The packaged fixture checks a renamed Space, a Like filter, and a one-result limit with an exact match outside the Space. The Rust fixture removes a candidate's membership while scoring and verifies that it is omitted.

The replay verified the 18 JPEG hashes in the Preview 170 holdout. Its three subject collections became three project Spaces. Each poster served as an anchor against both other Spaces in Visual and Composition. MCP used the Space ID and the CLI used its name. They agreed on all 72 ordered five-result lists, including distances. All 360 results belonged to the requested Space.

| Mode | Same style first A / B | nDCG@5 A / B |
| --- | ---: | ---: |
| Visual | 12/28 / 13/31 | 0.665 / 0.675 |
| Composition | 15/28 / 13/31 | 0.598 / 0.620 |

The scores use the two existing style reviews and omit anchor–Space combinations with zero same-style candidates. Each candidate pool contains six images from one other subject. These scores apply to that reduced pool. The reference app has prior whole-library observations, and the retained evidence has no paired Space-scoped ranking. Neither encoder nor ranking logic was changed. [Poster sources and labels](#cross-subject-poster-holdout-in-preview-170) · [Build 144 poster comparison](#cross-theme-poster-relevance-in-preview-94)
