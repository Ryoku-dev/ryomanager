<script lang="ts">
  let { label, name, checked = $bindable(false) }: { label: string; name?: string; checked: boolean } = $props();
</script>

<button
  type="button"
  class="l-toggle"
  role="switch"
  aria-label={name}
  aria-checked={checked}
  onchange={(event) => (checked = event.currentTarget.getAttribute("aria-checked") === "true")}
>
  {label}
</button>
