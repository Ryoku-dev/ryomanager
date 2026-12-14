import type { main } from "../../../../wailsjs/go/models";

export const connectionKey = (c: main.Connection) => [c.protocol, c.local, c.remote, c.owner?.pid].join("|");

export function level(c: main.Connection): "alert" | "notice" | "" {
  if (c.findings.some((f) => f.level === "alert")) return "alert";
  return c.findings.length ? "notice" : "";
}

/** An address without its port or brackets. */
export const address = (endpoint: string) =>
  endpoint.slice(0, endpoint.lastIndexOf(":")).replace(/^\[|\]$/g, "");

export const host = (endpoint: string) => (endpoint.endsWith(":0") ? "Any address" : endpoint);
