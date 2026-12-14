<script lang="ts">
  let {
    label,
    value = $bindable(""),
    help = "",
    error = "",
    placeholder = "",
    maxlength,
    inputmode,
    mono = false,
    change,
  }: {
    label: string;
    value: string;
    help?: string;
    error?: string;
    placeholder?: string;
    maxlength?: number;
    inputmode?: "decimal" | "text";
    mono?: boolean;
    change?: () => void;
  } = $props();
</script>

<label class="l-field" data-error={error ? "" : undefined}>
  <span class="l-field-label">{label}</span>
  <span class="l-field-control l-cut">
    <input
      class="l-text-field"
      class:mono
      type="text"
      autocomplete="off"
      spellcheck="false"
      aria-invalid={!!error}
      {placeholder}
      {maxlength}
      {inputmode}
      bind:value
      onchange={change}
    />
  </span>
  {#if error || help}<span class="l-field-help">{error || help}</span>{/if}
</label>

<style>
  .l-field,
  .l-field-control,
  .l-text-field {
    width: 100%;
  }
  .mono {
    font-family: var(--ryo-mono);
    font-size: 13px;
  }
</style>
