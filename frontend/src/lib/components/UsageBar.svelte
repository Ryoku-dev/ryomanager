<script lang="ts">
  let { value, total, label }: { value: number; total: number; label: string } = $props();
  const fraction = $derived(total > 0 ? Math.max(0, Math.min(1, value / total)) : 0);
</script>

<div
  class="l-blade l-blade-progress"
  role="meter"
  aria-label={label}
  aria-valuemin="0"
  aria-valuemax="100"
  aria-valuenow={Math.round(100 * fraction)}
  style:--l-fraction={fraction}
></div>

<style>
  .l-blade {
    width: 100%;
  }
  .l-blade::after {
    transition: width var(--lithic-motion-field) var(--chisel);
  }
</style>
