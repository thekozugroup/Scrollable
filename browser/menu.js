importScripts("draft.js");
chrome.runtime.onInstalled.addListener(() => {
  chrome.contextMenus.create({
    id: "save", title: "Save to Scrollable", contexts: ["page", "link", "selection"],
    documentUrlPatterns: ["http://*/*", "https://*/*"]
  });
});
chrome.contextMenus.onClicked.addListener((info, tab) => {
  if (info.menuItemId !== "save") return;
  const draft = captureURL(info.linkUrl || info.pageUrl, info.linkUrl ? "" : tab?.title || "", info.selectionText || "");
  if (draft) chrome.tabs.create({ url: draft });
});
