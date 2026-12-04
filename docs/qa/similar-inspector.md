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
