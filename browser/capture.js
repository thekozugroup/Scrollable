(async () => {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  const title = document.querySelector("#title");
  const note = document.querySelector("#note");
  const send = document.querySelector("#send");
  title.value = tab?.title || "";
  function update() {
    const draft = captureURL(tab?.url, title.value, note.value);
    if (draft) {
      send.href = draft;
      document.querySelector("#source").textContent = new URL(tab.url).hostname;
    } else {
      send.removeAttribute("href");
      document.querySelector("#source").textContent = "Open a web page to save it.";
    }
  }
  update();
  title.addEventListener("input", update);
  note.addEventListener("input", update);
})();
