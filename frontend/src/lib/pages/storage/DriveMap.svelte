<script lang="ts">
  import type { main } from "../../../../wailsjs/go/models";
  import { formatBytes } from "../performance/format";
  import { driveName, regionKey, regionName } from "./drives";

  let {
    disk,
    selected = "",
    choose,
  }: { disk: main.Disk; selected?: string; choose?: (region: main.Region) => void } = $props();

  function arrows(event: KeyboardEvent) {
    const step = { ArrowRight: 1, ArrowLeft: -1 }[event.key];
    if (!step) return;
    event.preventDefault();
    const list = [...(event.currentTarget as HTMLElement).querySelectorAll<HTMLButtonElement>("button")];
    const next = list[(list.indexOf(event.target as HTMLButtonElement) + step + list.length) % list.length];
    next.focus();
    next.click();
  }
</script>

<div class="map" role="radiogroup" tabindex="-1" aria-label={"Volumes on " + driveName(disk)} onkeydown={arrows}>
  {#each disk.regions as region (regionKey(disk, region))}
    {@const current = selected === regionKey(disk, region)}
    <button
      type="button"
      role="radio"
      class="l-cut region {region.kind}"
      aria-checked={current}
      tabindex={current || !selected ? 0 : -1}
      disabled={!choose}
      style:flex-grow={region.size / disk.size}
      onclick={() => choose?.(region)}
    >
      {#if region.used}<i class="used" style:--used={region.used / region.size}></i>{/if}
      <b>{regionName(region)}</b>
      <small>{formatBytes(region.size)}{region.fs ? " · " + region.fs : ""}</small>
    </button>
  {/each}
</div>

<style>
  .map {
    display: flex;
    gap: 4px;
    margin-block: 13px 8px;
  }
  .region {
    position: relative;
    flex: 0 1 96px;
    min-width: 0;
    height: 68px;
    padding: 8px 13px;
    overflow: hidden;
    text-align: left;
    isolation: isolate;
    --l-fill: var(--lithic-field);
    --l-stroke: var(--ryo-line);
    --l-stroke-width: 1px;
    transition: flex-grow var(--lithic-motion-navigate) var(--chisel);
  }
  .region:enabled:hover {
    --l-stroke: var(--ryo-line-strong);
  }
  .region[aria-checked="true"] {
    --l-stroke: var(--lithic-gold);
    --l-stroke-width: 2px;
  }
  .region:disabled {
    opacity: 1;
  }
  b,
  small {
    display: block;
    overflow: hidden;
    white-space: nowrap;
    text-overflow: ellipsis;
  }
  b {
    font: 500 14px/20px var(--ryo-ui);
  }
  small {
    color: var(--ryo-ink-muted);
    font: 400 var(--ryo-11)/18px var(--ryo-mono);
  }
  .used {
    position: absolute;
    inset: var(--l-stroke-width);
    z-index: -1;
    border-radius: inherit;
    background: linear-gradient(var(--ryo-tint10) 0 0) 0 / calc(100% * var(--used)) 100% no-repeat;
  }
  :global(:root[data-engraved]) .used {
    --c: var(--l-inner-tl);
    clip-path: polygon(
      var(--c) 0,
      calc(100% - var(--c)) 0,
      100% var(--c),
      100% calc(100% - var(--c)),
      calc(100% - var(--c)) 100%,
      var(--c) 100%,
      0 calc(100% - var(--c)),
      0 var(--c)
    );
  }
  .free {
    --l-fill: transparent;
    color: var(--ryo-ink-muted);
    background-image: var(--ryo-hatch-ink) !important;
  }
</style>
