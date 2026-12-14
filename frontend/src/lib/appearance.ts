import Lithic, { styleOf } from "../vendor/lithic/web/lithic.js";
import { DESIGNS } from "../vendor/lithic/web/palette.js";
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
  const design = DESIGNS.includes(look.design ?? "") ? look.design! : "lithic";
  const palette = look.palette ?? { source: "signature", roles: {} };
  const follow = look.colours === "wallpaper" && palette.source !== "signature";
  // "smart" is light or dark by the wallpaper, so Ryoku's own colours ask the surface it made.
  const [r, g, b] = (palette.roles.surface ?? "#000000").match(/[\da-f]{2}/gi)!.map((v) => parseInt(v, 16));
  const smart = 0.299 * r + 0.587 * g + 0.114 * b > 127.5 ? "light" : "dark";
  (Lithic.setReduce as (value: boolean | null) => unknown)(look.reduce === true);
  // The library would paint its own colours with the style, so the desktop's go on after it.
  Lithic.setDesign(design);
  Lithic.applyRoles(
    Lithic.rolesFromPalette(palette, {
      mode: follow ? "follow" : look.mode === "light" || look.mode === "dark" ? look.mode : smart,
      contrast: look.contrast === "high" ? "high" : "standard",
      tint: look.tint === "low" || look.tint === "medium" ? look.tint : "off",
      design,
    }),
    root,
  );
  root.toggleAttribute("data-engraved", styleOf(root).look.engraved);
  root.toggleAttribute("data-hide-gloss", look.gloss === false);
  const mark = look.distroIcon;
  if (mark && /^data:image\/(svg\+xml|png);base64,[A-Za-z0-9+/=]+$/.test(mark)) {
    root.style.setProperty("--distro-mark", 'url("' + mark + '")');
    root.setAttribute("data-distro-mark", "");
  } else {
    root.style.removeProperty("--distro-mark");
    root.removeAttribute("data-distro-mark");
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
  return () => {
    stopped = true;
    window.clearTimeout(timer);
  };
}
