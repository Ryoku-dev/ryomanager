<script lang="ts">
  let { id }: { id: string } = $props();
</script>

<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
  {#if id === "cpu"}
    <rect x="6" y="6" width="12" height="12" rx="1"/>
    <rect x="9" y="9" width="6" height="6" rx=".5"/>
    <path d="M9 3v3m6-3v3M9 18v3m6-3v3M3 9h3m-3 6h3m12-6h3m-3 6h3"/>
  {:else if id === "memory"}
    <rect x="3" y="7" width="18" height="10" rx="1"/>
    <path d="M6 10h3v4H6zm6 0h3v4h-3zm6 0v4M6 17v2m4-2v2m4-2v2m4-2v2"/>
  {:else if id.startsWith("disk:")}
    <path d="M3 14 6 5h12l3 9v5H3zM3 14h18M16 16.5h2"/>
  {:else if id === "network:other"}
    <path d="M3 8h17m-4-4 4 4-4 4M21 16H4m4-4-4 4 4 4"/>
  {:else if id.startsWith("network:")}
    <path d="M4 5h16v11h-4v3H8v-3H4zM8 5v4m4-4v4m4-4v4"/>
  {:else if id.startsWith("gpu:")}
    <rect x="3" y="5" width="18" height="14" rx="1"/>
    <circle cx="10" cy="12" r="4"/><path d="M17 9v6M7 19v2m4-2v2M1 8v8"/>
  {:else if id === "energy"}
    <path d="m13 2-8 12h6l-1 8 9-12h-7z"/>
  {:else}
    <path d="M9 15V5a3 3 0 0 1 6 0v10a5 5 0 1 1-6 0zM12 8v10"/>
  {/if}
</svg>
