import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
const read = name => fs.readFileSync(new URL(name, import.meta.url), 'utf8');
const elements = Object.fromEntries(['title','note','send','source','inspect-social','send-social','social-status'].map(id => [id, {
  hidden: true, value: '', textContent: '', listeners: {},
  addEventListener(name, handler) { this.listeners[name] = handler; },
  removeAttribute(name) { delete this[name]; }, getAttribute(name) { return this[name]; }
}]));
const tab = { id: 7, url: 'https://x.com/example/status/123', title: 'Post' };
let calls = 0;
const context = vm.createContext({URL, URLSearchParams, TextEncoder, console,
  document:{querySelector: selector => elements[selector.slice(1)]},
  window:{location:{href:'https://extension.invalid/capture.html'},close(){}},
  chrome:{runtime:{getManifest:()=>({permissions:['activeTab','contextMenus','scripting']})},
    tabs:{query:async()=>[tab]}, scripting:{executeScript:async options => {
      calls++; assert.equal(options.target.tabId,7); assert.equal(typeof options.func,'function');
      return [{result:{status:'ready',preview:{version:1,source:'x',url:tab.url,media:[{kind:'image',url:'https://pbs.twimg.com/media/a.jpg'}]}}}];
    }}}
});
for (const name of ['draft.js','social-preview.js','capture.js']) vm.runInContext(read(name), context);
await new Promise(resolve => setImmediate(resolve));
assert.equal(calls,0);
assert.equal(elements['inspect-social'].hidden,false);
assert.equal(new URL(elements.send.href).pathname, '/chrome');
await elements['inspect-social'].listeners.click();
assert.equal(calls,1);
assert.equal(elements['send-social'].hidden,false);
assert.equal(new URL(elements['send-social'].href).pathname, '/chrome');
console.log('Social inspection requires popup gesture and retains normal capture');
