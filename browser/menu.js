if (typeof importScripts === "function") importScripts("draft.js");
const captureBrowser = globalThis.browser ?? chrome;
captureBrowser.runtime.onInstalled.addListener(() => {
  captureBrowser.contextMenus.create({
    id: "save", title: "Save to Scrollable", contexts: ["page", "link", "selection", "image"],
    documentUrlPatterns: ["http://*/*", "https://*/*"]
  });
});
captureBrowser.contextMenus.onClicked.addListener((info, tab) => {
  if (info.menuItemId !== "save") return;
  const target = info.mediaType === "image" ? info.srcUrl : info.linkUrl;
  const raw = target || info.pageUrl;
  const title = target ? "" : tab?.title || "";
  const note = info.selectionText || "";
  if (captureBrowser.runtime.getManifest().permissions.includes("nativeMessaging")) {
    const draft = captureDraft(raw, title, note);
    if (draft) {
      openSafariDraft(captureBrowser, draft).catch(async () => {
        // Keep an explicit link available if the native launch fails.
        const page = new URL(captureBrowser.runtime.getURL("capture.html"));
        page.search = new URLSearchParams({ url: draft.url, title: draft.title, body: draft.body });
        await captureBrowser.tabs.create({ url: page.href });
      });
    }
  } else {
    const draft = captureURL(raw, title, note, true);
    if (draft) captureBrowser.tabs.create({ url: draft });
  }
});
