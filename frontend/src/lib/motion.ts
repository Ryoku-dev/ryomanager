import tokens from "../vendor/lithic/web/tokens.js";
import { drawer, curve, curves, clipPath } from "../vendor/lithic/web/spatial.js";
import { showDialog, hideDialog, reducedMotion, liquidMark, styleOf } from "../vendor/lithic/web/lithic.js";

// Only Lithic lets a panel bend as it opens, so only it gets the bending curve.
function opening(node: Element) {
  const { look, motion } = styleOf(node);
  return { engraved: look.engraved, motion, easing: look.engraved ? curves.open : curve(motion.curve) };
}

export function glide(node: HTMLElement, selector: string) {
  const fill = document.createElement("span");
  fill.className = "selection-fill";
  fill.setAttribute("aria-hidden", "true");
  node.prepend(fill);
  const reduced = () => document.hidden || reducedMotion(node);
  const vertical = node.matches("nav, .events");
  const mark = liquidMark(fill, { vertical, reduced });
  let last: Element | null = null;
  let lastBox = "";
  function place(animate = true) {
    const target = node.querySelector<HTMLElement>(selector);
    fill.hidden = !target;
    if (!target) {
      last = null;
      lastBox = "";
      return;
    }
    const box = { x: target.offsetLeft, y: target.offsetTop, width: target.offsetWidth, height: target.offsetHeight };
    const key = JSON.stringify(box);
    if (target === last && key === lastBox) return;
    mark.place(box, target, { animate: animate && last !== target });
    if (vertical && node.clientHeight && animate && last !== target) {
      if (box.y < node.scrollTop) node.scrollTop = box.y;
      if (box.y + box.height > node.scrollTop + node.clientHeight)
        node.scrollTop = box.y + box.height - node.clientHeight;
    }
    lastBox = key;
    last = target;
  }
  const observer = new MutationObserver((records) => {
    if (
      records.some(
        (record) =>
          record.target === node ||
          (record.target instanceof HTMLElement &&
            record.target.parentElement === node &&
            record.target.matches("button")),
      )
    )
      place();
  });
  observer.observe(node, { subtree: true, attributes: true, attributeFilter: ["class"], childList: true });
  const resize = new ResizeObserver(() => place(false));
  resize.observe(node);
  const snap = () => mark.settle();
  const root = new MutationObserver(snap);
  root.observe(document.documentElement, {
    attributes: true,
    attributeFilter: ["data-l-reduce", "data-lithic-design"],
  });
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

export const present = showDialog as (dialog: HTMLDialogElement, opts: { opener?: HTMLElement }) => void;

// Wails pages mount after Lithic's initial scan for static dialog elements.
export function dismissible(dialog: HTMLDialogElement) {
  const cancel = (event: Event) => {
    event.preventDefault();
    hideDialog(dialog, "cancel");
  };
  const backdrop = (event: MouseEvent) => {
    if (event.target !== dialog) return;
    const { left, right, top, bottom } = dialog.getBoundingClientRect();
    if (event.clientX < left || event.clientX > right || event.clientY < top || event.clientY > bottom) cancel(event);
  };
  dialog.addEventListener("cancel", cancel);
  dialog.addEventListener("click", backdrop);
  return {
    destroy() {
      dialog.removeEventListener("cancel", cancel);
      dialog.removeEventListener("click", backdrop);
    },
  };
}

export function revealSections(page: Element) {
  if (reducedMotion(page)) return;
  const groups = page.querySelectorAll(
    ":scope > :is(.machine,.controls,.slab,.list-body,.process-workspace,.readings,.split,.performance-workspace,.perf-drivers,.volumes,.overview)",
  );
  for (const [i, el] of Array.from(groups).slice(0, 5).entries()) {
    (el as HTMLElement).style.setProperty("--reveal-delay", i * 40 + "ms");
    el.classList.add("reveal-section");
  }
}

// WebKit can dispatch click after a cancelled pointerdown, even once the
// top layer has closed. Consume that release before it reaches a page control.
export function guardOverlays() {
  let swallow = false;
  const press = (event: PointerEvent) => {
    const menu = document.querySelector<HTMLElement>(".l-popover[data-l-open]");
    const target = event.target as Element;
    swallow =
      !!document.querySelector(".l-dialog[data-l-closing],.l-dialog[data-l-morph]") ||
      (!!menu &&
        !menu.contains(target) &&
        target.closest<HTMLElement>("[data-l-popover]")?.dataset.lPopover !== menu.id);
  };
  const click = (event: MouseEvent) => {
    if (swallow && event.detail) {
      event.preventDefault();
      event.stopImmediatePropagation();
    }
    swallow = false;
  };
  const key = (event: KeyboardEvent) => {
    if (event.key !== "Tab") return;
    const menu = document.querySelector<HTMLElement>(".l-popover[data-l-open]");
    if (!menu) return;
    event.preventDefault();
    menu.dispatchEvent(new KeyboardEvent("keydown", { key: "Escape", bubbles: true, cancelable: true }));
  };
  window.addEventListener("pointerdown", press, true);
  window.addEventListener("click", click, true);
  window.addEventListener("keydown", key, true);
  return () => {
    window.removeEventListener("pointerdown", press, true);
    window.removeEventListener("click", click, true);
    window.removeEventListener("keydown", key, true);
  };
}

// The list beside the panel follows --open, so both move as one and nothing
// jumps when the panel is gone.
export function panel(node: HTMLElement) {
  const host = node.parentElement!;
  const { engraved, motion, easing } = opening(node);
  let last = 0;
  let bend = 1;
  host.style.removeProperty("--open");
  host.classList.remove("sliding");
  return {
    duration: reducedMotion(node) ? 0 : motion.drawerIn,
    easing,
    tick: (value: number) => {
      if (value !== last) bend = value < last ? -1 : 1;
      last = value;
      host.classList.toggle("sliding", value !== 1);
      if (value === 1) host.style.removeProperty("--open");
      else host.style.setProperty("--open", String(value));
      node.style.clipPath =
        value === 1 || reducedMotion(node)
          ? ""
          : !engraved
            ? `inset(0 0 0 ${(1 - value) * 100}%)`
            : clipPath(
                drawer(
                  node.offsetWidth,
                  node.offsetHeight,
                  value,
                  bend,
                  tokens.cut.large,
                  tokens.size.drawerCrest,
                  "right",
                ),
              );
    },
  };
}

/** Options for Svelte's slide, at the kit's pace and off when motion is reduced. */
export const unfold = () => {
  const root = document.documentElement;
  const { motion, easing } = opening(root);
  return { duration: reducedMotion(root) ? 0 : motion.field, easing };
};

export function countUp(node: HTMLElement, value: string) {
  let frame = 0;
  const initial = value.match(/^([0-9]+(?:\.[0-9]+)?)(.*)$/);
  const show = (next: string) => {
    node.textContent = next;
  };
  const stop = () => cancelAnimationFrame(frame);
  show(value);
  if (initial && !reducedMotion(node)) {
    const started = performance.now();
    const precision = initial[1].split(".")[1]?.length ?? 0;
    const step = (now: number) => {
      const t = Math.min(1, Math.max(0, (now - started) / 640));
      if (t === 1 || reducedMotion(node) || document.hidden) {
        show(value);
        return;
      }
      show((Number(initial[1]) * (1 - (1 - t) ** 3)).toFixed(precision) + initial[2]);
      frame = requestAnimationFrame(step);
    };
    frame = requestAnimationFrame(step);
  }
  return {
    update(next: string) {
      stop();
      show(next);
    },
    destroy: stop,
  };
}
