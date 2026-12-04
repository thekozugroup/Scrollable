# Local AI provider comparison

A temporary Ollama 0.40.19 server on the same Mac ran the installed smollm2:360m model. Its HTTP listener was restricted to loopback. The fixtures contained synthetic material.

In Resurf 2.16.0 (144), Providers showed Ollama connected. In AI settings, selecting the custom model and confirming Reprocess with the two known library items produced two successful chat completions. The reference displayed “Reprocessing 2 captures”. Its Assistant separately displayed a setup prompt, even though the AI actions model was connected. This check covers AI actions, not Assistant configuration.

In the packaged Scrollable preview, the Assistant searched for the synthetic backup note. Review Request displayed its title, its full one-line excerpt, the question, and the loopback destination. Send to Ollama returned an answer with the note and a source reference. A separate native provider test also received a nonempty answer naming the supplied reference.

Cloud provider credentials, model quality, and independent acceptance of suggested edits remain open.

## Failure and retry

With one known note active, the local Ollama server was stopped. Resurf reported that it was reprocessing one capture. The opened note retained its title and full original text. Scrollable returned “Couldn’t get an answer from Ollama.” Its question stayed in the composer. Once the server restarted, the same note and excerpt appeared in the review sheet. Both retries completed with HTTP 200 on loopback, and Scrollable displayed its answer with the note citation. Resurf showed no explicit per-capture outage message in the observed settings window. Its separate model compatibility check had also surfaced a failed verification against this small model.

## Synthetic suggestion review and acceptance

A task-only service bound to 127.0.0.1:11434 returned fixed responses without running inference. Build 144 used `GET /v1/models` and `POST /v1/chat/completions`, including a JSON compatibility probe that asked for `{"ok":true}`. Its subsequent request contained the synthetic note. Scrollable used `GET /api/tags` and `POST /api/chat` with streaming disabled. [Ollama compatibility endpoints](https://docs.ollama.com/api/openai-compatibility)

Build 144 exposed separate **AI title**, **AI tags**, and **AI Space** actions with **Runs on** and **Suggest** summaries. The title editor showed **Waits for you to keep it**, **Try it** for a dry run, **Cancel**, and **Save**. After normal processing, Library already displayed the fixture title. Info displayed **Title from AI** and the fixture tag, with no Space assigned. No equivalent per-capture subset confirmation was verified. The editor was canceled and the sole synthetic capture moved to recoverable Trash. The fixture provider was disconnected, the model cleared, and AI features restored to the On state observed before selecting the model.

In signed Scrollable, the request review showed the loopback destination, note excerpt, and available Space. All four suggestion checkboxes started unchecked. Selecting title and canceling kept the original title. Three fresh requests applied tags only, Space only, and title only. The native UI retained the original title after the tag and Space edits. A read-only vault query and helper read confirmed the final title **QA Proposed Juniper**, tag **qa-juniper**, and **QA Suggestion Space** membership. The original body remained **Synthetic copper lantern test.** This covers review and application with simulated suggestions. The paired acceptance check remains open.

## Empty Library control

Build 144 exposes **AI actions** with no capture selected. It opened a short setup panel, and **Set up AI** took the user to Settings → AI. Scrollable now keeps **AI Actions** available with an empty Library and opens AI settings directly. With an active capture selected it still opens the existing request-review sheet. The reference intermediary panel is an open screen difference. No provider was selected and no data was submitted during the reference check.

A foreground run of the development app used an empty disposable vault. Clicking the toolbar button opened Settings → AI. Both the Assistant and Capture AI Actions switches appeared off. The test left both switches off and submitted no request.

Preview 45 adds a dismissible setup panel in front of Settings. The packaged app opened the panel with no capture selected. **Set Up AI** reached the AI pane, and selecting a capture opened its existing Capture AI Actions sheet. No provider was configured or called. On this repeat, Build 144 opened its setup panel. Its setup button opened the Settings window on the previously selected Appearance pane, where AI remained available in the sidebar. Independent application of suggestions in Build 144 remains open.

## Build 144 title adoption

With the loopback fixture connected, Build 144 used the suggested **QA AI 46 Juniper** for an untitled synthetic note before any click. Its inspector marked the title as AI-generated and showed `qa-46-juniper` under Tags without a `#`. Opening title editing and pressing Return removed the AI marker. Reopening the note showed an explicit heading with the adopted title and the unchanged sentence **Synthetic juniper copper lantern.** The keyword remained visible and no Space was assigned. The action editors showed separate AI Tags and AI Space suggestions. This run established title adoption and preserved body text. It did not exercise conversion of the keyword to a tag or acceptance of a suggested Space. The publisher's guide describes those as separate actions. [AI suggestions guide](https://resurf.so/guides/ai-suggestions)

The fixture recorded the compatibility probe and one synthetic capture request. The note went back to recoverable Trash, the local provider was disconnected, and the original AI features switch was restored to On. No external provider was contacted.

## Preview 47 saved review

The native app sent one synthetic note to a loopback Ollama fixture. The saved review reopened with all three choices unchecked. Three separate applications accepted tags, Space, and title in that order. After tags and Space, the Library still displayed the original title. After adopting the title, the inspector and Rust readback showed the same original body, the expected tag, and the expected Space. The summary appeared separately in the review. The provider log contained a single completion request.

Pending suggestions are private to the local vault and restorable backups. Accepting a field uses the normal capture update and replica path. Rust tests covered stale capture and review conflicts, missing Spaces, and rejection of attempts to apply the summary to the body. The reference automatically presents some AI results and offers per-action configuration. The complete Build 144 keyword and Space acceptance sequence remains open.

## Preview 48 suggestions on save

The native fixture saved three synthetic notes. The first saved before opt-in. The second saved after the user enabled **Suggest as you capture** for the loopback Ollama model. The third saved after changing the active model without granting approval again. The server recorded exactly one completion request for the second note. Its saved title, body, and tags stayed unchanged. The title, keyword, and summary were visible in **AI Actions** without pressing Send there.

The store claimed one automatic attempt per capture across concurrent helpers and restarts. Manual review remains available if the automatic request fails. The migration from Preview 47 preserved an existing suggestion and recorded that the capture already had a review. Runtime comparisons here cover notes. Automatic action rules, the reference's inline presentation and automatic behavior on other capture types remain open.

## Build 144 keyword acceptance

Build 144 displayed `qa-alder` under Tags on the synthetic note before it was filed or given a user title. Direct activation of the keyword left the inspector unchanged. In **Add tags**, typing the exact keyword offered **Create tag “qa-alder”**. Activating that action produced `#qa-alder`, raised the tag count, and left **Title from AI** visible. The Space picker said **No spaces**. The loopback completion exposed only an existing Smart Space in the allowed candidates, so this run did not exercise applying an AI-suggested ordinary Space. Both synthetic captures went to recoverable Trash, the Ollama model was disconnected, and the AI switch was restored.

## Preview 49 inline review

The native inspector opened a stored synthetic review without a provider call. Clicking `qa-alder` created only that tag and left `qa-poster` pending. Clicking the suggested Space raised its capture count to one and left the original title and remaining keyword visible. Clicking the proposed title updated the card. Vault readback confirmed the exact original body and separate stored summary. The store rejected an unoffered keyword. The explicit tag-picker route in Build 144 and Scrollable's inline action differ in presentation. The assistant review sheet remains available.

## Build 144 Space, keyword and title acceptance

With an ordinary synthetic Space present, the loopback Ollama fixture received one compatibility probe and one request for the synthetic note. Build 144 passed the Space ID and name as an eligible candidate. The fixture returned that ID, a title and two keywords. The saved draft opened with a suggested Space chip, the AI title marker and both unconverted keywords.

Clicking the chip increased the Space count to one and left the AI title and both keywords pending. In **Add tags**, creating the suggested tag converted only that keyword. The second keyword and the AI title stayed pending. Editing the title and pressing Return removed the AI marker. Build 144 inserted the title as a heading and preserved the original paragraph. Preview 49 performed all three independent actions and stores the accepted title apart from the Markdown body.

The synthetic note was moved to recoverable Trash. Its test Space and tag remain in the reference library for the recorded comparison. The fixture model was disconnected, AI features returned to On with no selected model, and the loopback server and its scratch directory were removed.

## Two independent Space suggestions

Build 144 passed both synthetic ordinary Spaces to the loopback provider. The provider proposed both for a single synthetic note. Choosing Saffron filed it into that Space and left Indigo available as a suggestion. Choosing Indigo added the second membership. The AI title and unconverted keyword stayed visible. The Ollama fixture was disconnected, the initial AI switch was restored, and both synthetic notes from the session went to recoverable Trash. The two empty fixture Spaces remain in the reference library.

Scrollable accepts up to two allowed Space names. The inspector applies one at a time. The review sheet lets you select either or both. Rust validates selected names at application time and rejects stale or missing destinations before modifying the capture. Existing one-Space reviews remain readable.

Packaged Preview 53 connected to the same loopback fixture and requested suggestions for a single synthetic note. Both Space checkboxes started off. Applying Saffron from the sheet gave that Space one capture and left Indigo in the inspector. Applying Indigo there gave both Spaces one capture. A fresh Rust read confirmed the unchanged title and original paragraph, two memberships, and the title, keyword and summary still in review. A one-Space review saved by the actual Preview 52 helper reopened and applied in Preview 53. Preview 52 rejects a two-Space pending review while that review contains both suggestions. Accept one or discard the pending review in Preview 53 before reopening it with the earlier build.
