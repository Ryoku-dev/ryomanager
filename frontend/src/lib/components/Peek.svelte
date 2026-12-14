<script lang="ts">
  import { onMount, tick } from "svelte";

  let target = $state<HTMLElement>();
  let panel: HTMLDivElement;
  let visible = $state(false);
  let x = $state(0);
  let y = $state(0);
  let timer = 0;
  let grace = 0;
  let copy = $state("");
  let label = $state("");
  let glyph = $state("");

  function hide() {
    clearTimeout(timer);
    clearTimeout(grace);
    target = undefined;
    visible = false;
  }
  async function show(anchor: HTMLElement) {
    if (!anchor.isConnected || document.querySelector("dialog[open], .l-popover[data-l-open]")) return;
    copy = anchor.dataset.peek ?? "";
    if (!copy) return;
    label = anchor.dataset.name ?? "";
    glyph = anchor.dataset.glyph ?? "info";
    await tick();
    if (target !== anchor) return;
    const bounds = anchor.getBoundingClientRect();
    const sidebar = anchor.closest(".index")?.getBoundingClientRect();
    const width = panel.offsetWidth,
      height = panel.offsetHeight;
    const left = sidebar ? sidebar.right + 4 : bounds.left;
    x = Math.max(8, Math.min(left, innerWidth - width - 8));
    y = Math.max(
      8,
      Math.min(
        innerHeight - height - 8,
        sidebar
          ? bounds.top + (bounds.height - height) / 2
          : bounds.bottom + height + 8 < innerHeight
            ? bounds.bottom + 4
            : bounds.top - height - 4,
      ),
    );
    visible = true;
  }
  function enter(event: Event) {
    const anchor = (event.target as Element)?.closest?.<HTMLElement>("[data-peek]");
    if (!anchor || anchor === target || !anchor.dataset.peek) return;
    clearTimeout(grace);
    clearTimeout(timer);
    target = anchor;
    timer = window.setTimeout(() => show(anchor), visible ? 0 : 480);
  }
  function leave(event: FocusEvent | PointerEvent) {
    if (!target || target.contains(event.relatedTarget as Node | null)) return;
    clearTimeout(timer);
    grace = window.setTimeout(hide, 90);
  }
  onMount(() => {
    document.addEventListener("pointerover", enter);
    document.addEventListener("focusin", enter);
    document.addEventListener("pointerout", leave);
    document.addEventListener("focusout", leave);
    document.addEventListener("scroll", hide, true);
    document.addEventListener("pointerdown", hide, true);
    window.addEventListener("resize", hide);
    window.addEventListener("blur", hide);
    window.addEventListener("keydown", hide, true);
    return () => {
      hide();
      document.removeEventListener("pointerover", enter);
      document.removeEventListener("focusin", enter);
      document.removeEventListener("pointerout", leave);
      document.removeEventListener("focusout", leave);
      document.removeEventListener("scroll", hide, true);
      document.removeEventListener("pointerdown", hide, true);
      window.removeEventListener("resize", hide);
      window.removeEventListener("blur", hide);
      window.removeEventListener("keydown", hide, true);
    };
  });
</script>

<div class="peek" aria-hidden="true" bind:this={panel} class:visible style:left={x + "px"} style:top={y + "px"}>
  <div class="l-cut">
    {#if label}<b><span class="l-glyph">{glyph}</span>{label}</b>{/if}
    <p>{copy}</p>
  </div>
</div>

<style>
  .peek {
    position: fixed;
    z-index: 910;
    pointer-events: none;
    width: max-content;
    max-width: min(300px, calc(100vw - 16px));
    opacity: 0;
    translate: -8px 0;
    transition:
      opacity var(--lithic-motion-effects) var(--out-cubic),
      translate var(--lithic-motion-select) var(--out-cubic);
    filter: drop-shadow(var(--peek-shadow, 0 2px 4px rgb(0 0 0 / 0.2)));
  }
  .visible {
    opacity: 1;
    translate: none;
  }
  .l-cut {
    padding: 13px;
    --l-fill: var(--lithic-paint-tooltip);
    --l-stroke: var(--lithic-paint-tooltip-stroke);
    --l-cut: var(--lithic-corner-tooltip);
    color: var(--lithic-paint-tooltip-ink);
    --l-stroke-width: var(--lithic-size-hairline);
  }
  :global([data-engraved]) .peek {
    --peek-shadow: 2px 4px 0 var(--lithic-scrim);
  }
  :global([data-engraved]) .l-cut {
    --l-fill: var(--ryo-paper);
    --l-cut: var(--lithic-cut-mid);
  }
  b {
    display: flex;
    align-items: center;
    gap: 8px;
    font-weight: 500;
    margin-bottom: 4px;
  }
  :global(:root:not([data-engraved])) :is(p, .l-glyph) {
    color: inherit;
  }
  .l-glyph {
    color: var(--ryo-signal);
    font-size: 16px;
  }
  p {
    font: var(--ryo-note);
    overflow-wrap: anywhere;
    display: -webkit-box;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 6;
    line-clamp: 6;
    overflow: hidden;
  }
</style>
