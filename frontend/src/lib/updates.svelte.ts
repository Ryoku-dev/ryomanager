import { CheckUpdate, Update, Version } from "../../wailsjs/go/main/App";
import type { main } from "../../wailsjs/go/models";

// Keep the transaction alive if the reader visits another page during authentication.
export const updates = $state({
  version: "",
  status: null as main.PackageStatus | null,
  pending: "",
  cancelled: false,
  error: "",
  installed: "",
});

export async function check(install = false) {
  if (updates.pending) return;
  updates.pending = install ? "Waiting for authorisation and installing…" : "Checking for updates…";
  updates.error = "";
  updates.cancelled = false;
  try {
    updates.version ||= await Version();
    updates.status = await (install ? Update() : CheckUpdate());
    if (install) updates.installed = updates.status.version;
    else if (updates.installed !== updates.status.version) updates.installed = "";
  } catch (error) {
    const message = String(error).replace(/^Error: /, "");
    if (install && message === "update cancelled") {
      updates.cancelled = true;
    } else {
      updates.error = message;
      updates.status = null;
    }
  } finally {
    updates.pending = "";
  }
}
