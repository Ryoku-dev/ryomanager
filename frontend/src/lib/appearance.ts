import Lithic from "../vendor/lithic/web/lithic.js";
import { Appearance } from "../../wailsjs/go/main/App";

type Look = {
  distroIcon?: string;
  design?: string;
  colours?: string;
  contrast?: string;
  tint?: string;
  mode?: string;
  reduce?: boolean;
  gloss?: boolean;
  palette?: { source: string; roles: Record<string, string> };
};

let previous = "";

export function applyAppearance(look: Look) {
  const root = document.documentElement;
  const design = ["lithic", "material", "adwaita", "fluent"].includes(look.design ?? "") ? look.design! : "lithic";
  const palette = look.palette ?? { source: "signature", roles: {} };
  const surface = palette.roles.surface;
  const light = look.mode === "light" || (look.mode !== "dark" && surface && (
    0.299 * parseInt(surface.slice(1, 3), 16) + 0.587 * parseInt(surface.slice(3, 5), 16) + 0.114 * parseInt(surface.slice(5, 7), 16)
  ) > 127.5);
  const follow = look.colours === "wallpaper" && palette.source !== "signature";
  const roles = Lithic.rolesFromPalette(palette, {
    mode: follow ? "follow" : light ? "light" : "dark",
    contrast: look.contrast === "high" ? "high" : "standard",
    tint: design === "lithic" && (look.tint === "low" || look.tint === "medium") ? look.tint : "off",
  });
  root.dataset.design = design;
  const mark = look.distroIcon;
  if (mark && /^data:image\/(svg\+xml|png);base64,[A-Za-z0-9+/=]+$/.test(mark)) {
    root.style.setProperty("--distro-mark", 'url("' + mark + '")');
    root.setAttribute("data-distro-mark", "");
  } else {
    root.style.removeProperty("--distro-mark");
    root.removeAttribute("data-distro-mark");
  }
  root.toggleAttribute("data-light", Boolean(light));
  root.toggleAttribute("data-hide-gloss", look.gloss === false);
  (Lithic.setReduce as (value: boolean | null) => unknown)(look.reduce === true);
  Lithic.applyRoles(roles, root);
  const wallpaper = palette.roles;
  const storeRoles: Record<string, string | undefined> = {
    "--market-page": wallpaper.surface,
    "--market-rail": wallpaper.surfaceContainerLowest && wallpaper.surface ? "color-mix(in srgb, " + wallpaper.surfaceContainerLowest + " 65%, " + wallpaper.surface + ")" : undefined,
    "--market-card": wallpaper.surfaceContainerLow,
    "--market-raised": wallpaper.surfaceContainer,
    "--market-accent": wallpaper.primary,
    "--market-ink": wallpaper.onSurface,
    "--market-muted": wallpaper.onSurfaceVariant,
  };
  for (const [key, value] of Object.entries(storeRoles)) {
    if (follow && value) root.style.setProperty(key, value);
    else root.style.removeProperty(key);
  }
}

export function watchAppearance() {
  let stopped = false;
  let timer = 0;
  const refresh = async () => {
    try {
      const raw = await Appearance();
      if (!stopped && raw !== previous) {
        applyAppearance(JSON.parse(raw));
        previous = raw;
      }
    } catch {
      // The browser preview has no native bridge.
    } finally {
      if (!stopped) timer = window.setTimeout(refresh, 1000);
    }
  };
  void refresh();
  return () => { stopped = true; window.clearTimeout(timer); };
}
