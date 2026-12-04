import assert from "node:assert/strict";
import fs from "node:fs";
import vm from "node:vm";

const read = name => fs.readFileSync(new URL(name, import.meta.url), "utf8");
const manifest = JSON.parse(read("manifest.safari.json"));
assert.deepEqual(manifest.permissions, ["activeTab", "contextMenus", "nativeMessaging"]);
assert.equal(manifest.host_permissions, undefined);
assert.equal(manifest.content_scripts, undefined);

const sent = [];
const callbacks = {};
let registration;
const context = vm.createContext({
  URL, URLSearchParams,
  browser: {
    runtime: {
      getManifest: () => manifest,
      onInstalled: { addListener: fn => { callbacks.install = fn; } },
      sendNativeMessage: async (app, draft) => {
        assert.equal(app, "org.thekozugroup.Scrollable");
        sent.push(JSON.parse(JSON.stringify(draft)));
        return { ok: true };
      }
    },
    contextMenus: {
      create: spec => { registration = spec; },
      onClicked: { addListener: fn => { callbacks.click = fn; } }
    }
  }
});
for (const script of manifest.background.scripts) vm.runInContext(read(script), context);
callbacks.install();
assert.deepEqual(Array.from(registration.contexts), ["page", "link", "selection"]);
callbacks.click({ menuItemId: "save", pageUrl: "https://example.invalid", selectionText: "Selected" },
                { title: "Page title" });
callbacks.click({ menuItemId: "save", pageUrl: "https://example.invalid", linkUrl: "https://example.invalid/target" });
callbacks.click({ menuItemId: "save", pageUrl: "file:///tmp/no" });
assert.deepEqual(sent, [
  { action: "openDraft", url: "https://example.invalid/", title: "Page title", body: "Selected" },
  { action: "openDraft", url: "https://example.invalid/target", title: "", body: "" }
]);
const chromeURL = vm.runInContext('captureURL("https://example.invalid", "A + B", "selected text")', context);
assert.match(chromeURL, /title=A%20%2B%20B&body=selected%20text$/);
console.log("Safari menu routing and permission scope passed");
