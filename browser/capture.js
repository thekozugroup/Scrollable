(async () => {
  const api = globalThis.browser ?? chrome;
  const safari = api.runtime.getManifest().permissions.includes("nativeMessaging");
  const [tab] = await api.tabs.query({ active: true, currentWindow: true });
  const title = document.querySelector("#title");
  const note = document.querySelector("#note");
  const send = document.querySelector("#send");
  const inspect = document.querySelector("#inspect-social");
  const social = document.querySelector("#send-social");
  const socialStatus = document.querySelector("#social-status");
  const supplied = new URL(window.location.href).searchParams;
  const source = supplied.get("url") || tab?.url;
  if (!safari && !supplied.has("url") && tab?.id != null) {
    inspect.hidden = false;
    inspect.addEventListener("click", async () => {
      social.hidden = true;
      social.removeAttribute("href");
      inspect.disabled = true;
      socialStatus.textContent = "Checking the active post…";
      try {
        const results = await api.scripting.executeScript({ target: { tabId: tab.id },
          func: discoverSocialPreview, args: [] });
        const [current] = await api.tabs.query({ active: true, currentWindow: true });
        if (current?.id !== tab.id || current.url !== tab.url) throw new Error("Active page changed");
        const route = socialPreviewURL(results[0]?.result);
        if (!route) { socialStatus.textContent = "No supported post images found. You can still open the normal capture."; return; }
        social.href = route;
        social.hidden = false;
        socialStatus.textContent = "Images found. Review them in Scrollable before saving.";
      } catch {
        socialStatus.textContent = "Could not inspect this page. You can still open the normal capture.";
      } finally { inspect.disabled = false; }
    });
  }
  title.value = supplied.get("title") ?? tab?.title ?? "";
  note.value = supplied.get("body") ?? "";
  function update() {
    const draft = captureURL(source, title.value, note.value, !safari);
    if (draft) {
      send.href = draft;
      document.querySelector("#source").textContent = new URL(source).hostname;
    } else {
      send.removeAttribute("href");
      document.querySelector("#source").textContent = "Open a web page to save it.";
    }
  }
  let useNative = safari && !supplied.has("url");
  if (useNative) {
    send.addEventListener("click", async (event) => {
      if (!useNative) return;
      event.preventDefault();
      const draft = captureDraft(source, title.value, note.value);
      if (!draft || send.getAttribute("aria-busy") === "true") return;
      send.setAttribute("aria-busy", "true");
      try {
        await openSafariDraft(api, draft);
        window.close();
      } catch (error) {
        useNative = false;
        document.querySelector("#source").textContent = `${error.message} Try the link again.`;
      } finally {
        send.removeAttribute("aria-busy");
      }
    });
  }
  update();
  title.addEventListener("input", update);
  note.addEventListener("input", update);
})();
