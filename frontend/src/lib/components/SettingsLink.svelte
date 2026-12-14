<script lang="ts">
  import { OpenSettings } from "../../../wailsjs/go/main/App";
  let {
    page,
    label,
  }: {
    page: "updates" | "power" | "graphics" | "performance" | "users" | "ryoku-apps";
    label: string;
  } = $props();
  let error = $state("");
  let busy = $state(false);

  async function open() {
    error = "";
    busy = true;
    try {
      await OpenSettings(page);
    } catch (e) {
      error = String(e);
    } finally {
      busy = false;
    }
  }
</script>

<button class="l-plaque l-line" disabled={busy} onclick={open}>{label} <span class="ornament" aria-hidden="true">↗</span></button>
{#if error}<small class="message" role="alert">{error}</small>{/if}

<style>
  span {
    margin-left: 5px;
  }
</style>
