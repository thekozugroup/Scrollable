# Semantic search corpus QA

## Exact corpus seeded through the public CLI

The Build 144 helper submitted all six recovered bodies to a disposable copy of the synthetic vault. Omitting the title, setting it to an empty string, and setting it to null during submission all derived a title from the first line. The public `capture update ID --title ''` then cleared each derived title. Targeted Get confirmed all six null title fields and all six exact Markdown SHA-256 digests. `capture find bike` still reported `interpretation.meaning.status: not_ready`. This establishes a reproducible exact-input seed. A supported way to point the reference GUI at that disposable vault and index it is still unverified.

The publisher documents that the Mac app chooses its vault location and has no setting to change it. The next enabled replay needs a separate reference GUI session with a clean vault. [Vault location guide](https://resurf.so/guides/vault)

## Original comparison

On 3 December 2026, the supplied Resurf build 144 helper was run against an explicit disposable copy of the synthetic pass6 vault. Six notes were created through its public `note` command; the fixture already contained one unrelated synthetic QA note. Their stable titles, bodies, query labels, and intended relationships are in [semantic-corpus.json](../../tests/fixtures/semantic-corpus.json). `related_title` expresses the test author's intended relationship, not a reference relevance judgment.

For each query, `find QUERY --json` and `find QUERY --words-only --json` were run before and after the public `index rebuild`. The rebuild reported seven indexed captures. No app UI, private code, provider call, or real library was used.

| Query | Category | Default results | Words-only results |
| --- | --- | --- | --- |
| `ocean` | Direct | Harbor crossing | Harbor crossing |
| `bicycle` | Direct | Careful repair | Careful repair |
| `sea` | Related to ocean | None | None |
| `bike` | Related to bicycle | None | None |
| `woodland` | Related to forest | None | None |
| `volcano` | Unrelated control | None | None |

Results were identical before and after rebuilding. Every default query reported `interpretation.meaning.status: not_ready` and `found: 0`; its message directed the user to enable search by meaning in the app's Similar tab or Settings → Experiments. Every words-only query reported `status: words_only` and `found: 0`. The public CLI index rebuild did not enable semantic search. The `found` field concerns meaning results, so zero does not mean the direct lexical results were absent.

This establishes the disabled-state and lexical baseline only. It does **not** establish expected semantic matches, ranking, thresholds, confidence, false positives, or behavior after model/index setup. The fixture relationships are candidate queries for a future measured run, not required semantic assertions. A meaningful enabled-state comparison requires app-side setup and indexing on the disposable copy; the parent owns GUI work. No claim is made that indexing definitely succeeds on this machine or that app-side setup is the only possible supported route.

The disposable vault and its generated reference index were removed after measurement.

## Build 144 experiment availability

On December 3, 2026 the supplied reference opened from a read-only mount and showed 0 active items in its synthetic Library. Settings → Experiments offered the Text + images model, listed at 440M parameters and 388 MB. Its status required a model download before the library could be read. The switch for Use in library search was off and disabled.

Two later attempts used normal macOS launch, first from the read-only image and then from a signature-verified local copy. macOS translocated the application. Accessibility requests timed out before the download controls could be reached again. The model, library and experiment settings stayed at their initial values. The local copy and its Launch Services registration were removed.

An additional native launch and an explicit-vault CLI preflight also timed out. All task-started reference app and helper processes from these attempts exited. macOS system policy held the read-only image during ordinary eject attempts. The earlier table remains the measured lexical and disabled-state baseline. The enabled semantic comparison is open.

## Preview 13 enabled ranks and build 144 preflight

The reference launched from the existing read-only image. Library showed 0 active captures and the known synthetic Trash count of 20. Experiments identified **EmbeddingGemma 2**, **440M parameters · 388 MB** for **Text + images**, **Download**, **Captures read 0**, and **Use in library search** disabled and off. The similarity threshold was 0.75. Advanced exposed **Remove active model**. Neither Data settings nor the workspace menu provided a verified way to direct GUI indexing to the disposable CLI vault. No model was downloaded, and no search or provider setting was changed.

Signed Scrollable Preview 13 ran with only the six fixture notes in a disposable vault. Settings showed **Search by meaning** on. The dedicated **Search by Meaning** window used **All** preferences:

| Query | Preview 13 CLI Find, in order | Preview 13 enabled native results, in order |
| --- | --- | --- |
| ocean | Harbor crossing | Harbor crossing |
| bicycle | Careful repair | Careful repair |
| sea | None | Harbor crossing |
| bike | None | Careful repair; Railway commute |
| woodland | None | Forest paths |
| volcano | None | None |

The related query `bike` therefore had one additional candidate hit. Enabled reference ranks remain open. A valid paired rerun needs a verified temporary GUI library before downloading and indexing with the reference experiment. The alternate AI suggestion acceptance check was unavailable because the loopback Ollama endpoint at port 11434 refused connection and no runnable Ollama binary was found in the standard locations checked. No acceptance credit was added.

### Authorized build 144 native follow-up

The parent identified the existing GUI vault as the synthetic test destination based on the empty Library, known synthetic Trash, and local-only status. Before seeding, its Library showed 0 active captures and 21 known synthetic Trash items, including the preceding fixture-provider note. Sync showed **off for this device**. Experiments showed no downloaded model and 0 captures read. Free disk space was approximately 1.2 TiB. The official in-app download reported a 453 MB transfer, distinct from the 388 MB model label. **Read library** completed and reported 6 captures read, 0 with images. Search by meaning was enabled at the unchanged 0.75 threshold.

The six native Note saves encoded the fixture title as the first body line. The native editor did not reproduce the fixture byte-for-byte. In particular, reopening the bicycle result exposed an edited final line that included “Railway commute.” The public helper rejected the UI-derived vault path with `vault_invalid` (manifest missing or unreadable). Consequently the native observations below are a partial comparison, with no fixed-corpus acceptance credit.

| Query | Build 144 native observed result |
| --- | --- |
| sea | No results |
| bike | No results |
| woodland | One meaning-only hit. Opening it showed Forest paths and the hiker note. |
| volcano | No results |
| ocean | No results |
| bicycle | One hit. Opening it showed Careful repair and the mechanic note, with the body difference above. |

Afterward, **Use in library search** was switched off and **Advanced → Remove active model** restored the **Download**, **Captures read 0**, and disabled/off search state. The six active test captures were moved to recoverable Trash. Library returned to 0, Trash reached 27, and the task-started reference process quit. The pre-existing disk stayed mounted.

### Exact-input recovery

A no-GUI recovery checked the mounted build 144 helper's public vault discovery and explicit-vault reads. `vault list --non-interactive` returned no vaults. `vault stats --vault` returned `vault_invalid` for the GUI-observed sandbox path. The manifest exists there, but the shell could not read it. The alternate display path outside the container returned `vault_unavailable`. No broad Trash listing or unrelated note content was read.

The earlier build 144 ranks remain the observed oracle for that native run. The six exact stored titles, bodies, and their hashes could not be recovered, so no reconstructed fixture or exact-input Scrollable replay is reported. The public six-note fixture remains the intended input. In the native reference run, some cards showed **Untitled** while the fixture title was visible in the note body. That can change title indexing versus the existing Scrollable fixture, which supplies each title in its own field. The Scrollable ranker separately embeds the title and bounded opening passages with Apple's Natural Language sentence embeddings. Build 144 displayed EmbeddingGemma 2 and used a 0.75 similarity threshold. The observed rank differences cannot be assigned to input fields, embedding models, or ranking thresholds independently.

### Exact recovered inputs replayed in signed Preview 14

Native **Back up…** exported the known synthetic vault after Library showed 0 active items, Trash showed 27, and Sync showed off. The original Library and Trash counts stayed unchanged. In the extracted backup, the build 144 CLI listed the six most recent deleted notes. All six shared the corpus cleanup time and their bodies began with the six intended labels. A targeted `capture get --include content --require-all` read only those six IDs. Each managed Markdown file matched its reported SHA-256. The [recovered fixture](../../tests/fixtures/semantic-corpus-build144-native.json) preserves the absent title fields and the exact returned Markdown, including truncations and the railway text appended to Careful repair.

The canonical signed build 14 `scrollable-meaning` helper ranked all six recovered documents in a disposable cache directory. The input represented an absent title as an empty string because the helper requires a string. It kept the body byte-for-byte as returned, without deriving titles from the first line. The names in this table identify the records by their first body line.

| Query | Build 144 enabled native observation | Preview 14 helper, ranked |
| --- | --- | --- |
| ocean | None | None |
| bicycle | Careful repair | Careful repair |
| sea | None | None |
| bike | None | Careful repair, Railway commute |
| woodland | Forest paths | Forest paths |
| volcano | None | None |

Five of six queries matched on hit identity and order. `bike` remained the difference. Recovering the actual truncated Harbor crossing text accounted for the missing literal `ocean` term in this corpus. Empty title fields also mean neither candidate title matching nor title embeddings could contribute. This compares the persisted payload to the existing Build 144 oracle. It does not establish the exact semantic features retained in the original index at query time. No new model download or acceptance credit.

### Preview 21 score inspection

The production candidate ranker was fed the same six records with an isolated cache. For `bike`, Careful repair scored 0.343158 and Railway commute 0.000335. For `woodland`, Forest paths scored 0.128517. Raising a single cutoff enough to exclude both `bike` hits would also exclude the desired `woodland` hit. The candidate still needs a ranking change supported by broader paired samples. The source, packaged build and acceptance count stayed the same after this probe.

### Preview 31 phrase follow-up

The packaged Preview 31 meaning helper replayed the six recovered Markdown bodies after their hashes were verified. The six single-word results reproduced the earlier measurements, including the two results for `bike`. Five additional phrase probes each returned all six notes. Forest paths, Railway commute and Kitchen notebook ranked first for `forest walk`, `train journey` and `tomato cooking`, respectively. Night astronomy ranked first for both `bike repair` and the negative control `volcanic eruption`. This is candidate-only evidence of low selectivity in the positive-score cutoff for this corpus.

A new paired run needs the same verified title fields and body hashes in the reference index. Run these 11 queries in both apps with Words Only and meaning search enabled. Record ordered hits and meaning attribution. Keep the reference threshold at its observed 0.75. Compare the candidate's word and sentence scores after collecting the paired results. No ranking change or acceptance credit follows from the candidate-only run.

### Build 144 live rerun with six complete notes

Build 144 read six synthetic notes with EmbeddingGemma 2 and a threshold of 0.75. Each note had an empty title field and stored its label as the first Markdown line. A disposable native backup provided the exact six active note bodies through the public CLI. All six had a trailing newline. The copied vault returned `not_ready` for semantic CLI search, so the enabled reference observations come from the live Library. Words Only was measured against the backup. Its two hits were Harbor crossing for `ocean` and Careful repair for `bicycle`. [Complete fixture and body hashes](../../tests/fixtures/semantic-corpus-build144-complete.json)

| Query | Build 144 Library | Scrollable before change, top result and count | Scrollable updated ranker |
| --- | --- | --- | --- |
| `sea` | None | Harbor crossing (1) | None |
| `bike` | Careful repair, by meaning | Careful repair (3) | Careful repair |
| `woodland` | One meaning result | Forest paths (1) | Forest paths |
| `volcano` | None | None | None |
| `ocean` | Harbor crossing | Harbor crossing (1) | Harbor crossing |
| `bicycle` | Careful repair | Careful repair (1) | Careful repair |
| `forest walk` | Forest paths, by meaning | Forest paths (6) | Forest paths |
| `train journey` | Railway commute, by meaning | Railway commute (6) | Railway commute |
| `tomato cooking` | Kitchen notebook, by meaning | Kitchen notebook (6) | Kitchen notebook |
| `bike repair` | Careful repair, by meaning | Careful repair (6) | Careful repair |
| `volcanic eruption` | None | Night astronomy (6) | None |

Scrollable applies a minimum score to Apple word embeddings. It also requires a stronger Apple sentence score, or supporting word evidence for a borderline sentence score. The cutoffs were measured on this English corpus. The updated Swift helper agreed with all eleven reference result counts on the exact stored bytes. Ten query outputs were checked for both count and result identity, including the three empty results. On the earlier six truncated notes, the updated helper still matched five of the six observed outputs. It dropped the unrelated Railway commute hit for `bike` and retained Careful repair. The reference model, non-English behavior and large-library recall require separate verification.

After the check, the downloaded reference model was removed, **Use in library search** was restored to off, and the synthetic captures were moved to recoverable Trash. The reference Library showed zero active captures.

### Words and Meaning controls

Build 144 displayed separate **Words** and **Meaning** controls below the search filters once a query returned a meaning-only result. With `bike` it reported one meaning result and zero word matches.

Scrollable now exposes both controls in the Library when meaning search is enabled and produces a meaning-only hit. A capture that matches both modes counts under Words. The counts stay visible while either source is selected. Switching the source retains the query and its existing filters. Editing the query restores both sources. In a downloaded Preview 38 foreground run, `bike` returned one exact hit and one meaning-only hit. Disabling either source kept only the corresponding capture. A native fixture exercises the modes after a cancelled rank request. The Rust fixture covers duplicate IDs, word overlap, filtered counts and pagination. [Library search fixture](../../tests/library_meaning_native_fixture.swift)

### Single-word score follow-up

Apple's English word model gave `bike` and `bicycle` a cosine similarity of 0.3432 in both stored Careful repair notes. The English sentence model gave `bike` a similarity of −0.1472 for the earlier body with the railway fragment and −0.2076 for the complete body. Removing the `<br />` marker from the earlier sample yielded −0.1556. A minimum score on these measured features would eliminate the complete-note match before the earlier hit. Scrollable retains the existing ranker. The earlier reference run and the complete-note run demonstrate different results. Rechecking the exact recovered input in a fresh build-144 index remains open.

## Fresh Build 144 index with the exact recovered bodies

The native CSV preview accepted all six relative `note_path` rows, then import failed all six and left the Library empty. Replacing those paths with loopback `note_url` values imported all six after six HTTP 200 responses. Before indexing, a native backup confirmed all six active captures had null titles and their Markdown matched the fixture SHA-256 digests. The fresh model index reported six captures read at the 0.75 threshold.

| Query | Build 144 | Scrollable native ranker |
| --- | --- | --- |
| ocean | None | None |
| bicycle | Careful repair | Careful repair |
| sea | None | None |
| bike | None | Careful repair |
| woodland | Forest paths | Forest paths |
| volcano | None | None |

The paired result remained five of six. The exact source bytes and missing title were controlled. The six notes went to recoverable Trash, the task-downloaded model was removed, and meaning search returned to Off. The separately observed complete note still admits `bike` in both apps.

### Build 144 threshold sweep

A second fresh index read six active notes from the same hash-checked loopback inputs. The Library reported zero word matches for `bike` at each threshold.

| Threshold | Ordered meaning results |
| --- | --- |
| 0.70 | Careful repair, Harbor crossing |
| 0.72 | Careful repair |
| 0.74 | Careful repair |
| 0.75 | None |

The query was held constant while changing the setting. The product cutoff for the truncated Careful repair note lies between the measured 0.74 and 0.75 settings. The threshold value is an observed control value, and its relation to raw vector scores remains unverified. The threshold returned to 0.75, meaning search returned to Off, the downloaded model was removed and all six synthetic notes moved to recoverable Trash.

### Candidate score comparison across both corpora

The shipped Apple ranker reproduced all eleven complete-note expectations and five of the six truncated-note observations. Both bicycle passages produced the same peak Apple word similarity for `bike` (0.343158). Testing the word-vector centroid and the whole-passage sentence score also favored the truncated note. Contextual scores at the best matching word favored the complete note (0.628466 versus 0.609498), but a cutoff between them removed both measured `woodland` matches. Requiring support from a second distinct word reduced complete-corpus agreement to nine of eleven. The independent public model comparison likewise found no configuration that matched both corpora. The shipped ranking stays in use. [Public model comparison](embeddinggemma-public-replay.md#both-build-144-corpora)

### Single-edit candidate replay after Preview 201

At threshold 0.75, the Scrollable meaning helper checked the exact six-note fixture and three alternatives. Each alternative changed only the bicycle note. One removed the trailing railway fragment, one inserted a space between `broken` and `Railway`, and one removed the `<br />` marker while preserving newlines. All four sets gave the same ordered results. `bike` and `bicycle` found Careful repair, `woodland` found Forest paths, and `volcano` returned no hits.

The installed Build 144 Library showed nine active captures at preflight. The reference session ended before importing variants or rebuilding its index. The earlier six-note Build 144 observation still supplies the paired baseline. The production ranker and acceptance count stay unchanged. The task removed its helper, scratch caches and replay inputs.

### Preview 63 regression coverage

The bundled Preview 62 ranker was replayed on both hash-checked corpora and reproduced 11/11 complete-note results and 5/6 truncated-note results. The Swift fixture now runs both sets and records the extra `bike` match as an open discrepancy. The same fixture verifies keyword fallback, preference filtering, and retrieval of the selected capture through a handoff.

An additional local Apple embedding probe replaced the closest related word with the query in windows of one to five neighboring words on either side. At radius three, similarity to the original context was 0.767 for the complete bicycle note and 0.760 for the truncated note. At radius four, the order inverted. A single cutoff also dropped expected forest results. The ranker stays unchanged.

### Query-relative context probe

The probe used both six-note fixtures and the existing Apple word score gate for all 12 single-word queries. It replaced the strongest matching word with the query in a short passage, scored the original and substituted passages with Apple sentence embeddings, and subtracted the median score of the other five notes. At radius three, the complete and truncated `bike` margins were 0.253 and 0.244. Omitting one background note at a time gave overlapping ranges of 0.234–0.272 and 0.206–0.264. At radius four the truncated note led. At radius two the margins separated, but an admission threshold between them would remove previously matched queries. The production ranker and fixed checkpoint stay unchanged.

### Preview 70 similarity threshold

In Build 144's Experiments pane, the **Similarity threshold** slider clamped to 0.50 and 0.95. Entering 0.754 displayed 0.75. The test restored 0.75. The help text says the setting changes meaning results and preserves exact-word matches. This control was measured with the reference model absent.

Scrollable's native Library and Search by Meaning window use the setting to adjust the existing Apple ranker's cutoff. The displayed default of 0.75 preserves the previous cutoff. The numeric value is a control setting calibrated to Scrollable's scores. The bundled helper replayed both hash-checked corpora. Omitted and explicit default values agreed on every ordered result. At the default, 11/11 complete-note counts and 5/6 truncated-note counts matched Build 144. For every query, the result set at 0.95 was contained in the set at 0.75, and the set at 0.75 was contained in the set at 0.50. The truncated `bike` hit remained at all three candidate settings. The stricter setting also dropped `woodland` in both corpora. The fixed ranking discrepancy stays open.

### Preview 79 isolated replay

The Preview 79 meaning helper source, built with its fixture cache path, replayed all 17 queries with both corpora's body hashes verified. All candidate hit identities matched the stored expectations. Counts agreed with the recorded Build 144 runs for 11/11 complete-note queries and 5/6 truncated-note queries. For `bike`, the truncated Careful repair note remained a candidate hit and Build 144's recorded result was empty. CleanOS verified removal of the fixture caches and helper build.

### Preview 85 replay

The current helper source reproduced the same ordered Scrollable hits after all 12 bodies passed SHA-256 verification. The complete corpus still matches all 11 recorded counts. The truncated corpus still matches five of six, with a single additional `bike` result. Prior score comparisons found that a common cutoff also removes expected hits. The ranker stays in use pending evidence for a broader fix.

## Combined CLI and MCP meaning in Preview 101

The current vault's **Settings → MCP → Advanced → Allow CLI and MCP search by meaning** enables local ranking in CLI Search, CLI Find, and MCP Find. The default remains words. The request can select words only. With relevance ordering, exact-word matches retain priority and semantic-only matches follow in rank order. The response identifies each result's source and counts semantic-only results across pages. The existing dedicated MCP meaning tool is still available under the same setting. Native Library meaning retains its own opt-in.

The tests verify that a capture admitted by both paths appears once as a word hit, equivalent filters apply to both paths, Trash stays out of active searches, and cursor pagination rejects a changed ordered result. Older cursors without an ordered-result checksum stay lexical. The ranker streams the filtered captures within one SQLite snapshot. This avoids skipping a capture if an earlier row changes while the helper reads. The helper can report ready for an empty selection if the model is available. Named and explicit color constraints use color matching.

Both hash-checked reference corpora were copied to disposable Scrollable vaults. The QA setup cleared synthetic placeholder titles in those copies and rebuilt the lexical index to reproduce the missing title fields in the reference. Production Apple ranking code ran with its feature cache redirected to scratch. All three Scrollable search interfaces agreed on 17 ordered results and their word/meaning labels. The complete corpus matched all 11 recorded Build 144 counts. The earlier six-note corpus matched five of six. It still returns Careful repair for `bike`, where Build 144 returned nothing. These are comparisons to recorded native Build 144 observations. The enabled Build 144 CLI and MCP response schemas remain unverified.

### Separating formatting from a second subject

The single-word Apple path scores the best matching word in any indexed passage. Both versions of Careful repair retain the standalone term `bicycle`, so both get the same score for `bike`. The recovered body also introduces formatting changes, removes part of the bicycle sentence, and appends a railway paragraph. An experiment can vary formatting and a second subject independently across several topics while keeping first-line headings and query terms fixed. Replay the four variants per topic in both apps at 0.74 and 0.75, with exact and unrelated controls. Require a pattern on held-out topics before changing the cutoff or adding a context score.

### Preview 228 corpus replay

The current Swift meaning helper ran with its feature cache isolated to scratch. All 12 fixture bodies passed SHA-256 verification. The helper reproduced the stored Scrollable hit identities for all 17 queries. It matched 11/11 Build 144 counts on the complete notes and 5/6 on the recovered notes. The single difference remains the extra Careful repair result for bike on the recovered notes. This compares against the recorded Build 144 results. No scoring change was made.

### Preview 244 synonym controls

Three sets of synthetic notes varied Markdown formatting and a second subject independently. Each heading and sentence stayed constant within its set. The four variants were plain, a break inserted between the two sentence fragments, an unrelated paragraph appended, and both edits. The inserted break was `\n\n<br />\n\n`. The appended paragraph was `A gardener waters basil and mint in a clay pot.` Each note had an empty title, a blank line after the heading, and a trailing newline.

| Heading | Synonym / literal term | Sentence fragments | Apple word cosine |
| --- | --- | --- | ---: |
| Reading nook | `sofa` / `couch` | A wool blanket covers the couch / beside the window. | 0.4361 |
| Street repair | `automobile` / `car` | A mechanic checks the car / before the morning drive. | 0.1266 |
| Archive print | `photograph` / `picture` | A curator mounts the picture / on a sheet of grey board. | 0.1214 |

The packaged helper admitted all four variants for each synonym and literal at 0.74 and 0.75. `quasar` returned zero at both settings. With the same 12 bodies in a disposable Scrollable vault, CLI Find, CLI Search and MCP Find agreed on all four ordered comparisons at the default threshold. The three synonyms each returned four meaning hits and `quasar` returned zero. The packaged helper also reproduced all 17 earlier Scrollable result lists after verifying the saved body hashes. The agreement with Build 144 remains 11/11 complete-note queries and 5/6 recovered-note queries.

Installed Build 144 opened through Launch Services. The File menu exposed **Open Vault in Finder** and **Open Local State in Finder**. The **Vault** item was disabled and had no submenu in Accessibility. The public helper's version, disposable vault stats, index status, and query probes each exceeded a nine-second timeout. The publisher's guide describes an app-selected vault location. This run did not import notes into the existing GUI library or change search settings. The new controls establish Scrollable's behavior. Testing a paired rule still requires the same bodies in an isolated, indexed Build 144 GUI library. [Resurf vault guide](https://resurf.so/guides/vault)

### Glued-heading controls in Preview 266

Three synthetic topics used `bike`/`bicycle`, `sofa`/`couch`, and `photograph`/`picture`. Each topic had four empty-title bodies with the same heading and its literal term. The bodies used a complete sentence, a shortened sentence ending in `<br />`, a complete sentence with an unrelated railway paragraph, or the same railway heading glued directly to the end of the sentence before `<br />` and the unrelated paragraph. The shortened reading and printing controls retained the full sentence because those sentences contained no conjunction.

The heading and sentence pairs were “Careful repair” with “The mechanic replaces the bicycle chain and checks the brakes.”, “Reading nook” with “A wool blanket covers the couch beside the window.”, and “Archive print” with “A curator mounts the picture on a sheet of grey board.” The unrelated text used “Railway timetable” and “The commuter compares the morning train times and looks for an express service.”

The isolated Swift ranker ran 14 queries across thresholds 0.74 and 0.75. Each synonym and each literal returned its four topic variants in the same order at both thresholds. `quasar` returned none. In a separate disposable Build 144 vault, the public helper returned an exact lexical hit and `meaning.status: not_ready` before and after a public index rebuild. The control bodies were not imported into the active reference GUI library. These results verify the candidate's response to the formatting and topic changes and leave the observed Build 144 difference unresolved.

### Late passages in saved content and personal notes in Preview 324

The packaged Preview 323 missed a bicycle paragraph placed after character 3,840 in an image's personal rationale and a standalone note. Preview 324 samples later passages from both fields. It reuses the Rust sampler that caps each long field at 24 windows of 480 characters within the first 2 MiB. The Swift ranker also considers short paragraphs inside those windows for long saved bodies and personal notes. Text between distant sampled windows can still be missed.

The downloaded Preview 324 returned both captures for `bike` and `bike repair` in the Library search backend, CLI Find and MCP Find. The stable Space ID excluded a matching image in another Space. The Library backend and MCP correctly separated Like and Dislike. The unrelated capture and the words-only query returned no false hits. Replacing the liked image's late bicycle paragraph with an observatory paragraph removed its bicycle match and made it searchable by the new text. The native fixture exercised late image rationale retrieval with both queries.

The 12 saved Markdown bodies matched their recorded hashes. The shipped helper matched 11/11 complete-corpus counts and 5/6 recovered-corpus counts against the recorded Build 144 runs. The recovered `bike` query remained the only difference. A new disposable Build 144 CLI vault found the late literal `bicycle` after index rebuild. It reported meaning search as unavailable, leaving the late synonym comparison open.
