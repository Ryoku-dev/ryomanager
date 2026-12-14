<script lang="ts">
  let { id }: { id: string } = $props();
  // Code 39, narrow and wide elements as in the Ryoku Settings colophon.
  const patterns = [
    0x109, 0x49, 0x148, 0x19, 0x118, 0x58, 0x0d, 0x10c, 0x4c, 0x1c, 0x103, 0x43, 0x142, 0x13, 0x112, 0x52, 0x07, 0x106,
    0x46, 0x16, 0x181, 0xc1, 0x1c0, 0x91, 0x190, 0xd0, 0x94,
  ];
  function barcode(value: string) {
    let bars = "",
      x = 0;
    for (const ch of "*" + value.toUpperCase() + "*") {
      const pattern = patterns["ABCDEFGHIJKLMNOPQRSTUVWXYZ*".indexOf(ch)];
      for (let j = 8; j >= 0; j--) {
        const width = pattern & (1 << j) ? 3 : 1;
        if (j % 2 === 0) bars += "M" + x + " 0h" + width + "v9h-" + width + "Z";
        x += width;
      }
      x++;
    }
    return bars;
  }
</script>

<span class="page-code ornament" aria-hidden="true">
  <svg width={(id.length + 2) * 16} height="9"><path d={barcode(id)} fill="currentColor" /></svg>
  {id}
</span>

<style>
  .page-code {
    display: grid;
    gap: 2px;
    letter-spacing: calc(1.5px * var(--ryo-track));
    text-transform: var(--ryo-caps);
  }
</style>
