# Redirected web capture and offline reader QA

## Build 144 reference

The [reader guide](https://resurf.so/guides/reader) describes live web first and an Extract reader action when no reader copy exists. The [CLI guide](https://resurf.so/guides/command-line) describes the public command surface. The mounted build 144 helper exposes `link <http(s) URL>` with enrichment and `read <resurf://open/...>` for retrieval.

The reference CLI ran non-interactively against only a copied synthetic vault and a synthetic HTTP server bound to 127.0.0.1. It followed /start to /article, extracted the title “Redirected fixture,” and kept /start as the capture's source URL. After server shutdown, `read` returned the saved title and source and reported that no textual context was available locally. This checks the public CLI and leaves the foreground Extract reader action untested.

## Scrollable verification

- The static extraction API and a nonactivating, windowless WebKit harness independently followed /start to /article. Both obtained the redirected title. Extraction kept the requested URL in the save fields and returned the final URL separately.
- The fixture sent the production extraction fields to the public Scrollable RPC `save` operation in a fresh synthetic vault. With the fixture server stopped, a separate process found the record by a body term and read it through RPC. It verified the saved paragraph, title, and original source URL. A fresh network fetch failed as expected.
- The fixture rejected file, cross-origin and credential-bearing redirects, a redirect loop, and a text attachment. The reader rejected local-file navigation and offered explicit browser opening for clicked external HTTP(S) links. The HTTP log recorded the same-origin resource request and no request to the different-host probe. WebKit used a nonpersistent data store and page scripts stayed disabled.

The live surface confines loads to the requested origin, with a same-host upgrade from ordinary HTTP to standard HTTPS. Content capture accepts an explicit HTTP(S) source, including loopback, and applies the same redirect restriction. The WebKit fixture verifies observed request behavior for the two local hostnames. This origin rule does not classify IP ranges or pin DNS. The offline test verifies stored extracted text, with no dependency on a WebKit cache or a saved copy of the full website.

The reusable fixture sources are `tests/web_reader_server.py` and `tests/web_reader_fixtures.swift`. The Swift fixture links the production extraction and WebKit surface. Run its `live` mode with the server up, stop the server, then run `offline` with the same source URL and vault. Both modes take the source URL, helper executable path, and vault path after the mode argument.

## Native reader and offline storage

The native draft fixture saved a personal note and an extracted article with separate source and final URLs. After the server stopped, another process could still read both URLs, the article and the unchanged note. An offscreen host instantiated the production SwiftUI view, but its accessibility tree did not expose the switch to activate. A foreground test of that switch and confirmation of a successful offline reopen in the original remain open.

## Build 144 foreground reader and offline reopen

On 3 December 2026, the task-owned loopback server served `/start` as a redirect to `/article`. The named synthetic `QA Redirect Reader` capture was restored from Trash using the reference UI. Its live preview displayed the redirected `/article` URL and the synthetic article, including “The offline paragraph survives shutdown.” Opening the capture and selecting Reader displayed the article text while the server was running. The server log confirmed requests to `/start` and `/article`.

The task-owned server was stopped. After leaving the reader and reopening the same capture, the live page area was empty; selecting Reader again displayed the heading and the synthetic paragraphs, including the same offline sentence. This establishes a successful offline reopen in the running app after the reader was opened online. It does not establish behavior after quitting the app, clearing caches, or extracting for the first time offline; the restored capture could have contained previously saved reader data.

## Default destination for saved links

Preview 129 adds **Settings → General → Links → Open links in**. The default Reader opens a saved link inside Scrollable. Browser opens ordinary Library link activations in the Mac's default browser. Peek, explicit Open in Reader, and Open Beside still use the app's reader. [Resurf reader guide](https://resurf.so/guides/reader)

The foreground fixture opened a loopback link in the default Reader, selected Browser, then used Space to reopen the link in Peek. Clicking a second saved link opened its exact loopback URL in Chrome and recorded a Library open. Clicking a note still opened its text in Scrollable. The fixture rejects browser dispatch for non-links, non-web URLs, and web URLs with credentials.

Build 144 showed Resurf and Browser under General → Links, with Resurf selected. Its settings also described Command–Return and O as explicit browser shortcuts. The reference settings were left as found. A paired link activation and the explicit browser shortcuts remain open.

### Explicit browser shortcuts in Preview 130

With Reader configured as the default, Command–Return and O each opened the selected link in the Mac's default browser. Two separate saved links reached their exact loopback URLs in Chrome. The vault recorded an open for each. With two selected captures or with a note selected, neither key triggered another request or changed the open timestamps. With Library search focused, O entered text. General → Links now lists both keys.

The comparison uses the shortcut labels observed in Build 144 Settings. Live dispatch through a populated Build 144 Library remains open.

Only the named QA link was returned to recoverable Trash. Inbox returned to zero. The owned server stopped and its port had no listener at verification. No permission settings or unrelated captures were changed.

## Link cover workflow

In Build 144, the inspector’s Change cover menu offered **Upload image**, **Use default**, **Refresh cover**, and **Take screenshot** for a synthetic public GNU link. After taking a screenshot it offered **Website screenshot** and **Retake screenshot**. The link was moved to recoverable Trash and the active reference Library returned to zero. The configured default was Page image. [Publisher appearance guide](https://resurf.so/guides/appearance)

Scrollable stores a page image, custom image, and website screenshot as separate managed PNGs. The chosen cover appears in Library cards and the inspector. The same controls are accessible from the card menu. Without a per-link choice, the custom image takes precedence, followed by the configured default and the other saved generated cover. Link title visibility follows the layout in Automatic mode. New native link captures look for a page image after saving. Existing links can be refreshed. A configured screenshot default also attempts a screenshot for new captures.

The native fixture followed a same-origin redirect, read a 24 × 16 page image, checked a green pixel in the WebKit screenshot, and stored the page image without creating an original attachment. It verified offline readback of the same link. Screenshot rendering uses the reader's nonpersistent WebKit surface with scripts disabled. Page images use HTTP(S) metadata on the same origin, with the reader's same-host HTTPS upgrade rule. Cross-origin artwork, script-rendered covers, and link covers in native Resurf backup imports remain open.

The packaged foreground run saved the fixture through the Link editor. The Page image choice appeared automatically, and Take screenshot produced a selectable Website screenshot. Rust readback confirmed both slots, the explicit screenshot choice, and an empty original-file field. A custom PNG was added through the native app's local storage helper. The file picker did not expose an actionable window to automation, so custom upload through the picker remains open.

## Native backup cover import

Build 144 saved a PNG page image for a loopback link and accepted a synthetic custom PNG through its picker. The link kept its `screenshot` cover source and all three artwork files when custom artwork was reapplied. The visible card showed the custom image. **Use default** restored the upload action and removed the custom cover action. Those actions now match Scrollable's priority and reset behavior.

Two exported Build 144 link records contained five PNGs. Preview 43 rejected both records. The new importer previewed and imported both, preserved Trash state and the screenshot source, and skipped both on repeat import. The import left the original-file field empty. MCP Get and Read returned the five file roles and exact original byte streams. Reported MIME, sizes, supplied filenames and dimensions agreed with the reference data. The two genuine fixtures also passed the opt-in Rust tests. Other image formats and cover source values still need direct evidence.

In packaged Preview 44, the custom upload opened an actionable native sheet. The synthetic PNG was selected and saved through the sheet. The menu switched to **Replace image** and offered **Remove custom cover**. **Use default** removed those actions and restored **Upload image**.

## Cross-origin artwork and script fixture

One loopback page referenced its `og:image` on a second port. Its script changed the page background and requested an execution marker. Build 144 fetched the external image and offered **Page image**. Its page renderer requested the marker. **Take screenshot** reported an empty screenshot, so this test did not establish how Build 144's saved screenshots handle script changes.

Packaged Preview 45 saved the same page and offered a **Website screenshot** after capture. Rust readback confirmed the screenshot attachment and no page-image attachment. Neither the second-origin image nor the script execution marker was requested during the candidate test. The reference link went back to recoverable Trash, the candidate vault was discarded, and both listeners stopped.

Preview 46 adds a review step to **Refresh cover** when a page declares an image on a different origin. The prompt displays the image scheme, host and port. Cancel caused no request to the image route. Approving the displayed loopback origin returned a 24 × 16 image, made **Page image** available in the inspector, and saved it as `link_cover_page`. The native fixture also checked same-origin automatic eligibility, file URL rejection, redirect rules, and offline reader and screenshot behavior. Build 144 fetched the external image automatically. Script-rendered screenshot parity remains open.

Preview 55 adds **Download covers from other websites** in Appearance → Link previews. The option starts off. When enabled, saving a new link can fetch its declared page image from a second origin. The image request uses the existing bounded session and image validation. The production native draft fixture made one request with the option on, saved a 24 × 16 page image in the Rust vault, and made zero image requests with the option off. The controlled loopback run also recovered the saved article after the server stopped. Build 144 had fetched its cross-origin image with no additional opt-in in the paired comparison above.

## Link-cover defaults in Preview 145

The native link draft now loads a page's declared image from another website by default, matching the recorded Build 144 save. The setting also applies to Refresh cover. With it off, Refresh cover asks before requesting an external image. The loopback fixture observed exactly one cross-origin cover request with no saved preference, one with the setting enabled and zero with it disabled. Both downloaded covers were saved as 24 × 16 page images. Same-origin redirects, duplicate-link reuse and offline reader recovery also passed.

In the downloaded app, opening Change cover and choosing Refresh cover triggered one image request and stored the page cover with the default. With downloads off, the same menu showed Load Image and Cancel. Cancel left the server log with zero cover image requests.
