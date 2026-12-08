import { liquidMark } from "../vendor/lithic/web/spatial.js";

export function glide(node: HTMLElement, selector: string) {
  const fill = document.createElement("span");
  fill.className = "selection-fill";
  fill.setAttribute("aria-hidden", "true");
  node.prepend(fill);
  const reduced = () => !document.hasFocus() || document.hidden ||
    document.documentElement.hasAttribute("data-l-reduce") ||
    document.documentElement.dataset.design !== "lithic";
  const mark = liquidMark(fill, { vertical: !node.matches(".interval-switch,.perf-segmented"), reduced });
  let last: Element | null = null;
  let lastBox = "";
  function place(animate = true) {
    const target = node.querySelector<HTMLElement>(selector);
    fill.hidden = !target;
    if (!target) { last = null; lastBox = ""; return; }
    const box = {x: target.offsetLeft, y: target.offsetTop, width: target.offsetWidth, height: target.offsetHeight};
    const key = JSON.stringify(box);
    if (target === last && key === lastBox) return;
    mark.place(box, target, {animate: animate && last !== target});
    lastBox = key;
    last = target;
  }
  const observer = new MutationObserver(records => {
    if (records.some(record => record.target === node || (record.target instanceof HTMLElement && record.target.parentElement === node && record.target.matches("button")))) place();
  });
  observer.observe(node, {subtree: true, attributes: true, attributeFilter: ["class"], childList: true});
  const resize = new ResizeObserver(() => place(false));
  resize.observe(node);
  const snap = () => mark.settle();
  const root = new MutationObserver(snap);
  root.observe(document.documentElement, {attributes: true, attributeFilter: ["data-l-reduce", "data-design"]});
  window.addEventListener("blur", snap);
  document.addEventListener("visibilitychange", snap);
  place(false);
  return {
    destroy() {
      observer.disconnect();
      resize.disconnect();
      root.disconnect();
      window.removeEventListener("blur", snap);
      document.removeEventListener("visibilitychange", snap);
      mark.settle();
      fill.remove();
    },
  };
}
