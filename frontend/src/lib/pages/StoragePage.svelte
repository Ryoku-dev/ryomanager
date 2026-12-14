<script lang="ts" module>
  export const sections = [
    { id: "drives", label: "Drives" },
    { id: "folders", label: "Folders" },
    { id: "apps", label: "Apps" },
  ] as const;
  export type Tab = (typeof sections)[number]["id"];
</script>

<script lang="ts">
  import Segments from "../components/Segments.svelte";
  import AppList from "./storage/AppList.svelte";
  import Drives from "./storage/Drives.svelte";
  import FolderUsage from "./storage/FolderUsage.svelte";

  let {
    tab = $bindable("drives"),
    openResource,
    inspect,
  }: { tab?: Tab; openResource: (id: string) => void; inspect: (path: string) => void } = $props();
  let folder = $state("");

  export function back() {
    if (tab === "drives") return false;
    tab = "drives";
    return true;
  }
</script>

<section class="page reading">
  <header class="page-head">
    <div>
      <h1>Storage</h1>
      <p>Arrange drives, find what fills them and manage apps.</p>
    </div>
    <Segments
      label="Storage view"
      choices={sections}
      value={tab}
      choose={(id) => {
        folder = "";
        tab = id;
      }}
    />
  </header>
  {#key tab}
    <div class="volumes">
      {#if tab === "folders"}
        <FolderUsage {inspect} initialPath={folder} />
      {:else if tab === "apps"}
        <AppList />
      {:else}
        <Drives
          {openResource}
          {inspect}
          scan={(path) => {
            folder = path;
            tab = "folders";
          }}
        />
      {/if}
    </div>
  {/key}
</section>

<style>
  .volumes {
    animation: section-in var(--ryo-move) var(--chisel);
  }
</style>
