# Provider settings comparison

Status: **not passed**. The acceptance check requires configuring all five providers in both apps. This session inspected available controls without entering credentials or sending requests.

| Observation | Resurf 2.16.0 (144) | Scrollable packaged app |
| --- | --- | --- |
| Choices | Five separate entries: OpenAI, Claude, Gemini, OpenRouter, Ollama. Claude is described as using an Anthropic API key. | Provider menu: OpenAI, Anthropic, Gemini, OpenRouter, Ollama. OpenAI was selected in the observed state; this does not establish a clean-install default. |
| Cloud setup | Each entry has Connect. The OpenAI sheet has an API key field and says Connect sends one test request. Other cloud connection sheets were not inspected. | The OpenAI selection shows Model ID, API key, Save Key and Remove Saved Key. The key field was empty and Save Key disabled. |
| Local setup | Ollama's Connect sheet says it connects to localhost:11434. No connection was attempted. | Source describes a downloaded model and local Ollama on port 11434; this selection was not exercised in this session. |
| Storage | The panel says keys stay in Keychain. | The panel says keys are stored in macOS Keychain. |

No API keys were entered, read, saved, removed or overridden. No provider was configured or tested, and no selection persistence or clean-profile default was verified. The existing [local provider comparison](local-provider.md) documents a separate synthetic Ollama exercise; it does not establish this five-provider acceptance check.

Both task-launched apps were closed. No screen-recording settings were changed.

## Connection sheets on one Mac

Opened and canceled all five native connection sheets in each app. The four hosted forms disabled Connect with an empty key in both. Build 144 asked for a key only. Scrollable also exposes a model ID and its saved-key removal action in those forms. Build 144's Ollama form exposed Connect immediately and identified localhost:11434. Scrollable exposed a local model field and offered Connect with the previously configured model in this session. Neither app sent a request during this check. No key was entered, removed or read. Live configuration of all five providers remains open.

## API-key-first sheets in Preview 207

Build 144 presented the same 400-point-wide sheet for each hosted provider. The empty secure field took focus on open, with a reveal button, Close, Cancel and a disabled Connect action. Scrollable uses the same width, places the secure input first and includes the reveal and dismissal controls. Its model and key-removal disclosure starts collapsed when a valid model ID is already configured. It opens automatically when a model is required. Ollama retains its explicit local model field. The disclosure, modal height and underlying Settings layout still differ from Build 144. macOS may show a Passwords suggestion for Scrollable's native secure field.

Native tests opened and canceled all five connection sheets, checked empty-key focus and Connect availability on all four hosted providers, toggled reveal and hide, and opened the disclosure with a prefilled model. The request fixtures passed for all five providers. The connection sheet now captures the verified model at submission and persists that value on success. No API keys were entered, removed or sent in the paired screen check. Live configuration remains open.

## Settings sidebar and Providers list in Preview 208

Build 144's Settings window measured 660 × 660 points with a 200-point sidebar. Scrollable uses a 660 × 660-point content area and the same sidebar width, with grouped navigation, a capsule search field, and a selected-row Accessibility trait. macOS displayed Scrollable's Settings title bar and measured its outer window at 660 × 692 points in both appearances. The Providers pane presents five rows in one grouped card. Each Connect action names its provider to Accessibility. Scrollable keeps its active-provider and model controls in a disclosure beneath the list. Icon artwork, row position and window chrome still differ.

In light and dark appearance, the native check filtered Settings by typing into Search, verified selected tabs and headings in all twelve exposed panes, and opened and canceled each provider sheet. It opened the active-model disclosure without changing its value. Paid-account settings were outside the comparison. Live credentials and full visual verification across all panes remain open.

## Settings window and Appearance in Preview 209

The Settings window measures 660 × 660 points, matching Build 144. Both place the traffic lights over the sidebar, and the content starts at the top of the window. Scrollable presents Theme and Default layout as rows of icon buttons with visible and Accessibility selection states. The application menu and Command–comma open the same window. Connect AI Agents opens MCP in that window, and Command–W closes it. The OpenAI connection sheet opened and dismissed with Escape.

The light Appearance comparison still shows different section spacing, surfaces and icon artwork. Build 144 shows Dock icon and Space icons controls above Library layout. Scrollable still needs those controls, and uses different slider and list-density treatments. The reference Account row was excluded. Private QA retains the window crops.

## Dock and Space icons in Preview 210

Build 144 showed colored folders in Folders mode and neutral symbols in Symbols mode. Its default Spaces used a folder glyph in both modes. Smart Space icons stayed unchanged. The prior preference was restored after the comparison.

Scrollable adds both control rows above Library layout. Dock colors derive from the bundled Scrollable logo and apply to the running app. Space icon style applies in the sidebar, Spaces directory and Space filter. Folders uses the folder and the Space tint. Symbols uses the saved supported symbol and a neutral tint, with a folder fallback. No Space record is rewritten when the display mode changes. The quit-state Dock icon uses the bundled image. Slider and list-density comparisons remain open.

The native check selected all three Dock colors and both Space modes and relaunched with Black and Symbols selected. The sidebar changed a synthetic Star Space from a blue folder to a neutral star. Its saved icon metadata stayed `star`. An AppKit fixture observed three distinct icon images and restoration of the original Dock image. The light screenshots still show different group spacing, background surfaces, and layout glyphs. Private QA retains those screenshots.

## Appearance layout and card controls in Preview 211

The Appearance pane uses selectable tiles for List density, link cover, link title, video hover, and the capture opening gesture. The default-layout action shows how many views have their own layout. Card size and Spacing use the same filled control as the Library Display panel, widened to the 144-point track measured in Build 144.

In both apps, Accessibility increased Card size from 100% to 116% and Spacing from 32 to 36 points. Decrement restored both initial settings. Scrollable verified selected states for both density, cover, video and opening choices, and for Always and Automatic link titles. The Build 144 Link previews card also offers Always show reader controls. That setting's behavior is still open. Scrollable retains its external cover image setting and disclosure.

A follow-up created a link in a disposable Build 144 vault through its CLI. The public Open command acknowledged its URI and activated Resurf, but the Accessibility tree in the running app did not expose the synthetic link title. This did not establish reader control behavior. The disposable vault, local fixture server, and helper scripts were removed.

## Build 144 and Preview 212 Settings pane sweep

The foreground comparison opened and confirmed the selected sidebar entry in all twelve included panes. Each window measured 660 × 660 points. The sweep records the initial light appearance of General, Appearance, Capture, Shortcuts, Voice, AI, Providers, MCP, Experiments, Sync, Backup, and Data. It excludes the Account pane. The retained crops compare the pane content, and private fixture paths and settings values may differ.

| Pane | Visible differences to resolve |
| --- | --- |
| General | App visibility modes, menu bar Inbox count, link destination tiles and separate social capture section |
| Appearance | Card surfaces, section spacing, icons and reader control behavior |
| Capture | Copy Hint row geometry and browser extension controls |
| Shortcuts | Grouped Navigation, Toolbar and global shortcut cards, plus shortcut editing |
| Voice | Transcription mode tiles, language selection, and model management |
| AI | Main feature switch, selected model, and reprocessing controls |
| Providers and MCP | Provider artwork, connection states and the native handoff path |
| Experiments | Controls and status for the local model |
| Sync | This Mac and iCloud mode tiles and status row |
| Backup | Manual action, last backup and automatic switch in one grouped card |
| Data | Transfer action rows and reset actions |

The Shortcuts follow-up opened the editor from Library's Command–1 control. Build 144 displayed **Press shortcut**, validation feedback, and a reset action. Escape dismissed the editor without a new chord.

## Link reader controls in Preview 213

Settings → Appearance → Link previews includes **Always show reader controls**. With it off, Scrollable hides its typography and original-page actions during downward scrolling. It reveals them on upward scrolling, at the article's beginning or end, or when the pointer approaches an edge of the article viewport. With the toggle on, both actions stay visible.

The universal build's native check exercised the same long synthetic article with the toggle off and on. It verified hiding on downward scroll, reveal on upward scroll and at the end, and persistent visibility after toggling on in Settings. A development build exposed the controls when the pointer approached the edge, but the packaged synthetic pointer event did not consistently reproduce it. The reference Appearance pane exposes the same setting. The pointer check, exact reference action set, and paired live article interaction remain open.

## Backup Settings in Preview 214

The Backup pane now presents the manual backup action, last backup time, and Automatic backups switch together. Its schedule controls appear when automatic backups are on. Opening an existing backup remains a separate action. Manual backups reuse the established vault backup operation and check that the library still matches after the save panel closes.

The native check canceled the first save panel and verified that it wrote no file. It accepted the second save into a disposable folder, verified the new SQLite database with `PRAGMA quick_check`, and saw the last backup label update. Automatic scheduling and the reference's backup format are covered separately. The full enabled-state screen comparison remains open.

## Shortcuts Settings in Preview 215

Build 144 and Scrollable show 23 shortcuts under Navigation, Toolbar, Panels and layout, and Global capture. The light comparison used the same 660 × 660-point Settings window. Scrollable matches the 150 × 32-point chord controls and approximately 56-point rows. The popover uses the same placement and shows the current chord, validation and Clear. Focus outline, colors and sidebar spacing still differ.

Session keyboard events in both apps changed Library from Command–1 to Control–Option–Command–9. Both rejected Command–2 as **Already used by Inbox**, dismissed with Escape, and cleared the existing chord. The reference's Library shortcut was restored afterward. Scrollable also reopened with the changed chord, restored its app defaults with Reset, identified an assigned global chord in the recorder, and opened a new Note draft from Finder with a newly assigned global shortcut. The fixture verifies saved and cleared values, reserved commands and reset conflict handling. Layout switching, Copy Hint re-recording with the current chord, and the other optional global capture routes need live checks.

### Recording outline in Preview 275

The shortcut button displays the outline while its recorder is open. In a paired light Settings crop at 2×, the central horizontal border spans matched the retained Build 144 footprint. The upper border was two pixels lower and the lower border aligned. The blue border was absent before opening and after Escape. The foreground test confirmed that Escape dismissed the recorder and preserved Command–1. Dark appearance and exact popover colors remain open. The private paired crop has SHA-256 `0220af941873098f82751fd58238a02942fe538ac737fb2dff8fedbcad5d87d6`.

## General Settings in Preview 216

Build 144 and Scrollable expose Dock, Menu bar, and Background choices. With Settings open, both showed a Dock and menu bar item in Dock and Menu bar modes, and neither item in Background. After all windows closed, Build 144 retained both items in Dock mode. Both apps hid the Dock icon and kept the menu bar item in Menu bar mode. Scrollable's native test displayed a count of one in the menu bar, hid it with Show Inbox count, then restored it. The Settings and MCP fixture verified the mode-to-activation-policy mapping, General navigation, and eight tools from the packaged helper.

Scrollable groups the link destination tiles and social link policy into separate sections and exposes the local Inbox count in General. The exact tiles and surfaces, the live Dock badge, background reopening, sound control, and automatic update control remain open. Check now opens Scrollable's existing update window.
