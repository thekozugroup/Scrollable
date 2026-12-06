# Safari host availability

Browser extensions are deferred as of Preview 313. The comparisons below describe earlier builds. Direct native capture and file import remain available.

## Browser capture in Preview 311

The Chromium popup saves ordinary link drafts, including social post URLs. Context menus still pass pages, links, selected text, and image URLs to Scrollable. The Chromium fixture verifies the draft URL and note text. The Safari and Chrome menu fixture checks routing, and the native media fixture verifies that saving a social permalink creates one link capture. The earlier social-photo extraction comparisons below describe previous previews.

## Capture extension controls in Preview 259

Build 144 showed a Chrome switch and Safari button in Capture settings. The reference switch moved from On to Off and back without changing Safari. Scrollable exposes those controls in the same pane. The Chrome switch controls drafts and social reviews from the updated Chromium extension's app links. The Safari action opens the existing extension-preferences flow and provides instructions if Safari cannot open it. Previously loaded unpacked copies need to be reloaded. Generic app links and Safari's own native and fallback routes continue to work independently. The app-link path identifies the route and carries no browser authentication. Build 144 describes a local port, while Scrollable uses its macOS app URL handler.

In a disposable native app, with Chrome off, both a tagged link and a tagged social URL returned to Capture settings. A generic link still opened a draft. After re-enabling Chrome, the tagged link opened a draft with its exact title, URL and note. Cancelling left the library empty. Safari produced the fallback instructions in this test build. Browser fixtures verified Chromium popup and context-menu route generation, social validation, and Safari native messaging and fallback construction. The paired live browser-to-app delivery and Safari enablement remain open.

Preview 14 contained the ad-hoc-signed `org.thekozugroup.Scrollable.Safari` Web Extension. The bundle passed strict signature verification and PluginKit accepted the embedded extension. Safari’s actual **Settings → Extensions** pane on macOS 27.2 listed other extensions and did not offer **Save to Scrollable**. No Safari developer setting or extension election was changed. No test page was opened because there was no toolbar action to invoke.

Normal Safari enablement and the toolbar-to-draft-to-save path remain unverified. This result applies to the Preview 14 ad-hoc build on this Mac. See the [browser capture instructions](../README.md#browser-capture) for usage.

## Chromium social preview

The popup offers an explicit active-tab inspection for supported X post pages. Only after the user clicks it does the extension inject the discovery function; successful image discovery offers a separate Scrollable review link. The ordinary capture link remains available. No static content script or host permission is added. The new Chromium `scripting` permission combines with `activeTab`; Safari's permissions and normal route are unchanged.

Synthetic Node fixtures cover permission scope, gesture dispatch, route encoding, bounds and fallback. They do not establish behavior on live X markup, a real browser installation, or a real browser-to-app handoff. The native receiver is covered by its own route-validation fixture. Images are URL references and may expire or be inaccessible. Video, other social sites, and posts with ambiguous or unloaded media fall back to the normal capture route.

### Installed Chrome headless preflight

On December 3, 2026, installed Google Chrome 158.0.8127.108 was started headlessly with a new task-owned profile and `--load-extension` pointing at this checkout's browser directory. The DevTools target list contained the blank page and unrelated built-in extension workers, but no Scrollable worker or popup; the fresh profile's Preferences contained neither the extension name nor its path. Chrome emitted display-link errors in headless mode. The attempt therefore did not establish that Chrome loaded the unpacked extension; no post page was opened and no request interception or route test was performed. The exact reason Chrome did not expose the extension was not determined. The task-owned Chrome process and profile were removed. No GUI, permissions, account, or security settings were changed.

Google removed command-line `--load-extension` from branded Chrome starting with version 137. The test used Chrome 158, so its absent extension target is consistent with that flag restriction. This run did not test the supported interactive unpacked installation. [Chrome for Developers notice](https://developer.chrome.com/blog/extension-news-june-2025)

### Disposable Chrome profile UI attempt

A separate Chrome process was started with a fresh task-owned `--user-data-dir` and `chrome://extensions`. The available computer-use surface resolved to the existing “Michael” profile; its Window menu showed only that profile's window, not a reliably identifiable disposable-profile window. Developer mode was not changed, and no unpacked extension was installed. The task-owned process and profile were removed. The interactive popup and loopback draft remain unverified.

### Chrome for Testing headless extension probe

Google Chrome for Testing 158.0.8127.107 (macOS ARM64 stable) ran headlessly from a task-owned download and fresh profile. With `--load-extension` pointing at the checkout's browser folder, DevTools exposed the Scrollable `menu.js` extension service worker. A task-owned loopback server provided a synthetic HTML page. Opening the extension popup as an ordinary tab did not reproduce toolbar activation: the popup treated its own extension page as the active tab and reported no web page. Opening the popup with the loopback URL and title supplied as query parameters (the extension's existing explicit-source route) produced a `scrollable://capture` link containing the expected encoded loopback URL and title. This verifies link construction in an installed extension context, not the normal toolbar gesture, native delivery, save, or cancel. No social site, account, native app, or system handler was invoked.

The Chrome process and loopback server stopped. This check covered Scrollable only.

### Headed Chrome for Testing toolbar check

The same disposable Chrome for Testing 158 profile opened a synthetic loopback page. Its Extensions menu listed Save to Scrollable; selecting it opened the real toolbar popup, which showed the page title and a `scrollable://capture` link containing the loopback URL and title. The link was not activated because that would invoke the existing system default handler; native draft delivery, save and cancel remain unverified. No extension setting or user Chrome profile was changed.

The browser and loopback server exited. The owned ZIP, profile and all unheld bundle files were removed. Notification Center continued to hold one 96-byte `InfoPlist.strings` resource; its ancestor directories and CleanOS manifest remain at `/private/tmp/ai-development/chrome-testing-1796359471427216000-16191-0`, measuring 8 KiB allocated. CleanOS cannot finish while that system process holds the file.

### Preview 18 native route verification

A separate test explicitly directed the same kind of synthetic loopback link to the verified GitHub download of Preview 18, using separate preferences and an empty vault. **New Link** contained the expected title and URL. **Cancel** left zero captures. Reopening and choosing **Save** created one Inbox capture. A read of the disposable vault confirmed the title and exact URL. The app and loopback server exited and the test vault was removed.

The browser and app legs ran separately. Browser activation of the macOS default handler and X photo downloads remain open.

### Anonymous X photo discovery

The normal anonymous HTML response for the [NASA Hubble test post](https://x.com/NASAHubble/status/2125612514285146264) exposed numbered same-status photo links in an article without a tweet test identifier. The Chromium source recognizes a unique matching article, validates the photo links and enclosing image blocks, and returns the photos in numeric order with the original CDN rendition selected. The live response was parsed as inert HTML. The production discovery function returned all three expected URLs, and a synthetic fixture preserved that order when the markup listed photos in reverse. An active browser tab on the same post remains a separate check. [Paired native capture](../docs/qa/reference-social.md)
