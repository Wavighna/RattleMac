// Runs at document start in a WebKit isolated world. No form contents are exported.
(() => {
  let edited = false;
  const mark = () => { edited = true; };
  for (const type of ["beforeinput", "input", "change", "paste", "drop", "cut", "compositionstart"]) {
    window.addEventListener(type, mark, true);
  }
  window.addEventListener("keydown", e => {
    if (e.target?.isContentEditable || e.target?.matches?.("input,textarea,[role=textbox]")) mark();
  }, true);
  globalThis.rattleSleepCheck = () => {
    if (edited || document.readyState !== "complete" || window.frames.length ||
        document.designMode === "on" || document.pictureInPictureElement ||
        document.querySelector("object,embed,[contenteditable=true],[contenteditable=''],[role=textbox]")) return "";
    for (const el of document.querySelectorAll("video,audio")) {
      if ((!el.paused && !el.ended) || el.srcObject) return "";
    }
    for (const el of document.querySelectorAll("input,textarea,select")) {
      if (el.type === "hidden") continue;
      if (el.matches("select")) {
        if (Array.from(el.options).some(o => o.selected !== o.defaultSelected &&
            (o.defaultSelected || o.index !== 0))) return "";
      } else if (el.value !== el.defaultValue || el.checked !== el.defaultChecked ||
                 (el.files && el.files.length)) return "";
    }
    return Math.round(window.scrollX) + "," + Math.round(window.scrollY);
  };
})();
