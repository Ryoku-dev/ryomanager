<script lang="ts">
  import { onMount, type Snippet } from "svelte";
  import { hideDialog } from "../../vendor/lithic/web/lithic.js";
  import { dismissible, present } from "../motion";
  import Field from "./Field.svelte";

  let {
    title,
    detail,
    action,
    accept,
    cancel,
    opener,
    danger = true,
    ready = true,
    requiredName = "",
    children,
  }: {
    title: string;
    detail: string;
    action: string;
    accept: () => void;
    cancel: () => void;
    opener?: HTMLElement;
    danger?: boolean;
    /** The form in the dialog is filled in. */
    ready?: boolean;
    /** Must be typed before a loss that nothing can undo. */
    requiredName?: string;
    children?: Snippet;
  } = $props();
  let dialog: HTMLDialogElement;
  let typed = $state("");
  const id = $props.id();
  const allowed = $derived(ready && (!requiredName || typed.trim() === requiredName));

  onMount(() => {
    present(dialog, { opener });
    return () => {
      if (dialog.open) hideDialog(dialog, "cancel");
    };
  });
  function enter(event: KeyboardEvent) {
    if (event.key !== "Enter" || !(event.target instanceof HTMLInputElement) || !allowed) return;
    event.preventDefault();
    hideDialog(dialog, "accept");
  }
</script>

<dialog
  bind:this={dialog}
  class="l-cut l-dialog"
  use:dismissible
  aria-labelledby={id}
  aria-describedby={id + "-detail"}
  onkeydown={enter}
  onclose={() => (dialog.returnValue === "accept" && allowed ? accept() : cancel())}
>
  <h2 {id} class="l-dialog-title">{title}</h2>
  <div class="l-dialog-body">
    <p id={id + "-detail"}>{detail}</p>
    {#if children}<div class="form">{@render children()}</div>{/if}
    {#if requiredName}
      <div class="form"><Field label={`Type ${requiredName} to confirm`} bind:value={typed} /></div>
    {/if}
  </div>
  <div class="l-dialog-actions">
    <button class="l-plaque l-quiet" data-l-dialog-close="cancel">Cancel</button>
    <button
      class="l-plaque"
      class:l-danger={danger}
      class:l-gold={!danger}
      disabled={!allowed}
      data-l-dialog-close="accept"
    >
      {action}
    </button>
  </div>
</dialog>

<style>
  p {
    overflow-wrap: anywhere;
  }
  .l-dialog .l-dialog-body {
    max-height: 60vh;
  }
  .form {
    display: grid;
    gap: 21px;
    margin-top: 21px;
  }
</style>
