<script lang="ts">
  import { onMount } from "svelte";
  import { watchAppearance } from "./lib/appearance";
  import { hideDialog } from "./vendor/lithic/web/lithic.js";
  import { present, dismissible, revealSections, guardOverlays } from "./lib/motion";
  import Peek from "./lib/components/Peek.svelte";
  import Navigation from "./lib/components/Navigation.svelte";
  import PageCode from "./lib/components/PageCode.svelte";
  import { pages, ordinal, type Page } from "./lib/navigation";
  import { EventsOn, Quit } from "../wailsjs/runtime/runtime";
  import { StartPage } from "../wailsjs/go/main/App";
  import { invoke } from "./lib/backend";
  import ProcessesPage from "./lib/pages/ProcessesPage.svelte";
  import PerformancePage from "./lib/pages/PerformancePage.svelte";
  import SystemPage from "./lib/pages/SystemPage.svelte";
  import AboutPage from "./lib/pages/AboutPage.svelte";
  import ConnectionsPage from "./lib/pages/ConnectionsPage.svelte";
  import FilesPage from "./lib/pages/FilesPage.svelte";
  import ServicesPage from "./lib/pages/ServicesPage.svelte";
  import StartupPage from "./lib/pages/StartupPage.svelte";
  import { updates } from "./lib/updates.svelte";
  import StoragePage, { sections as storageTabs, type Tab } from "./lib/pages/StoragePage.svelte";
  import PowerPage from "./lib/pages/PowerPage.svelte";
  import HistoryPage from "./lib/pages/HistoryPage.svelte";
  import type { History, ProcessRef, Series, Snapshot } from "./lib/types";

  type Interval = "live" | "minute" | "three";

  const historyLimit = 60;
  const intervals: Record<Interval, number> = { live: 1000, minute: 60_000, three: 180_000 };

  let snapshot = $state<Snapshot | null>(null);
  let page = $state<Page>("system");
  let section = $derived(pages.find((entry) => entry.id === page)!);
  let resource = $state("cpu");
  let storage = $state<ReturnType<typeof StoragePage>>();
  let storageTab = $state<Tab>("drives");
  let filePath = $state("");
  let stage: HTMLDivElement;
  let drawer: HTMLDialogElement;
  let menuButton: HTMLButtonElement;
  const openDrawer = () => present(drawer, { opener: menuButton });
  let indexNav: ReturnType<typeof Navigation>;
  let drawerNav: ReturnType<typeof Navigation>;
  let progress = $state(0);
  // Outside Lithic the bar names the page only once its own heading has scrolled away.
  let scrolled = $state(false);
  let updateReady = $derived(Boolean(updates.status?.update));
  let displayError = $state("");
  const positions = new Map<Page, number>();
  let currentTime = $derived(
    snapshot ? new Date(snapshot.timestampMs).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" }) : "",
  );

  function back(event: KeyboardEvent) {
    if (
      event.defaultPrevented ||
      event.isComposing ||
      !(event.key === "Escape" || (event.altKey && event.key === "ArrowLeft"))
    )
      return;
    const overlay = document.querySelector<HTMLElement>(".l-popover[data-l-open], dialog[open]:not(.drawer)");
    if (overlay) {
      if (event.key === "ArrowLeft") {
        event.preventDefault();
        overlay.dispatchEvent(new KeyboardEvent("keydown", { key: "Escape", bubbles: true, cancelable: true }));
      }
      return;
    }
    event.preventDefault();
    const nav = drawer.open ? drawerNav : indexNav;
    if (nav.back()) return;
    const input = document.activeElement;
    if (input instanceof HTMLInputElement) {
      if (input.value) {
        input.value = "";
        input.dispatchEvent(new Event("input", { bubbles: true }));
      } else input.blur();
      return;
    }
    if (drawer.open) {
      hideDialog(drawer);
      return;
    }
    const sub = stage.querySelector<HTMLButtonElement>("button[data-back]:not(:disabled)");
    if (sub) {
      sub.click();
      return;
    }
    if (page === "storage" && storage?.back()) return;
    if (page === "system") Quit();
    else {
      navigate("system");
      stage.focus({ preventScroll: true });
    }
  }

  function keyboard(event: KeyboardEvent) {
    if (
      event.defaultPrevented ||
      event.isComposing ||
      document.querySelector("dialog[open]:not(.drawer),.l-popover[data-l-open]")
    )
      return;
    if (event.altKey && /^[0-9a]$/i.test(event.key)) {
      event.preventDefault();
      indexNav.reset();
      drawerNav.reset();
      navigate(event.key.toLowerCase() === "a" ? "about" : pages[Number(event.key)].id);
    } else if (
      (event.ctrlKey && (event.key === "k" || (event.key === "f" && page !== "processes"))) ||
      (event.key === "/" && !(event.target instanceof HTMLInputElement))
    ) {
      event.preventDefault();
      if (drawer.open || window.matchMedia("(max-width: 879px)").matches) {
        if (!drawer.open) openDrawer();
        drawerNav.focusSearch();
      } else indexNav.focusSearch();
    }
  }

  function navigate(next: Page) {
    hideDialog(drawer);
    if (next === page) return;
    positions.set(page, stage.querySelector(".page")?.scrollTop ?? 0);
    displayError = "";
    if (next !== "files") filePath = "";
    page = next;
    progress = 0;
    scrolled = false;
  }

  // "storage/apps", as Ryoku Settings and the launcher pass it.
  function openLink(link: string) {
    const [id, tab] = link.split("/");
    const target = pages.find((entry) => entry.id === id);
    if (!target) return;
    storageTab = storageTabs.find((entry) => entry.id === tab)?.id ?? storageTab;
    navigate(target.id);
  }

  function stageScroll(node: HTMLElement) {
    const content = node.querySelector(".page");
    if (!content) return;
    revealSections(content);
    const track = () => {
      progress = content.scrollTop / Math.max(1, content.scrollHeight - content.clientHeight);
      scrolled = content.scrollTop > 48;
    };
    content.scrollTop = positions.get(page) ?? 0;
    track();
    content.addEventListener("scroll", track);
    return { destroy: () => content.removeEventListener("scroll", track) };
  }

  function openResource(id: string) {
    resource = id;
    navigate("performance");
  }
  let interval = $state<Interval>("live");
  let selectedGroupKey = $state<string | null>(null);
  let selectedProcess = $state<ProcessRef | null>(null);
  let error = $state("");
  let scheduleRevision = $state(0);

  let history = $state<History>({
    cpu: [],
    cpuUser: [],
    cpuSystem: [],
    cores: [],
    memory: [],
    swap: [],
    disks: {},
    networks: {},
    gpus: {},
    batteryPower: [],
    thermals: {},
    selectedGroup: [],
    selectedProcess: [],
  });

  function normalizeSnapshot(next: Snapshot): Snapshot {
    return {
      ...next,
      cpu: {
        ...next.cpu,
        cores: next.cpu?.cores ?? [],
        caches: next.cpu?.caches ?? [],
      },
      disks: (next.disks ?? []).map((disk) => ({
        ...disk,
        mounts: disk.mounts ?? [],
      })),
      networks: (next.networks ?? []).map((network) => ({
        ...network,
        ipv4: network.ipv4 ?? [],
        ipv6: network.ipv6 ?? [],
      })),
      gpus: next.gpus ?? [],
      thermal: {
        hotspot: next.thermal?.hotspot ?? null,
        sensors: next.thermal?.sensors ?? [],
      },
      groups: (next.groups ?? []).map((group) => ({
        ...group,
        windows: group.windows ?? [],
        members: (group.members ?? []).map((member) => ({
          ...member,
          windows: member.windows ?? [],
        })),
      })),
    };
  }

  const append = (series: Series, value: number | null) => [...series, value].slice(-historyLimit);
  const pad = (length: number): Series => Array(Math.min(historyLimit, length)).fill(null);

  function appendSnapshot(next: Snapshot) {
    const previousLength = history.cpu.length;
    const memoryPercent = next.memory.total > 0 ? (next.memory.used / next.memory.total) * 100 : 0;
    const swapPercent = next.memory.swapTotal > 0 ? (next.memory.swapUsed / next.memory.swapTotal) * 100 : 0;
    const coreCount = Math.max(history.cores.length, next.cpu.cores.length);
    const cores = Array.from({ length: coreCount }, (_, index) =>
      append(history.cores[index] ?? pad(previousLength), next.cpu.cores[index]?.usage ?? null),
    );

    const disks: History["disks"] = {};
    const diskNames = new Set([...Object.keys(history.disks), ...next.disks.map((disk) => disk.name)]);
    for (const name of diskNames) {
      const prior = history.disks[name] ?? {
        active: pad(previousLength),
        read: pad(previousLength),
        write: pad(previousLength),
      };
      const disk = next.disks.find((candidate) => candidate.name === name);
      disks[name] = {
        active: append(prior.active, disk?.activePercent ?? null),
        read: append(prior.read, disk?.readRate ?? null),
        write: append(prior.write, disk?.writeRate ?? null),
      };
    }

    const networks: History["networks"] = {};
    const networkNames = new Set([...Object.keys(history.networks), ...next.networks.map((network) => network.name)]);
    for (const name of networkNames) {
      const prior = history.networks[name] ?? { rx: pad(previousLength), tx: pad(previousLength) };
      const network = next.networks.find((candidate) => candidate.name === name);
      networks[name] = { rx: append(prior.rx, network?.rxRate ?? null), tx: append(prior.tx, network?.txRate ?? null) };
    }

    const gpus: History["gpus"] = {};
    const gpuIndexes = new Set([...Object.keys(history.gpus).map(Number), ...next.gpus.map((gpu) => gpu.index)]);
    for (const index of gpuIndexes) {
      const prior = history.gpus[index] ?? {
        usage: pad(previousLength),
        memory: pad(previousLength),
        encoder: pad(previousLength),
        decoder: pad(previousLength),
      };
      const gpu = next.gpus.find((candidate) => candidate.index === index);
      gpus[index] = {
        usage: append(prior.usage, gpu?.usage ?? null),
        memory: append(prior.memory, gpu?.memoryUsage ?? null),
        encoder: append(prior.encoder, gpu?.encoder ?? null),
        decoder: append(prior.decoder, gpu?.decoder ?? null),
      };
    }

    const thermals: History["thermals"] = {};
    const sensorIds = new Set([...Object.keys(history.thermals), ...next.thermal.sensors.map((sensor) => sensor.id)]);
    for (const id of sensorIds) {
      const sensor = next.thermal.sensors.find((candidate) => candidate.id === id);
      thermals[id] = append(history.thermals[id] ?? pad(previousLength), sensor?.temperature ?? null);
    }

    const selectedGroup = selectedGroupKey ? next.groups.find((group) => group.key === selectedGroupKey) : null;
    const selectedMember =
      selectedGroup && selectedProcess
        ? selectedGroup.members.find(
            (member) => member.pid === selectedProcess?.pid && member.startTime === selectedProcess?.startTime,
          )
        : null;

    history = {
      cpu: append(history.cpu, next.cpu.usage),
      cpuUser: append(history.cpuUser, next.cpu.user),
      cpuSystem: append(history.cpuSystem, next.cpu.system),
      cores,
      memory: append(history.memory, memoryPercent),
      swap: append(history.swap, swapPercent),
      disks,
      networks,
      gpus,
      batteryPower: append(history.batteryPower, next.energy.batteryPower),
      thermals,
      selectedGroup: selectedGroupKey ? append(history.selectedGroup, selectedGroup?.cpu ?? null) : [],
      selectedProcess: selectedProcess ? append(history.selectedProcess, selectedMember?.cpu ?? null) : [],
    };
  }

  function appendGap() {
    const mapSeries = <T extends Record<string, Series>>(record: T) =>
      Object.fromEntries(Object.entries(record).map(([key, series]) => [key, append(series, null)])) as T;

    history = {
      cpu: append(history.cpu, null),
      cpuUser: append(history.cpuUser, null),
      cpuSystem: append(history.cpuSystem, null),
      cores: history.cores.map((series) => append(series, null)),
      memory: append(history.memory, null),
      swap: append(history.swap, null),
      disks: Object.fromEntries(
        Object.entries(history.disks).map(([key, series]) => [
          key,
          {
            active: append(series.active, null),
            read: append(series.read, null),
            write: append(series.write, null),
          },
        ]),
      ),
      networks: Object.fromEntries(
        Object.entries(history.networks).map(([key, series]) => [
          key,
          {
            rx: append(series.rx, null),
            tx: append(series.tx, null),
          },
        ]),
      ),
      gpus: Object.fromEntries(
        Object.entries(history.gpus).map(([key, series]) => [
          key,
          {
            usage: append(series.usage, null),
            memory: append(series.memory, null),
            encoder: append(series.encoder, null),
            decoder: append(series.decoder, null),
          },
        ]),
      ),
      batteryPower: append(history.batteryPower, null),
      thermals: mapSeries(history.thermals),
      selectedGroup: selectedGroupKey ? append(history.selectedGroup, null) : [],
      selectedProcess: selectedProcess ? append(history.selectedProcess, null) : [],
    };
  }

  async function refresh() {
    try {
      const next = normalizeSnapshot(await invoke<Snapshot>("snapshot"));
      snapshot = next;
      appendSnapshot(next);
      error = "";
    } catch (cause) {
      appendGap();
      error = String(cause);
    }
  }

  function changeInterval(next: Interval) {
    if (interval === next) return;
    interval = next;
    scheduleRevision++;
  }

  function changeSelection(groupKey: string | null, process: ProcessRef | null) {
    const changed =
      selectedGroupKey !== groupKey ||
      selectedProcess?.pid !== process?.pid ||
      selectedProcess?.startTime !== process?.startTime;
    selectedGroupKey = groupKey;
    selectedProcess = process;
    if (!changed) return;
    const group = groupKey ? snapshot?.groups.find((candidate) => candidate.key === groupKey) : null;
    const member =
      group && process
        ? group.members.find((candidate) => candidate.pid === process.pid && candidate.startTime === process.startTime)
        : null;
    history = {
      ...history,
      selectedGroup: group ? [group.cpu] : [],
      selectedProcess: member ? [member.cpu] : [],
    };
  }

  async function inspectOwner(owner: ProcessRef) {
    await refresh();
    const group = snapshot?.groups.find((g) =>
      g.members.some((m) => m.pid === owner.pid && m.startTime === owner.startTime),
    );
    if (!group) {
      reportError("That process has exited. Refresh the list to see current owners.");
      return;
    }
    changeSelection(group.key, { pid: owner.pid, startTime: owner.startTime });
    navigate("processes");
  }

  function openProcess(key: string, member?: ProcessRef) {
    changeSelection(key, member ?? null);
    navigate("processes");
  }

  function reportError(message: string) {
    displayError = message;
  }

  onMount(() => {
    const stopAppearance = watchAppearance();
    const unguard = guardOverlays();
    void StartPage().then(openLink);
    const stopLinks = EventsOn("page", openLink);
    window.addEventListener("keydown", back, true);
    const narrow = matchMedia("(max-width: 879px)");
    const returnToIndex = () => {
      if (!narrow.matches) hideDialog(drawer);
    };
    narrow.addEventListener("change", returnToIndex);
    let stopped = false;
    let timer = 0;
    let nextDue = Date.now();
    let seenRevision = scheduleRevision;

    async function tick() {
      if (stopped) return;
      const now = Date.now();
      if (seenRevision !== scheduleRevision) {
        seenRevision = scheduleRevision;
        nextDue = now;
      }
      const period = intervals[interval];
      if (now >= nextDue) {
        const due = Math.floor((now - nextDue) / period) + 1;
        for (let index = 1; index < Math.min(historyLimit + 1, due); index++) appendGap();
        nextDue += due * period;
        if (document.visibilityState === "visible") await refresh();
        else appendGap();
      }
      if (!stopped) timer = window.setTimeout(tick, Math.min(1000, Math.max(100, nextDue - Date.now())));
    }

    tick();
    return () => {
      narrow.removeEventListener("change", returnToIndex);
      stopAppearance();
      unguard();
      stopLinks();
      window.removeEventListener("keydown", back, true);
      stopped = true;
      window.clearTimeout(timer);
    };
  });
</script>

<svelte:head><title>RyoManager</title></svelte:head>

<svelte:window onkeydown={keyboard} />

<div class="app-shell">
  <div class="index">
    <Navigation bind:this={indexNav} {page} {snapshot} {history} {navigate} inspect={openProcess} {updateReady} />
  </div>
  <dialog class="l-dialog l-drawer l-cut drawer" bind:this={drawer} use:dismissible aria-label="Manager navigation">
    <button class="close l-icon-plaque l-quiet" aria-label="Close navigation" onclick={() => hideDialog(drawer)}>
      <span class="l-glyph" aria-hidden="true">close</span>
    </button>
    <Navigation bind:this={drawerNav} {page} {snapshot} {history} {navigate} inspect={openProcess} {updateReady} />
  </dialog>
  <main class="main l-cut">
    <div class="registration-sheet ornament" aria-hidden="true"><i></i><i></i><i></i><i></i></div>
    <header class="masthead">
      <button
        class="menu l-icon-plaque l-quiet"
        bind:this={menuButton}
        aria-label="Open navigation"
        aria-haspopup="dialog"
        onclick={openDrawer}
      >
        <span class="l-glyph" aria-hidden="true">menu</span>
      </button>
      <b class="ornament">§ {ordinal(pages.indexOf(section))}</b>
      <span class="where" class:shown={scrolled}>{section.title}</span><small class="gloss ornament" lang="ja">{section.gloss}</small>
      <span class="place ornament">P {ordinal(pages.indexOf(section) + 1)}/{ordinal(pages.length)}</span>
      <span class="host ornament">{snapshot?.system.hostname ?? ""}</span>
      <time class="ornament">{currentTime}</time>
      <button class="close l-icon-plaque l-quiet" aria-label="Close RyoManager" onclick={() => Quit()}>
        <span class="l-glyph" aria-hidden="true">close</span>
      </button>
      <div class="ruler ornament" aria-hidden="true">
        <i style:left={"calc(" + progress * 100 + "% - " + progress * 24 + "px)"}></i>
      </div>
    </header>
    {#if error || displayError}
      <div class="error-strip" role="alert">
        {displayError || error}<button
          class="l-icon-plaque l-quiet l-small"
          onclick={() => {
            displayError = "";
            error = "";
          }}
          aria-label="Dismiss error"
        >
          <span class="l-glyph" aria-hidden="true">close</span>
        </button>
      </div>
    {/if}
    <div class="stage" tabindex="-1" bind:this={stage}>
      {#key page}
        <div class="page-stage" use:stageScroll>
          {#if page === "processes"}
            <ProcessesPage
              {snapshot}
              {history}
              {interval}
              {selectedGroupKey}
              {selectedProcess}
              onIntervalChange={changeInterval}
              onSelectionChange={changeSelection}
              onError={reportError}
            />
          {:else if page === "about"}
            <AboutPage />
          {:else if page === "connections"}
            <ConnectionsPage inspect={inspectOwner} />
          {:else if page === "files"}
            <FilesPage inspect={inspectOwner} initialPath={filePath} />
          {:else if page === "storage"}
            <StoragePage
              bind:this={storage}
              bind:tab={storageTab}
              {openResource}
              inspect={(path) => {
                filePath = path;
                navigate("files");
              }}
            />
          {:else if page === "power"}
            <PowerPage {snapshot} {openResource} />
          {:else if page === "services"}
            <ServicesPage />
          {:else if page === "startup"}
            <StartupPage />
          {:else if page === "history"}
            <HistoryPage />
          {:else if page === "performance"}
            <PerformancePage {snapshot} {history} bind:selected={resource} onOpenProcess={openProcess} />
          {:else}
            <SystemPage {snapshot} {history} {openResource} {openProcess} {navigate} />
          {/if}
        </div>
      {/key}
    </div>
    <footer class="colophon ornament">
      <span>
        {snapshot
          ? snapshot.processCount + " processes · " + intervals[interval] / 1000 + " s refresh"
          : "Collecting readings…"}
      </span>
      <small class="gloss" lang="ja">力と美のために</small><PageCode id={page} />
    </footer>
  </main>
</div>

<Peek />
