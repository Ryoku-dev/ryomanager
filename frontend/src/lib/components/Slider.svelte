<script lang="ts">
  let {
    label,
    value = $bindable(0),
    min,
    max,
    step,
    text,
  }: { label: string; value: number; min: number; max: number; step: number; text: string } = $props();
  const fraction = $derived(max > min ? (value - min) / (max - min) : 0);
</script>

<span class="l-slider-field" style:--l-value={fraction}>
  <input
    class="l-slider"
    type="range"
    aria-label={label}
    aria-valuetext={text}
    data-l-value-text={text}
    {min}
    {max}
    {step}
    bind:value
  />
  <span class="l-slider-rail"><span class="l-slider-fill"></span><span class="l-slider-handle"></span></span>
</span>

<style>
  .l-slider-field {
    width: 100%;
  }
</style>
