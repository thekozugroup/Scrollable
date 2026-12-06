function captureDraft(raw, title = "", note = "") {
  let url;
  try { url = new URL(raw); } catch { return null; }
  if (!["https:", "http:"].includes(url.protocol) || url.username || url.password || url.href.length > 4096) {
    return null;
  }
  return { action: "openDraft", url: url.href, title: title.slice(0, 512), body: note.slice(0, 8000) };
}

function captureURL(raw, title = "", note = "", chromeExtension = false) {
  const draft = captureDraft(raw, title, note);
  if (!draft) return null;
  const target = new URL("scrollable://capture");
  if (chromeExtension) target.pathname = "/chrome";
  for (const field of ["url", "title", "body"]) {
    if (draft[field]) target.searchParams.set(field, draft[field]);
  }
  return target.href.replace(/\+/g, "%20");
}

async function openSafariDraft(api, draft) {
  const response = await api.runtime.sendNativeMessage("org.thekozugroup.Scrollable", draft);
  if (!response?.ok) throw new Error(response?.error || "Could not open Scrollable.");
}
