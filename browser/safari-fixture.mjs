import assert from "node:assert/strict";
import fs from "node:fs";
import vm from "node:vm";

const read = name => fs.readFileSync(new URL(name, import.meta.url), "utf8");
const manifest = JSON.parse(read("manifest.safari.json"));
assert.deepEqual(manifest.permissions, ["activeTab", "contextMenus", "nativeMessaging"]);
assert.equal(manifest.host_permissions, undefined);
assert.equal(manifest.content_scripts, undefined);

const sent = [];
const opened = [];
const callbacks = {};
let registration;
let activeManifest = manifest;
let nativeAvailable = true;
const context = vm.createContext({
  URL, URLSearchParams,
  browser: {
    runtime: {
      getManifest: () => activeManifest,
      getURL: name => `https://extension.invalid/${name}`,
      onInstalled: { addListener: fn => { callbacks.install = fn; } },
      sendNativeMessage: async (app, draft) => {
        assert.equal(app, "org.thekozugroup.Scrollable");
        sent.push(JSON.parse(JSON.stringify(draft)));
        return { ok: nativeAvailable };
      }
    },
    tabs: { create: async ({ url }) => { opened.push(new URL(url)); } },
    contextMenus: {
      create: spec => { registration = spec; },
      onClicked: { addListener: fn => { callbacks.click = fn; } }
    }
  }
});
for (const script of manifest.background.scripts) vm.runInContext(read(script), context);
callbacks.install();
assert.deepEqual(Array.from(registration.contexts), ["page", "link", "selection", "image"]);
const image = "https://example.invalid/image.jpg?size=large";
callbacks.click({ menuItemId: "save", pageUrl: "https://example.invalid", selectionText: "Selected" },
                { title: "Page title" });
callbacks.click({ menuItemId: "save", pageUrl: "https://example.invalid", linkUrl: "https://example.invalid/target" });
callbacks.click({ menuItemId: "save", pageUrl: "https://example.invalid", linkUrl: "https://example.invalid/target",
                  mediaType: "image", srcUrl: image });
callbacks.click({ menuItemId: "save", pageUrl: "file:///tmp/no" });
assert.deepEqual(sent, [
  { action: "openDraft", url: "https://example.invalid/", title: "Page title", body: "Selected" },
  { action: "openDraft", url: "https://example.invalid/target", title: "", body: "" },
  { action: "openDraft", url: image, title: "", body: "" }
]);
nativeAvailable = false;
callbacks.click({ menuItemId: "save", pageUrl: "https://example.invalid", selectionText: "Safari fallback" });
await new Promise(resolve => setImmediate(resolve));
assert.equal(opened[0].pathname, "/capture.html");
assert.equal(opened[0].searchParams.get("body"), "Safari fallback");
const safariLink = vm.runInContext('captureURL("https://example.invalid", "A + B", "selected text")', context);
assert.equal(new URL(safariLink).pathname, "");
assert.match(safariLink, /title=A%20%2B%20B&body=selected%20text$/);

activeManifest = JSON.parse(read("manifest.json"));
callbacks.click({ menuItemId: "save", pageUrl: "https://example.invalid", selectionText: "Chrome draft" });
assert.equal(opened[1].host, "capture");
assert.equal(opened[1].pathname, "/chrome");
assert.equal(opened[1].searchParams.get("body"), "Chrome draft");
callbacks.click({ menuItemId: "save", pageUrl: "https://example.invalid", mediaType: "image", srcUrl: image });
assert.equal(opened[2].host, "capture");
assert.equal(opened[2].searchParams.get("url"), image);
console.log("Safari native/fallback and Chrome menu routing passed for links, selection, and image URLs");
