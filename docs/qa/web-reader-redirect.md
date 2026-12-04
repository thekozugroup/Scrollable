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

Only the named QA link was returned to recoverable Trash. Inbox returned to zero. The owned server stopped and its port had no listener at verification. No permission settings or unrelated captures were changed.
