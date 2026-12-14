<script lang="ts">
  import { onMount } from "svelte";
  import { Plate } from "../../../wailsjs/go/main/App";

  let { about = false }: { about?: boolean } = $props();
  let mask = $state("");
  onMount(() => {
    let active = true;
    void Plate(about)
      .then(async (src) => {
        if (!src) return;
        const photo = new Image();
        photo.src = src;
        await photo.decode();
        if (!active) return;
        const canvas = document.createElement("canvas");
        canvas.width = 200;
        canvas.height = 125;
        const context = canvas.getContext("2d");
        if (!context) return;
        const scale = Math.max(200 / photo.width, 125 / photo.height);
        const w = photo.width * scale,
          h = photo.height * scale;
        context.drawImage(photo, (200 - w) / 2, (125 - h) / 2, w, h);
        const pixels = context.getImageData(0, 0, 200, 125);
        const threshold = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
        for (let i = 0; i < 200 * 125; i++) {
          const cell = (i % 4) + (Math.floor(i / 200) % 4) * 4;
          pixels.data[i * 4 + 3] = pixels.data[i * 4] > (threshold[cell] + 0.5) * 16 ? 255 : 0;
        }
        context.putImageData(pixels, 0, 0);
        mask = canvas.toDataURL();
      })
      .catch(() => {});
    return () => {
      active = false;
    };
  });
</script>

{#if mask}
  <figure class="ornament">
    <b class="gloss" lang="ja">{about ? "概要" : "機体"}</b>
    <div style:mask-image={"url(" + mask + ")"}></div>
    <figcaption>
      {about ? "Farnese Atlas · R. De Martino · Public domain" : "Colossus of Constantine · Daderot · CC0"}
    </figcaption>
  </figure>
{/if}

<style>
  figure {
    margin: 0;
    position: relative;
    width: clamp(200px, 20vw, 270px);
    flex: none;
    margin-left: 34px;
  }
  div {
    aspect-ratio: 1.6;
    background: var(--lithic-fg2);
    mask-size: 100% 100%;
    image-rendering: pixelated;
    animation: develop 1100ms var(--chisel);
  }
  @keyframes develop {
    from {
      opacity: 0;
    }
  }
  b {
    position: absolute;
    left: -30px;
    writing-mode: vertical-rl;
    color: var(--lithic-fg2);
    font: 500 18px var(--ryo-jp);
    letter-spacing: calc(5px * var(--ryo-track));
  }
  b::before {
    content: "";
    display: inline-block;
    height: 21px;
    margin-bottom: 8px;
    border-left: 1px solid var(--ryo-signal);
  }
  figcaption {
    margin-top: 4px;
    font-size: var(--ryo-10);
    color: var(--lithic-fg3);
    text-align: right;
  }
  @media (max-width: 1050px) {
    figure {
      display: none;
    }
  }
</style>
