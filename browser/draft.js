function captureURL(raw, title = "", note = "") {
  let url;
  try { url = new URL(raw); } catch { return null; }
  if (!["https:", "http:"].includes(url.protocol)) return null;
  const target = new URL("scrollable://capture");
  target.searchParams.set("url", url.href);
  target.searchParams.set("title", title.slice(0, 512));
  if (note) target.searchParams.set("body", note.slice(0, 8000));
  return target.href;
}
