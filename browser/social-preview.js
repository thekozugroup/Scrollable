// Call only after a user gesture grants access to the active page. This function does no I/O.
function discoverSocialPreview(doc, pageURL) {
  let page;
  try { page = new URL(pageURL); } catch { return { status: "unsupported" }; }
  if (page.protocol !== "https:" || !["x.com", "www.x.com", "twitter.com", "www.twitter.com"].includes(page.hostname) || page.username || page.password) {
    return { status: "unsupported" };
  }
  const match = page.pathname.match(/^\/([A-Za-z0-9_]{1,15})\/status\/(\d{1,30})\/?$/);
  if (!match) return { status: "unsupported" };
  const [, handle, id] = match;
  const canonical = `https://x.com/${handle}/status/${id}`;
  const matches = Array.from(doc.querySelectorAll('article[data-testid="tweet"]')).filter(article =>
    Array.from(article.querySelectorAll('a[href]')).some(link => {
      try {
        const url = new URL(link.getAttribute("href"), page);
        return url.protocol === "https:" && !url.username && !url.password
          && ["x.com", "www.x.com", "twitter.com", "www.twitter.com"].includes(url.hostname)
          && url.pathname.toLowerCase() === `/${handle}/status/${id}`.toLowerCase();
      } catch { return false; }
    })
  );
  if (matches.length === 0) return { status: "incomplete", url: canonical };
  if (matches.length !== 1) return { status: "ambiguous", url: canonical };
  const article = matches[0];
  // Nested quoted posts are excluded: their media and text belong to another identity.
  const own = element => element.closest('article[data-testid="tweet"]') === article;
  const textNodes = Array.from(article.querySelectorAll('[data-testid="tweetText"]')).filter(own);
  if (textNodes.length > 1) return { status: "ambiguous", url: canonical };
  const media = [];
  for (const image of article.querySelectorAll('[data-testid="tweetPhoto"] img[src]')) {
    if (!own(image)) continue;
    let url;
    try { url = new URL(image.getAttribute("src"), page); } catch { continue; }
    if (url.protocol !== "https:" || url.hostname !== "pbs.twimg.com" || url.username || url.password || url.href.length > 4096) continue;
    if (!media.some(item => item.url === url.href)) media.push({ kind: "image", url: url.href });
  }
  if (Array.from(article.querySelectorAll('[data-testid="videoPlayer"]')).some(own)) return { status: "incomplete", url: canonical };
  if (!textNodes.length && !media.length) return { status: "incomplete", url: canonical };
  return { status: "ready", preview: { version: 1, source: "x", id, url: canonical,
    author: handle, text: (textNodes[0]?.textContent ?? "").trim().slice(0, 8000), media: media.slice(0, 16) } };
}
