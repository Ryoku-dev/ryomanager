// Draws every page in all four styles and fails when text overlaps, is cut off or leaves its box.
import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { createServer } from "vite";

const browser = ["chromium", "chromium-browser", "google-chrome-stable"].find(
  (name) => !spawnSync(name, ["--version"]).error,
);
const bridge = readFileSync(new URL("test/bridge.js", import.meta.url), "utf8");

// Runs in the browser, next to one frame for each style and size.
async function inspect() {
  const pause = (ms) => new Promise((done) => setTimeout(done, ms));
  const pages = ["Overview", "Performance", "Processes", "History", "Connections", "Open files"];
  pages.push("Services", "Startup", "Storage", "Power", "About");
  // what to press on a page once it is open, one look after the other
  const presses = {
    Performance: [1, 2, 3, 4, 5, 6, 7].map((n) => [".resources .l-menu-item", n]),
    Processes: [[".group-row", 0]],
    Connections: [[".line", 0]],
    Startup: [[".rule .l-line", 0]],
    Storage: [
      [".page-head .l-segment", 1],
      [".page-head .l-segment", 2],
      [".app .line", 0],
    ],
  };

  function faults(root) {
    const found = new Set();
    const texts = [];
    const walker = root.createTreeWalker(root.body, NodeFilter.SHOW_TEXT);
    while (walker.nextNode()) {
      const node = walker.currentNode;
      const parent = node.parentElement;
      const text = node.data.trim().slice(0, 40);
      if (!text || parent.closest(".l-glyph, .measure, [popover], script, style, svg, dialog:not([open])")) continue;
      if (!parent.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
      const range = root.createRange();
      range.selectNodeContents(node);
      const holder = parent.closest("button, .row, .l-cut, .page, body");
      for (const line of range.getClientRects()) {
        let { left, right, top, bottom } = line;
        let cut = false;
        for (let el = parent; el && el !== root.body; el = el.parentElement) {
          const style = getComputedStyle(el);
          const box = el.getBoundingClientRect();
          if (style.overflowX !== "visible") {
            // what a scroller or an ellipsis hides is meant to be hidden
            const meant = /auto|scroll/.test(style.overflowX) || style.textOverflow === "ellipsis";
            if (!meant && (left < box.left - 1 || right > box.right + 1)) cut = true;
            left = Math.max(left, box.left);
            right = Math.min(right, box.right);
          }
          if (style.overflowY !== "visible") {
            top = Math.max(top, box.top);
            bottom = Math.min(bottom, box.bottom);
          }
          if (style.position === "fixed") break;
        }
        if (right - left < 1 || bottom - top < 1) continue;
        if (cut) found.add(`cut off: "${text}"`);
        const box = holder.getBoundingClientRect();
        const tall = holder.matches("button") && (top < box.top - 1 || bottom > box.bottom + 1);
        if (tall || left < box.left - 1 || right > box.right + 1) found.add(`leaves its box: "${text}"`);
        texts.push({
          node,
          text,
          left,
          right,
          top,
          bottom,
          layer: parent.closest("dialog, .section-header, .process-header"),
        });
      }
    }
    texts.forEach((a, i) => {
      for (const b of texts.slice(i + 1)) {
        const wide = Math.min(a.right, b.right) - Math.max(a.left, b.left);
        const high = Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top);
        // line boxes touch by a few pixels without the letters doing so
        if (wide > 2 && high > 5 && a.node !== b.node && a.layer === b.layer)
          found.add(`"${a.text}" overlaps "${b.text}"`);
      }
    });
    return [...found];
  }

  async function walk(design, [width, height]) {
    const frame = document.createElement("iframe");
    frame.style.cssText = `width:${width}px;height:${height}px;border:0`;
    frame.src = `/?design=${design}&app`;
    document.body.append(frame);
    const query = (selector) => frame.contentDocument.querySelectorAll(selector);
    for (let i = 0; i < 600 && !query(".index [data-name]").length; i++) await pause(100);
    await pause(1500);
    const out = [];
    const look = (name) =>
      faults(frame.contentDocument).forEach((fault) => out.push(`${design} ${width} ${name}: ${fault}`));
    for (const page of pages) {
      query(`.index [data-name="${page}"]`)[0].click();
      await pause(400);
      look(page);
      for (const [selector, n] of presses[page] ?? []) {
        const button = query(`.page ${selector}`)[n];
        if (!button) {
          out.push(`${design} ${width} ${page}: nothing to press at ${selector} ${n}`);
          continue;
        }
        button.click();
        await pause(400);
        look(`${page}, ${button.textContent.trim().slice(0, 20)}`);
        query("dialog[open]").forEach((dialog) => dialog.close());
        await pause(50);
      }
    }
    if (frame.contentDocument.documentElement.dataset.lithicDesign !== design)
      out.push(`${design}: the style did not arrive`);
    frame.remove();
    return out;
  }

  const found = [];
  for (const size of [
    [1280, 860],
    [820, 700],
  ])
    found.push(
      ...(await Promise.all(["lithic", "material", "adwaita", "fluent"].map((design) => walk(design, size)))).flat(),
    );
  await fetch("/faults", { method: "POST", body: JSON.stringify(found) });
}

test(
  "text stays whole and inside its box in every style",
  { skip: !browser && "needs Chromium", timeout: 180_000 },
  async () => {
    let report;
    const faults = new Promise((done) => (report = done));
    const server = await createServer({
      logLevel: "error",
      server: { port: 0, strictPort: false, hmr: false, watch: null },
      plugins: [
        {
          name: "layout-test",
          configureServer(vite) {
            vite.middlewares.use((request, response, next) => {
              if (request.url === "/faults") {
                let body = "";
                request.on("data", (part) => (body += part));
                request.on("end", () => (response.end(), report(JSON.parse(body))));
              } else if (request.url === "/walk") {
                response.setHeader("content-type", "text/html");
                response.end(
                  `<!doctype html><body><script>(${inspect})().catch((error) => fetch("/faults", {method: "POST", body: JSON.stringify([String(error.stack)])}))</script>`,
                );
              } else next();
            });
          },
          transformIndexHtml: () => [
            {
              tag: "script",
              injectTo: "head-prepend",
              children: `${bridge}\nwindow.desktop.design = new URLSearchParams(location.search).get("design");`,
            },
          ],
        },
      ],
    });
    await server.listen();
    const profile = mkdtempSync(join(tmpdir(), "ryomanager-layout-"));
    const child = spawn(
      browser,
      [
        "--headless",
        "--disable-gpu",
        // a build container has no user namespaces for Chromium's own sandbox
        ...(process.env.CI ? ["--no-sandbox", "--disable-dev-shm-usage"] : []),
        "--window-size=1400,1000",
        `--user-data-dir=${profile}`,
        `${server.resolvedUrls.local[0]}walk`,
      ],
      { stdio: "ignore" },
    );
    const gone = new Promise((done) => child.once("exit", done).once("error", done));
    try {
      const early = gone.then(() => assert.fail(`${browser} closed before it finished`));
      assert.deepEqual(await Promise.race([faults, early]), []);
    } finally {
      child.kill();
      await gone;
      await server.close();
      rmSync(profile, { recursive: true, force: true, maxRetries: 5 });
    }
  },
);
