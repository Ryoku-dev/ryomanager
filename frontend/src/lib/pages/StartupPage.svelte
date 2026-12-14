<script lang="ts">
  import { onMount } from "svelte";
  import { slide } from "svelte/transition";
  import {
    LaunchChoices,
    SaveStartupCommands,
    SaveVariables,
    SetAutostart,
    StartupApps,
  } from "../../../wailsjs/go/main/App";
  import { main } from "../../../wailsjs/go/models";
  import Confirm from "../components/Confirm.svelte";
  import Field from "../components/Field.svelte";
  import Switch from "../components/Switch.svelte";
  import { unfold } from "../motion";

  type Edit = { kind: "command" | "variable"; index: number; opener: HTMLElement };
  let report = $state<main.StartupReport>();
  let choices = $state.raw<main.LaunchChoice[]>([]);
  let error = $state("");
  let done = $state<{ text: string; undo: () => void }>();
  let busy = $state(false);
  let edit = $state<Edit>();
  let command = $state("");
  let key = $state("");
  let value = $state("");

  const entries = $derived((report?.entries ?? []).filter((e) => !e.foreign));
  const matches = $derived(
    command.trim()
      ? choices
          .filter((c) => c.name.toLowerCase().includes(command.trim().toLowerCase()) && c.command !== command)
          .slice(0, 5)
      : [],
  );
  const named = (text: string) => choices.find((c) => c.command === text)?.name;

  async function load() {
    try {
      report = await StartupApps();
    } catch (e) {
      error = String(e);
    }
  }
  onMount(() => {
    void load();
    LaunchChoices().then(
      (list) => (choices = list ?? []),
      () => {},
    );
  });

  async function run(work: () => Promise<void>) {
    if (busy) return false;
    busy = true;
    error = "";
    done = undefined;
    try {
      await work();
      return true;
    } catch (e) {
      error = String(e);
      return false;
    } finally {
      await load();
      busy = false;
    }
  }
  async function saveCommands(after: string[], undo = "") {
    const before = [...report!.commands];
    if ((await run(() => SaveStartupCommands(before, after))) && undo)
      done = { text: undo + " no longer starts when you sign in.", undo: () => void saveCommands(before) };
  }
  async function saveVariables(after: main.Variable[], undo = "") {
    const before = [...report!.variables];
    if ((await run(() => SaveVariables(before, after))) && undo)
      done = { text: undo + " is no longer set.", undo: () => void saveVariables(before) };
  }
  async function toggle(entry: main.StartupEntry, next: boolean) {
    entry.enabled = next;
    await run(() => SetAutostart(entry.file, next));
  }
  function begin(kind: Edit["kind"], index: number, event: MouseEvent) {
    edit = { kind, index, opener: event.currentTarget as HTMLElement };
    command = report!.commands[index] ?? "";
    key = report!.variables[index]?.key ?? "";
    value = report!.variables[index]?.value ?? "";
  }
  function accept() {
    const { kind, index } = edit!;
    edit = undefined;
    const put = <T,>(list: T[], item: T) =>
      index < list.length ? list.map((old, i) => (i === index ? item : old)) : [...list, item];
    if (kind === "command") void saveCommands(put([...report!.commands], command.trim()));
    else void saveVariables(put([...report!.variables], new main.Variable({ key: key.trim(), value })));
  }
  const without = <T,>(list: T[], index: number) => list.filter((_, i) => i !== index);
</script>

<section class="page reading">
  <header class="page-head">
    <div>
      <h1>Startup</h1>
      <p>Choose what runs when you sign in. Changes apply at the next sign-in.</p>
    </div>
    <button class="l-plaque l-line" disabled={busy} onclick={load}>Refresh</button>
  </header>
  {#if error}<p class="message" role="alert" transition:slide={unfold()}>{error}</p>{/if}
  {#if done}
    {@const { text, undo } = done}
    <div class="controls done" role="status" transition:slide={unfold()}>
      {text}<button class="l-plaque l-line" onclick={undo}>Undo</button>
    </div>
  {/if}

  {#if report?.editable}
    <div class="rule">
      <h2>Your apps</h2>
      <small>{report.commands.length}</small>
      <button
        class="l-plaque l-gold"
        disabled={busy}
        onclick={(e) => begin("command", report!.commands.length, e)}
      >
        Add app
      </button>
    </div>
    <div class="slab l-cut">
      {#each report.commands as text, i (i + text)}
        <div class="row" transition:slide={unfold()}>
          <div><b>{named(text) ?? text.split(" ")[0].split("/").at(-1)}</b><small class="code">{text}</small></div>
          <div class="controls">
            <button class="l-plaque l-line" disabled={busy} onclick={(e) => begin("command", i, e)}>Edit</button>
            <button
              class="l-plaque l-line"
              disabled={busy}
              onclick={() => saveCommands(without(report!.commands, i), named(text) ?? text)}
            >
              Remove
            </button>
          </div>
        </div>
      {:else}<p class="empty">Nothing of yours starts at sign-in.</p>{/each}
    </div>
  {:else if report}
    <p>This window manager has no sign-in list that can be edited here.</p>
  {/if}

  {#if entries.length}
    <div class="rule">
      <h2>Added by apps</h2>
      <small>{entries.filter((e) => e.enabled).length} of {entries.length} on</small>
    </div>
    <div class="slab l-cut">
      {#each entries as entry (entry.file)}
        <div class="row">
          <div><b>{entry.name}</b><small>{entry.source === "User" ? "Your account" : "Every account"}</small></div>
          <Switch
            label={entry.enabled ? "On" : "Off"}
            name={entry.name}
            bind:checked={() => entry.enabled, (next) => toggle(entry, next)}
          />
        </div>
      {/each}
    </div>
  {/if}

  {#if report?.editable}
    <div class="rule">
      <h2>Variables</h2>
      <small>{report.variables.length}</small>
      <button class="l-plaque l-line" disabled={busy} onclick={(e) => begin("variable", report!.variables.length, e)}>
        Add variable
      </button>
    </div>
    <div class="slab l-cut">
      {#each report.variables as item, i (item.key)}
        <div class="row" transition:slide={unfold()}>
          <div><b class="code">{item.key}</b><small class="code">{item.value}</small></div>
          <div class="controls">
            <button class="l-plaque l-line" disabled={busy} onclick={(e) => begin("variable", i, e)}>Edit</button>
            <button
              class="l-plaque l-line"
              disabled={busy}
              onclick={() => saveVariables(without(report!.variables, i), item.key)}
            >
              Remove
            </button>
          </div>
        </div>
      {:else}<p class="empty">Every app gets these when the desktop starts. None are set.</p>{/each}
    </div>
  {/if}
</section>

{#if edit}
  {@const isNew = edit.index >= (edit.kind === "command" ? report!.commands : report!.variables).length}
  <Confirm
    opener={edit.opener}
    danger={false}
    title={(isNew ? "Add " : "Edit ") + (edit.kind === "command" ? "startup app" : "variable")}
    detail={edit.kind === "command"
      ? "Type the name of an installed app, or any command."
      : "Every app sees this variable after the next sign-in."}
    action={isNew ? "Add" : "Save"}
    ready={edit.kind === "command" ? !!command.trim() : /^[A-Za-z_]\w*$/.test(key.trim())}
    {accept}
    cancel={() => (edit = undefined)}
  >
    {#if edit.kind === "command"}
      <Field label="App or command" placeholder="firefox" bind:value={command} />
      {#if matches.length}
        <div class="matches">
          {#each matches as match (match.name + match.command)}
            <button type="button" onclick={() => (command = match.command)}>
              <b>{match.name}</b><small class="code">{match.command}</small>
            </button>
          {/each}
        </div>
      {/if}
    {:else}
      <Field label="Name" placeholder="EDITOR" mono bind:value={key} />
      <Field label="Value" mono bind:value />
    {/if}
  </Confirm>
{/if}

<style>
  .row {
    flex-wrap: wrap;
  }
  .row > div:first-child {
    flex: 1 1 240px;
  }
  .done {
    padding-block: 8px;
  }
  .row .code,
  .code {
    font: 400 12px/18px var(--ryo-mono);
    overflow-wrap: anywhere;
  }
  .matches {
    display: grid;
    margin-top: -13px;
  }
  .matches button {
    padding: 8px 13px;
    text-align: left;
  }
  .matches b,
  .matches small {
    display: block;
  }
  .matches b {
    font: 500 14px/20px var(--ryo-ui);
  }
  .matches small {
    color: var(--ryo-ink-muted);
  }
</style>
