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

function socialPreviewURL(result) {
  const preview = result?.preview;
  if (result?.status !== "ready" || preview?.version !== 1 || preview.source !== "x" ||
      !Array.isArray(preview.media) || preview.media.length < 1 || preview.media.length > 16) return null;
  let source;
  try { source = new URL(preview.url); } catch { return null; }
  if (source.protocol !== "https:" || source.hostname !== "x.com" || source.port || source.username || source.password ||
      source.search || source.hash || !/^\/[A-Za-z0-9_]{1,15}\/status\/\d{1,30}$/.test(source.pathname)) return null;
  const target = new URL("scrollable://social/chrome");
  target.searchParams.append("url", source.href);
  for (const item of preview.media) {
    if (item.kind !== "image" || typeof item.url !== "string") return null;
    let image;
    try { image = new URL(item.url); } catch { return null; }
    const params = Array.from(image.searchParams.entries());
    const format = image.pathname.match(/\.(jpe?g|png|gif|webp)$/i)?.[1] ?? image.searchParams.get("format");
    if (image.protocol !== "https:" || image.hostname !== "pbs.twimg.com" || image.port || image.username || image.password || image.hash ||
        image.href.length > 4096 || !/^\/media\/[A-Za-z0-9_-]+(?:\.(?:jpe?g|png|gif|webp))?$/i.test(image.pathname) || !format ||
        new Set(params.map(([key]) => key)).size !== params.length || !params.every(([key, value]) =>
          (key === "format" && /^(jpg|jpeg|png|gif|webp)$/i.test(value)) ||
          (key === "name" && /^(orig|large|medium|small|[0-9]{1,4}x[0-9]{1,4})$/.test(value)))) return null;
    target.searchParams.append("image", image.href);
  }
  const encoded = target.href.replace(/\+/g, "%20");
  return new TextEncoder().encode(encoded).length < 16384 ? encoded : null;
}

async function openSafariDraft(api, draft) {
  const response = await api.runtime.sendNativeMessage("org.thekozugroup.Scrollable", draft);
  if (!response?.ok) throw new Error(response?.error || "Could not open Scrollable.");
}
