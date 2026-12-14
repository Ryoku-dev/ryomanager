<script lang="ts">
  import { onMount } from "svelte";
  import { slide } from "svelte/transition";
  import {
    BlockAddress,
    ConnectionProgram,
    CutConnection,
    EndProcess,
    LookUpAddress,
    UnblockAddress,
  } from "../../../../wailsjs/go/main/App";
  import type { main } from "../../../../wailsjs/go/models";
  import Confirm from "../../components/Confirm.svelte";
  import { unfold } from "../../motion";
  import { address, host, level } from "./connections";

  let {
    connection,
    blocked,
    inspect,
    close,
    changed,
  }: {
    connection: main.Connection;
    blocked: string[];
    inspect: (owner: main.Owner) => void;
    close: () => void;
    changed: (blocked?: string[]) => void;
  } = $props();

  let program = $state<main.ConnectionDetail>();
  let registry = $state<main.AddressDetail>();
  let working = $state("");
  let error = $state("");
  let done = $state("");
  let ending = $state<HTMLElement>();

  const owner = $derived(connection.owner);
  const listening = $derived(["Listening", "Bound"].includes(connection.state));
  const remote = $derived(address(connection.remote));
  const outside = $derived(!listening && connection.reach !== "this computer");
  const isBlocked = $derived(blocked.includes(remote));
  const time = (ms: number) => (ms ? new Date(ms).toLocaleString(undefined, { dateStyle: "medium", timeStyle: "short" }) : "");
  const facts = $derived(
    [
      ["Program file", program?.exe],
      ["Installed by", program && (program.package || "Not from a package manager")],
      ["Command", program?.command],
      ["Account", program?.user],
      ["Started by", program?.parents.join(" ← ")],
      ["Running since", program && time(program.started)],
      ["File changed", program && time(program.changed)],
    ].filter(([, value]) => value) as [string, string][],
  );

  onMount(() => {
    if (owner)
      ConnectionProgram(owner.pid, owner.startTime).then(
        (detail) => (program = detail),
        (e) => (error = String(e)),
      );
  });

  async function act(text: string, work: () => Promise<string | void>) {
    if (working) return;
    working = text;
    error = done = "";
    try {
      done = (await work()) ?? "";
    } catch (e) {
      error = String(e);
    } finally {
      working = "";
    }
  }
  const lookUp = () =>
    act("Asking the address registry…", async () => {
      registry = await LookUpAddress(remote);
    });
  const cut = () =>
    act("Cutting the connection…", async () => {
      await CutConnection(connection.protocol, connection.local, connection.remote);
      changed();
      return "The connection is cut. A running program may open it again; block the address to stop that.";
    });
  const block = () =>
    act(isBlocked ? "Unblocking…" : "Blocking…", async () => {
      const list = await (isBlocked ? UnblockAddress(remote) : BlockAddress(remote));
      changed(list);
      return list.includes(remote) ? remote + " is blocked for every program until you restart." : remote + " is allowed again.";
    });
  const end = () =>
    act("Ending the program…", async () => {
      await EndProcess(owner!.pid, owner!.startTime, level(connection) === "alert");
      changed();
      return owner!.name + " was told to stop.";
    });
</script>

<div class="inspector-scroll">
  <div class="inspector-head head">
    <div>
      <strong>{owner?.name ?? "Another account’s program"}</strong>
      <small>{owner ? "PID " + owner.pid + " · " : ""}{connection.protocol} · {connection.state}</small>
    </div>
    <button class="inspector-close l-icon-plaque l-quiet l-small" data-back onclick={close} aria-label="Close details">
      <span class="l-glyph" aria-hidden="true">close</span>
    </button>
  </div>

  {#each connection.findings as finding}<p class="finding {finding.level}">{finding.text}</p>{/each}

  <div class="controls actions">
    {#if outside && connection.protocol.startsWith("TCP")}
      <button class="l-plaque l-danger-line" disabled={!!working} onclick={cut}>Cut connection</button>
    {/if}
    {#if outside}
      <button class="l-plaque l-line" class:l-danger-line={!isBlocked} disabled={!!working} onclick={block}>
        {isBlocked ? "Unblock address" : "Block address"}
      </button>
    {/if}
    {#if owner}
      <button
        class="l-plaque l-line"
        class:l-danger-line={level(connection) === "alert"}
        disabled={!!working}
        onclick={(e) => (ending = e.currentTarget)}
      >
        End program
      </button>
      <button class="l-plaque l-line" onclick={() => inspect(owner)}>Show process <span class="ornament" aria-hidden="true">→</span></button>
    {/if}
  </div>
  {#if working}<p class="said" role="status" transition:slide={unfold()}>{working}</p>{/if}
  {#if done}<p class="said" role="status" transition:slide={unfold()}>{done}</p>{/if}
  {#if error}<p class="message" role="alert" transition:slide={unfold()}>{error}</p>{/if}

  <h3>Where it goes</h3>
  <dl>
    <dt>This computer</dt>
    <dd>{connection.local}</dd>
    {#if !listening}
      <dt>Other side</dt>
      <dd>{host(connection.remote)}</dd>
    {/if}
    {#if registry}
      {#each [["Run by", registry.owner], ["Network", registry.network], ["Country", registry.country], ["Names", registry.names?.join(", ")], ["Report abuse to", registry.contact]].filter(([, v]) => v) as [label, value]}
        <dt>{label}</dt>
        <dd>{value}</dd>
      {/each}
    {/if}
  </dl>
  {#if connection.reach === "internet" && !registry}
    <button class="l-plaque l-line" disabled={!!working} onclick={lookUp}>Find out who runs it</button>
    <small class="muted">Sends only this address to the public address registry.</small>
  {/if}

  {#if facts.length}
    <h3>The program</h3>
    <dl>
      {#each facts as [label, value]}
        <dt>{label}</dt>
        <dd>{value}</dd>
      {/each}
    </dl>
  {:else if !owner}
    <p class="said">It belongs to another account or to the system, so its details are hidden from yours.</p>
  {/if}
</div>

{#if ending && owner}
  <Confirm
    opener={ending}
    title={"End " + owner.name + "?"}
    detail="The program stops and unsaved work in it is lost. Every connection it holds closes."
    action="End program"
    accept={() => {
      ending = undefined;
      void end();
    }}
    cancel={() => (ending = undefined)}
  />
{/if}

<style>
  .head {
    display: flex;
    align-items: start;
    justify-content: space-between;
    gap: 13px;
  }
  .head div {
    min-width: 0;
  }
  .finding {
    position: relative;
    margin-top: 13px;
    padding: 2px 0 2px 13px;
    color: var(--ryo-signal);
    border-left: 3px solid currentColor;
  }
  .finding.alert {
    color: var(--ryo-alert);
  }
  .actions {
    margin-top: 13px;
  }
  .said {
    padding-top: 13px;
  }
  .message {
    padding-inline: 0;
  }
  h3 {
    margin: 21px 0 8px;
    font: 500 14px/20px var(--ryo-ui);
  }
  dl {
    display: grid;
    grid-template-columns: max-content minmax(0, 1fr);
    gap: 8px 13px;
    margin: 0 0 13px;
  }
  dt {
    color: var(--ryo-ink-muted);
    font: 400 13px/18px var(--ryo-ui);
  }
  dd {
    margin: 0;
    overflow-wrap: anywhere;
    font: 400 12px/18px var(--ryo-mono);
  }
  .muted {
    margin-top: 8px;
  }
</style>
