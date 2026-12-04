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
  const articleSelector = "article";
  const statusPath = `/${handle}/status/${id}`.toLowerCase();
  const photoPath = new RegExp(`^${statusPath}/photo/([0-9]+)$`);
  const articles = doc.querySelectorAll(articleSelector);
  if (articles.length > 100) return incomplete();
  const matches = [];
  for (const article of articles) {
    const links = article.querySelectorAll('a[href]');
    if (links.length > 200) return incomplete();
    const own = element => element.closest(articleSelector) === article &&
      !element.closest('[data-testid="quoteTweet"]') && !element.closest('[data-testid="card.wrapper"]');
    const tagged = article.getAttribute("data-testid") === "tweet";
    let permalink = false;
    const numbered = [];
    for (const link of links) {
      if (!own(link)) continue;
      try {
        const url = new URL(link.getAttribute("href"), page);
        if (url.protocol !== "https:" || url.port || url.username || url.password || !hosts.includes(url.hostname)) continue;
        const path = url.pathname.toLowerCase();
        if (path === statusPath) permalink = true;
        const photo = path.match(photoPath);
        if (!tagged && photo && url.origin === page.origin) {
          const valid = /^[1-4]$/.test(photo[1]) && !url.search && !url.hash;
          numbered.push({ number: valid ? Number(photo[1]) : 0, link });
        }
      } catch { /* Ignore malformed links. */ }
    }
    if ((tagged && permalink) || numbered.length) matches.push({ article, own, tagged, numbered });
  }
  if (matches.length === 0) return incomplete();
  if (matches.length !== 1) return { status: "ambiguous", url: canonical };
  const { article, own, tagged, numbered } = matches[0];
  numbered.sort((a, b) => a.number - b.number);
  if (numbered.some(({ number }, index) => number !== index + 1)) return incomplete();
  const textNodes = Array.from(article.querySelectorAll('[data-testid="tweetText"]')).filter(own);
  if (textNodes.length > 1) return { status: "ambiguous", url: canonical };
  const text = (textNodes[0]?.textContent ?? "").trim();
  if (text.length > 8000) return incomplete();
  const photos = tagged
    ? Array.from(article.querySelectorAll('[data-testid="tweetPhoto"]')).filter(own)
    : numbered.map(({ link }) => link.parentElement);
  // Anonymous X puts the image and its photo link in sibling branches of one tile.
  if (!tagged && photos.some((wrapper, index) => {
    if (!wrapper || wrapper.querySelectorAll(articleSelector).length) return true;
    const anchors = wrapper.querySelectorAll("a");
    return anchors.length !== 1 || anchors[0] !== numbered[index].link || !own(anchors[0]);
  })) return incomplete();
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
    if (media.some(item => item.url === url.href)) {
      if (!tagged) return incomplete();
    } else {
      media.push({ kind: "image", url: url.href });
    }
  }
  if (Array.from(article.querySelectorAll('[data-testid="videoPlayer"]')).some(own)) return incomplete();
  if (!textNodes.length && !media.length) return incomplete();
  return { status: "ready", preview: { version: 1, source: "x", id, url: canonical, author: handle, text, media } };
}
