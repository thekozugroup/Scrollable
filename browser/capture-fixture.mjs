import assert from "node:assert/strict";
import fs from "node:fs";
import vm from "node:vm";

const read = name => fs.readFileSync(new URL(name, import.meta.url), "utf8");
const manifest = JSON.parse(read("manifest.json"));
assert.deepEqual(manifest.permissions, ["activeTab", "contextMenus"]);
assert.equal(manifest.host_permissions, undefined);
assert.equal(manifest.content_scripts, undefined);

const html = read(manifest.action.default_popup);
const scripts = Array.from(html.matchAll(/<script src="([^"]+)"><\/script>/g), match => match[1]);
assert.deepEqual(scripts, ["draft.js", "capture.js"]);
assert.doesNotMatch(html, /inspect-social|send-social/);

const elements = Object.fromEntries(["title", "note", "send", "source"].map(id => [id, {
  value: "", textContent: "", listeners: {},
  addEventListener(name, handler) { this.listeners[name] = handler; },
  removeAttribute(name) { delete this[name]; }
}]));
const tab = { url: "https://x.com/example/status/123?ref=fixture", title: "Post title" };
const context = vm.createContext({
  URL, URLSearchParams,
  document: { querySelector: selector => elements[selector.slice(1)] },
  window: { location: { href: "https://extension.invalid/capture.html" } },
  chrome: { runtime: { getManifest: () => manifest }, tabs: { query: async () => [tab] } }
});
for (const script of scripts) await vm.runInContext(read(script), context);
assert.equal(elements.title.value, tab.title);
assert.equal(elements.source.textContent, "x.com");
elements.note.value = "Keep this note + its punctuation";
elements.note.listeners.input();

const route = new URL(elements.send.href);
assert.equal(route.protocol, "scrollable:");
assert.equal(route.host, "capture");
assert.equal(route.pathname, "/chrome");
assert.deepEqual(Object.fromEntries(route.searchParams), {
  url: tab.url, title: tab.title, body: elements.note.value
});
console.log("Chromium popup opens an ordinary link draft for a social post");
