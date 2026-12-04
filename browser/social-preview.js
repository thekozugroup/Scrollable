// Call only after a user gesture grants access to the active page. This function does no I/O.
function discoverSocialPreview(doc, pageURL) {
  doc ??= document;
  pageURL ??= location.href;
  let page;
  try { page = new URL(pageURL); } catch { return { status: "unsupported" }; }
  const hosts = ["x.com", "www.x.com", "twitter.com", "www.twitter.com"];
  if (page.protocol !== "https:" || page.port || !hosts.includes(page.hostname) || page.username || page.password) return { status: "unsupported" };
  const match = page.pathname.match(/^\/([A-Za-z0-9_]{1,15})\/status\/(\d{1,30})\/?$/);
  if (!match) return { status: "unsupported" };
  const [, handle, id] = match;
  const canonical = `https://x.com/${handle}/status/${id}`;
  const incomplete = () => ({ status: "incomplete", url: canonical });
  const articles = doc.querySelectorAll('article[data-testid="tweet"]');
  if (articles.length > 100) return incomplete();
  const matches = [];
  for (const article of articles) {
    const links = article.querySelectorAll('a[href]');
    if (links.length > 200) return incomplete();
    for (const link of links) {
      if (link.closest('article[data-testid="tweet"]') !== article) continue;
      try {
        const url = new URL(link.getAttribute("href"), page);
        if (url.protocol === "https:" && !url.port && !url.username && !url.password && hosts.includes(url.hostname)
            && url.pathname.toLowerCase() === `/${handle}/status/${id}`.toLowerCase()) {
          matches.push(article);
          break;
        }
      } catch { /* Ignore malformed links. */ }
    }
  }
  if (matches.length === 0) return incomplete();
  if (matches.length !== 1) return { status: "ambiguous", url: canonical };
  const article = matches[0];
  const own = element => element.closest('article[data-testid="tweet"]') === article;
  const textNodes = Array.from(article.querySelectorAll('[data-testid="tweetText"]')).filter(own);
  if (textNodes.length > 1) return { status: "ambiguous", url: canonical };
  const text = (textNodes[0]?.textContent ?? "").trim();
  if (text.length > 8000) return incomplete();
  const photos = Array.from(article.querySelectorAll('[data-testid="tweetPhoto"]')).filter(own);
  if (photos.length > 16) return incomplete();
  const media = [];
  for (const photo of photos) {
    const images = Array.from(photo.querySelectorAll('img')).filter(own);
    if (images.length !== 1) return incomplete();
    let url;
    try { url = new URL(images[0].getAttribute("src"), page); } catch { return incomplete(); }
    const params = Array.from(url.searchParams.entries());
    const allowed = params.every(([key, value]) =>
      (key === "format" && /^(jpg|jpeg|png|gif|webp)$/i.test(value)) ||
      (key === "name" && /^(orig|large|medium|small|[0-9]{1,4}x[0-9]{1,4})$/.test(value)));
    const format = url.pathname.match(/\.(jpe?g|png|gif|webp)$/i)?.[1] ?? url.searchParams.get("format");
    if (url.protocol !== "https:" || url.port || url.hostname !== "pbs.twimg.com" || url.username || url.password || url.hash || url.href.length > 4096
        || !/^\/media\/[A-Za-z0-9_-]+(?:\.(?:jpe?g|png|gif|webp))?$/i.test(url.pathname)
        || !format || !allowed || new Set(params.map(([key]) => key)).size !== params.length) return incomplete();
    url.searchParams.set("name", "orig");
    if (!media.some(item => item.url === url.href)) media.push({ kind: "image", url: url.href });
  }
  if (Array.from(article.querySelectorAll('[data-testid="videoPlayer"]')).some(own)) return incomplete();
  if (!textNodes.length && !media.length) return incomplete();
  return { status: "ready", preview: { version: 1, source: "x", id, url: canonical, author: handle, text, media } };
}
