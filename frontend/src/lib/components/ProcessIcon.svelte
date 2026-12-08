<script module lang="ts">
  import { invoke } from "../backend";

  const icons = new Map<string, string | null>();
  const pending = new Map<string, Promise<string | null>>();

  async function fetchIcon(key: string) {
    if (icons.has(key)) return icons.get(key) ?? null;
    let request = pending.get(key);
    if (!request) {
      request = invoke<string | null>("app_icon", { key }).catch(() => null);
      pending.set(key, request);
    }
    const result = await request;
    icons.set(key, result);
    pending.delete(key);
    return result;
  }
</script>

<script lang="ts">
  interface Props {
    iconKey?: string | null;
    name?: string;
    kind?: "app" | "unit" | "kernel";
    size?: "row" | "large";
  }

  let {
    iconKey = null,
    name = "",
    kind = "app",
    size = "row",
  }: Props = $props();

  let icon = $state<string | null>(null);
  let session = $derived(/^(user@|session-)/.test(name));

  $effect(() => {
    const requested = iconKey;
    icon = null;
    if (!requested) return;

    let cancelled = false;
    fetchIcon(requested).then((value) => {
      if (!cancelled && iconKey === requested) icon = value;
    });
    return () => {
      cancelled = true;
    };
  });
</script>

<span class="process-icon" class:large={size === "large"} aria-hidden="true">
  {#if icon}
    <img src={icon} alt="" onerror={() => icon = null} />
  {:else if kind === "kernel"}
    <svg class="process-fallback" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">
      <rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 3v3m6-3v3M9 18v3m6-3v3M3 9h3m-3 6h3m12-6h3m-3 6h3M9 12h6"/>
    </svg>
  {:else if kind === "unit" && !session}
    <svg class="process-fallback" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">
      <path d="m12 3 9 5-9 5-9-5 9-5Zm-9 9 9 5 9-5M3 16l9 5 9-5"/>
    </svg>
  {:else}
    <span class="distro-fallback"></span>
    <svg class="process-fallback generic-fallback" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">
      <rect x="3" y="5" width="18" height="14" rx="2"/><path d="m7 9 3 3-3 3m6 0h4"/>
    </svg>
  {/if}
</span>
