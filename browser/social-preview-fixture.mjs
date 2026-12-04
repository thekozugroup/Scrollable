import assert from "node:assert/strict";
import fs from "node:fs";
import vm from "node:vm";

const source = fs.readFileSync(new URL("social-preview.js", import.meta.url), "utf8");
const context = vm.createContext({ URL });
vm.runInContext(source, context);
const discover = (doc, url = "https://x.com/example/status/123?ref=home") =>
  JSON.parse(JSON.stringify(context.discoverSocialPreview(doc, url)));
function article({ href = "/example/status/123", text = "Synthetic post", images = [], video = false, nested = false } = {}) {
  const node = { getAttribute: () => "tweet" };
  const own = value => ({ ...value, closest: selector => selector === "article" ? node : null });
  node.querySelectorAll = selector => {
    if (selector === 'a[href]') return [{ getAttribute: () => href, closest: selector => selector === "article" ? (nested ? {} : node) : null }];
    if (selector === '[data-testid="tweetText"]') return text === null ? [] : [own({ textContent: text })];
    if (selector === '[data-testid="tweetPhoto"]') return images.map(src => own({ querySelectorAll: () => src === null ? [] : [own({ getAttribute: () => src })] }));
    if (selector === '[data-testid="videoPlayer"]') return video ? [own({})] : [];
    throw new Error(selector);
  };
  return node;
}
const doc = (...articles) => ({ querySelectorAll: () => articles });
assert.deepEqual(discover(doc(article({ images: ["https://pbs.twimg.com/media/example.jpg"] }))), {
  status: "ready", preview: { version: 1, source: "x", id: "123", url: "https://x.com/example/status/123",
    author: "example", text: "Synthetic post", media: [{ kind: "image", url: "https://pbs.twimg.com/media/example.jpg?name=orig" }] }
});
assert.equal(discover(doc()).status, "incomplete");
assert.equal(discover(doc(article(), article())).status, "ambiguous");
assert.equal(discover(doc(article({ href: "/other/status/999" }))).status, "incomplete");
assert.equal(discover(doc(article({ video: true }))).status, "incomplete");
assert.equal(discover(doc(article()), "https://example.invalid/example/status/123").status, "unsupported");
assert.equal(discover(doc(article({ images: ["https://evil.invalid/image"] }))).status, "incomplete");
assert.equal(discover(doc(article({ nested: true }))).status, "incomplete");
assert.equal(discover(doc(article({ images: [null] }))).status, "incomplete");
assert.equal(discover(doc(article({ images: ["https://pbs.twimg.com/media/a.jpg?token=secret"] }))).status, "incomplete");
assert.equal(discover(doc(article({ images: ["https://pbs.twimg.com:444/media/a.jpg"] }))).status, "incomplete");
assert.equal(discover(doc(article({ images: ["https://pbs.twimg.com/not-media/a.jpg"] }))).status, "incomplete");
assert.equal(discover(doc(article({ images: Array.from({length: 17}, (_, i) => `https://pbs.twimg.com/media/a${i}.jpg`) }))).status, "incomplete");
assert.equal(discover(doc(article({ text: "x".repeat(8001) }))).status, "incomplete");
assert.equal(discover(doc(article()), "https://x.com:444/example/status/123").status, "unsupported");
const photoVariants = discover(doc(article({
  images: ["https://pbs.twimg.com/media/a?format=jpg&name=large", "https://pbs.twimg.com/media/a?format=jpg&name=small"]
})));
assert.equal(photoVariants.status, "ready");
assert.deepEqual(photoVariants.preview.media, [{ kind: "image", url: "https://pbs.twimg.com/media/a?format=jpg&name=orig" }]);
function anonymous(photos) {
  const node = article({ text: null });
  const original = node.querySelectorAll;
  node.getAttribute = () => null;
  node.querySelectorAll = selector => selector === 'a[href]' ? photos.map(([href, src, boundary, extra]) => {
    const closest = selector => selector === "article" ? (boundary === "nested" ? {} : node)
      : selector === '[data-testid="quoteTweet"]' && boundary === "quoted" ? {} : null;
    const link = { getAttribute: () => href, closest };
    link.parentElement = { querySelectorAll: selector => {
      if (selector === "article") return extra === "article" ? [{}] : [];
      if (selector === "a") return extra === "anchor" ? [link, {}] : [link];
      if (selector === "img") return src ? [{ getAttribute: () => src, closest }] : [];
      throw new Error(selector);
    } };
    return link;
  }) : original(selector);
  return node;
}
const first = ["/example/status/123/photo/1", "https://pbs.twimg.com/media/first?format=jpg&name=large"];
const second = ["/example/status/123/photo/2", "https://pbs.twimg.com/media/second?format=jpg&name=large"];
const anonymousResult = discover(doc(anonymous([
  second, ["/other/status/456/photo/1", "https://pbs.twimg.com/media/other.jpg"],
  ["/example/status/123/photo/3", "https://pbs.twimg.com/media/nested.jpg", "nested"],
  ["/example/status/123/photo/3", "https://pbs.twimg.com/media/quoted.jpg", "quoted"], first
])));
assert.equal(anonymousResult.status, "ready");
assert.deepEqual(anonymousResult.preview.media, [
  { kind: "image", url: "https://pbs.twimg.com/media/first?format=jpg&name=orig" },
  { kind: "image", url: "https://pbs.twimg.com/media/second?format=jpg&name=orig" }
]);
assert.equal(discover(doc(anonymous([first, [second[0] + "?ref=bad", second[1]]]))).status, "incomplete");
assert.equal(discover(doc(anonymous([first, ["/example/status/123/photo/5", second[1]]]))).status, "incomplete");
for (const extra of ["anchor", "article"]) {
  assert.equal(discover(doc(anonymous([first, [second[0], second[1], null, extra]]))).status, "incomplete");
}
assert.equal(discover(doc(anonymous([second]))).status, "incomplete");
assert.equal(discover(doc(anonymous([first, first]))).status, "incomplete");
assert.equal(discover(doc(anonymous([first, [second[0], null]]))).status, "incomplete");
assert.equal(discover(doc(anonymous([first, [second[0], "https://example.invalid/a.jpg"]]))).status, "incomplete");
assert.equal(discover(doc(anonymous([first]), anonymous([second]))).status, "ambiguous");
assert.equal(discover(doc(article(), anonymous([first]))).status, "ambiguous");
for (const name of ["manifest.json", "manifest.safari.json"]) {
  const manifest = JSON.parse(fs.readFileSync(new URL(name, import.meta.url)));
  assert.equal(manifest.host_permissions, undefined);
  assert.equal(manifest.content_scripts, undefined);
}
console.log("Social preview identity, fallback and permission fixtures passed");
