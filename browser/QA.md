# Safari host availability

Preview 14 contained the ad-hoc-signed `org.thekozugroup.Scrollable.Safari` Web Extension. The bundle passed strict signature verification and PluginKit accepted the embedded extension. Safari’s actual **Settings → Extensions** pane on macOS 27.2 listed other extensions and did not offer **Save to Scrollable**. No Safari developer setting or extension election was changed. No test page was opened because there was no toolbar action to invoke.

Normal Safari enablement and the toolbar-to-draft-to-save path remain unverified. This result applies to the Preview 14 ad-hoc build on this Mac. See the [browser capture instructions](../README.md#browser-capture) for usage.

## Chromium social preview

The popup offers an explicit active-tab inspection for supported X post pages. Only after the user clicks it does the extension inject the discovery function; successful image discovery offers a separate Scrollable review link. The ordinary capture link remains available. No static content script or host permission is added. The new Chromium `scripting` permission combines with `activeTab`; Safari's permissions and normal route are unchanged.

Synthetic Node fixtures cover permission scope, gesture dispatch, route encoding, bounds and fallback. They do not establish behavior on live X markup, a real browser installation, or a real browser-to-app handoff. The native receiver is covered by its own route-validation fixture. Images are URL references and may expire or be inaccessible. Video, other social sites, and posts with ambiguous or unloaded media fall back to the normal capture route.
