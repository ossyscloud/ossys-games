// The SDL games on the desktop (components/ossys-games/ports): LinCity-NG, OpenTTD, Doom, Widelands, Quake II, VanillaTD and VanillaRA from /apps/Games.
// Moved from the base's tests/e2e/sdl.spec.ts with the split.
import { existsSync, readdirSync } from "node:fs";
import { expect, test } from "@playwright/test";
import { boot, item, openTerminal, sh, viewer } from "@ossys/test-kit/e2e";

// LinCity-NG (components/ossys-games/ports/lincity-ng), the first game: /apps/Games is a directory of the Filer's like any
// other, and a double-click on !LinCity runs it. The main menu comes up in its window (800 by 544, from its
// !Run), New Game shows the scenarios, and a game is started on a "temperate" map of its own making.
test("LinCity-NG runs from /apps/Games: its main menu, then a new game", async ({ page }) => {
  test.setTimeout(240_000);
  await boot(page);
  await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
  const apps = viewer(page, "/apps");
  await item(apps, "Games").dblclick();
  const games = viewer(page, "/apps/Games");
  await item(games, "!LinCity").dblclick();
  const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-is("lincity-ng 2.14.2")') });
  // SDL opens the window with the game's first frame (it loads its data before that): until then the busy
  // dots show and there is no window; once it is open the dots are gone and it has a picture.
  await expect(page.locator("#busy")).toBeVisible({ timeout: 10_000 });
  await expect(win).toBeVisible({ timeout: 60_000 });
  await expect(page.locator("#busy")).toBeHidden();
  const painted = () => win.locator("canvas").evaluate((el) => {
    const c = el as HTMLCanvasElement;
    const d = c.getContext("2d")!.getImageData(0, 0, c.width, c.height).data;
    let opaque = 0;
    for (let i = 3; i < d.length; i += 4 * 97) if (d[i] === 255) opaque++;
    return opaque > 0;
  });
  await expect.poll(painted, { timeout: 2_000 }).toBe(true);
  // Opened below the viewers, it is moved up to stay out from under the icon bar; it is dragged to the top by its title bar.
  const room = (await page.locator("#windows").boundingBox())!, opened = (await win.boundingBox())!;
  expect(opened.y + opened.height).toBeLessThanOrEqual(room.y + room.height + 1);
  const title = (await win.locator(".titlebar .title").boundingBox())!;
  await page.mouse.move(title.x + title.width / 2, title.y + title.height / 2);
  await page.mouse.down();
  await page.mouse.move(title.x + title.width / 2 + 100, 14, { steps: 5 });
  await page.mouse.up();
  const canvas = win.locator("canvas");
  /** What share of a part of the canvas is near a colour. */
  const share = (x: number, y: number, w: number, h: number, rgb: [number, number, number], by = 40) =>
    canvas.evaluate((c, a) => {
      const d = (c as HTMLCanvasElement).getContext("2d")!.getImageData(a.x, a.y, a.w, a.h).data;
      let near = 0;
      for (let i = 0; i < d.length; i += 4) if (Math.abs(d[i]! - a.rgb[0]) + Math.abs(d[i + 1]! - a.rgb[1]) + Math.abs(d[i + 2]! - a.rgb[2]) < a.by) near++;
      return near / (a.w * a.h);
    }, { x, y, w, h, rgb, by });
  // The main menu: its blue buttons on the right (New Game the second).
  await expect.poll(() => share(560, 240, 160, 20, [41, 41, 200], 60), { timeout: 30_000 }).toBeGreaterThan(0.3);
  const at = (await canvas.boundingBox())!;
  await page.mouse.click(at.x + 640, at.y + 250);
  // The scenarios: grey buttons down the left ("temperate" the third).
  await expect.poll(() => share(300, 205, 130, 10, [223, 223, 223], 20), { timeout: 30_000 }).toBeGreaterThan(0.5);
  await page.mouse.click(at.x + 171, at.y + 212);
  await page.mouse.click(at.x + 666, at.y + 521);
  // The game: the map is made, and the mini-map, bottom right, is mostly land and trees.
  await expect.poll(() => share(600, 310, 180, 180, [40, 110, 20], 90), { timeout: 60_000 }).toBeGreaterThan(0.4);
});

// OpenTTD (components/ossys-games/ports/openttd), the second game, from /apps/Games like LinCity. Its title screen comes up in its
// window (960 by 540, from its !Run) with the main menu over the title game; New Game opens World Generation, where
// both map sizes are set to the smallest (64) from their drop-down lists, and Generate makes the map and starts the
// game. The game runs (the date at the bottom changes as days pass), and a click on the toolbar's last button opens
// its menu. (Positions are in the canvas's pixels, at the game's own interface size.)
test("OpenTTD runs from /apps/Games: its title screen, then a new game on a small map", async ({ page }) => {
  test.setTimeout(300_000);
  await boot(page);
  await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
  await item(viewer(page, "/apps"), "Games").dblclick();
  await item(viewer(page, "/apps/Games"), "!OpenTTD").dblclick();
  const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-is("OpenTTD 15.3")') });
  await expect(win).toBeVisible({ timeout: 60_000 });
  // Opened below the viewers, it is moved up to stay out from under the icon bar; it is dragged to the top by its title bar.
  const room = (await page.locator("#windows").boundingBox())!, opened = (await win.boundingBox())!;
  expect(opened.y + opened.height).toBeLessThanOrEqual(room.y + room.height + 1);
  const title = (await win.locator(".titlebar .title").boundingBox())!;
  await page.mouse.move(title.x + title.width / 2, title.y + title.height / 2);
  await page.mouse.down();
  await page.mouse.move(640, 14, { steps: 5 });
  await page.mouse.up();
  const canvas = win.locator("canvas");
  const share = (x: number, y: number, w: number, h: number, rgb: [number, number, number], by = 30) =>
    canvas.evaluate((c, a) => {
      const d = (c as HTMLCanvasElement).getContext("2d")!.getImageData(a.x, a.y, a.w, a.h).data;
      let near = 0;
      for (let i = 0; i < d.length; i += 4) if (Math.abs(d[i]! - a.rgb[0]) + Math.abs(d[i + 1]! - a.rgb[1]) + Math.abs(d[i + 2]! - a.rgb[2]) < a.by) near++;
      return near / (a.w * a.h);
    }, { x, y, w, h, rgb, by });
  /** A fingerprint of a part of the canvas, to see it change. */
  const print = (x: number, y: number, w: number, h: number) =>
    canvas.evaluate((c, a) => [...(c as HTMLCanvasElement).getContext("2d")!.getImageData(a.x, a.y, a.w, a.h).data].reduce((s, v) => (s * 31 + v) | 0, 0), { x, y, w, h });
  const at = (await canvas.boundingBox())!;
  const click = (x: number, y: number) => page.mouse.click(at.x + x, at.y + y);
  // The main menu: its blue buttons (Exit the last), in the middle. (Loading the base sets and the title game takes a while.)
  await expect.poll(() => share(430, 395, 110, 20, [48, 176, 252]), { timeout: 90_000 }).toBeGreaterThan(0.5);
  await click(480, 147);
  // World Generation: its green Generate button.
  await expect.poll(() => share(270, 377, 420, 20, [52, 156, 92]), { timeout: 30_000 }).toBeGreaterThan(0.6);
  for (const [button, first] of [[[414, 218], [390, 231]], [[483, 218], [455, 231]]] as const) {
    await click(button[0], button[1]);
    await page.waitForTimeout(300);
    await click(first[0], first[1]);
    await page.waitForTimeout(300);
  }
  await click(480, 387);
  // The game: the status bar along the bottom, grey, and its date changing.
  await expect.poll(() => share(140, 530, 680, 8, [131, 133, 131]), { timeout: 90_000 }).toBeGreaterThan(0.5);
  const day = await print(135, 528, 135, 12);
  await expect.poll(() => print(135, 528, 135, 12), { timeout: 30_000 }).not.toBe(day);
  // The toolbar's last button (help and tools) opens its menu below it.
  const below = await print(690, 25, 140, 80);
  await click(817, 11);
  await expect.poll(() => print(690, 25, 140, 80), { timeout: 10_000 }).not.toBe(below);
});

// Chocolate Doom with Freedoom (components/ossys-games/ports/chocolate-doom), the third game: a double-click on !Doom opens its window, after it has cached its sounds,
// (640 by 480, from its !Run) with the title picture, and Escape (a raw key to the game) brings its menu up over it.
test("Doom runs from /apps/Games: its title picture, then a key brings up the menu", async ({ page }) => {
  test.setTimeout(180_000);
  await boot(page);
  await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
  await item(viewer(page, "/apps"), "Games").dblclick();
  await item(viewer(page, "/apps/Games"), "!Doom").dblclick();
  const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-is("Freedoom: Phase 1 - Chocolate Doom 3.1.1")') });
  await expect(win).toBeVisible({ timeout: 90_000 });
  const canvas = win.locator("canvas");
  /** A fingerprint of the middle of the picture, to see it change. */
  const print = () => canvas.evaluate((c) => {
    const el = c as HTMLCanvasElement;
    return [...el.getContext("2d")!.getImageData(Math.floor(el.width / 4), Math.floor(el.height / 4), Math.floor(el.width / 2), Math.floor(el.height / 2)).data].reduce((s, v) => (s * 31 + v) | 0, 0);
  });
  // A picture (not black): the title screen's colours.
  await expect.poll(() => canvas.evaluate((c) => {
    const el = c as HTMLCanvasElement, d = el.getContext("2d")!.getImageData(0, 0, el.width, el.height).data;
    let lit = 0;
    for (let i = 0; i < d.length; i += 4 * 61) if (d[i]! + d[i + 1]! + d[i + 2]! > 60) lit++;
    return lit;
  }), { timeout: 30_000 }).toBeGreaterThan(200);
  const before = await print();
  await canvas.click({ position: { x: 20, y: 20 } });
  await page.keyboard.press("Escape");
  await expect.poll(print, { timeout: 15_000 }).not.toBe(before);
});

// Widelands (components/ossys-games/ports/widelands), drawn by OpenGL ES on WebGL 2, from /apps/Games: its window
// (800 by 600) opens with the first frame of its loading screen, and the picture then changes to the main menu.
// (Chromium only: headless Firefox without an X display has no WebGL 2.)
test("Widelands runs from /apps/Games: its loading screen, then its main menu", async ({ page, browserName }) => {
  test.skip(browserName !== "chromium", "Chromium only");
  test.setTimeout(400_000);
  await boot(page);
  await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
  await item(viewer(page, "/apps"), "Games").dblclick();
  await item(viewer(page, "/apps/Games"), "!Widelands").dblclick();
  const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-is("Widelands 1.3.1 Release")') });
  await expect(win).toBeVisible({ timeout: 120_000 });
  const canvas = win.locator("canvas");
  /** A fingerprint of the middle of the picture, to see it change. */
  const print = () => canvas.evaluate((c) => {
    const el = c as HTMLCanvasElement;
    return [...el.getContext("2d")!.getImageData(el.width / 4, el.height / 4, el.width / 2, el.height / 2).data].reduce((s, v) => (s * 31 + v) | 0, 0);
  });
  // The loading screen: the sunset (lit, not the grey of a window not yet drawn).
  await expect.poll(() => canvas.evaluate((c) => {
    const el = c as HTMLCanvasElement, d = el.getContext("2d")!.getImageData(0, 0, el.width, el.height).data;
    let warm = 0;
    for (let i = 0; i < d.length; i += 4 * 61) if (d[i]! > 180 && d[i]! > d[i + 2]! + 60) warm++;
    return warm;
  }), { timeout: 30_000 }).toBeGreaterThan(100);
  const loading = await print();
  // The main menu replaces it once the game's data is read.
  await expect.poll(print, { timeout: 240_000 }).not.toBe(loading);
});

// Widelands' error box, drawn inside a catch block (built with -ossys-sjlj: under Asyncify, the box's first font, opened by
// FreeType's setjmp, ended the program with status 134). A scenario that is not there: the box, OK, and a clean exit.
test("Widelands shows its error box for a missing scenario and exits cleanly", async ({ page, browserName }) => {
  test.skip(browserName !== "chromium", "Chromium only");
  test.setTimeout(240_000);
  await boot(page);
  const term = await openTerminal(page);
  await sh(page, term, "(APP=/apps/Games/!Widelands /apps/Games/!Widelands/!Run --scenario=/nonexistent/none.wmf; echo exit $? > /tmp/wl.st) &");
  const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-is("Widelands 1.3.1 Release")') });
  await expect(win).toBeVisible({ timeout: 120_000 });
  const told = async () => {
    // (Widelands' window covers the terminal's title bar: it goes behind first.)
    if (await win.isVisible()) await win.getByRole("button", { name: "Send to back" }).click();
    await term.locator(".titlebar .title").click();
    return sh(page, term, "logread -e Widelands | grep -c 'FATAL EXCEPTION'; cat /tmp/wl.st 2>/dev/null");
  };
  await expect.poll(told, { timeout: 120_000, intervals: [3000] }).toMatch(/^[1-9]/);
  // (The box is drawn just after the log says so.)
  await page.waitForTimeout(2000);
  await win.locator(".titlebar .title").click();
  await win.locator("canvas").focus();
  await page.keyboard.press("Enter");
  await expect.poll(told, { timeout: 60_000, intervals: [2000] }).toMatch(/exit 0/);
});

// Yamagi Quake II (components/ossys-games/ports/yquake2): its renderer and game.so loaded by dlopen, drawn by OpenGL ES 3.
// Without the player's data, !Quake2 says what to copy where. With it (the demo's pak0.pak, which no test fetches: put
// it in .cache/quake2/baseq2 or name it in OSSYS_QUAKE2_PAK), uploaded to ~/Quake2/baseq2, it opens its window and draws.
test("Quake II says what data it needs, and with the demo's draws its window", async ({ page }) => {
  test.setTimeout(300_000);
  await boot(page);
  await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
  await item(viewer(page, "/apps"), "Games").dblclick();
  const games = viewer(page, "/apps/Games");
  await item(games, "!Quake2").dblclick();
  await expect(page.locator('.window[data-kind="terminal"] .window-text')).toContainText("Quake II needs its game data", { timeout: 60_000 });
  const pak = process.env.OSSYS_QUAKE2_PAK ?? "/workspace/.cache/quake2/baseq2/pak0.pak";
  test.skip(!existsSync(pak), "no Quake II data");
  await page.locator('.window[data-kind="terminal"] .close').click();
  const term = await openTerminal(page);
  await sh(page, term, "mkdir -p ~/Quake2/baseq2 && filer open ~/Quake2/baseq2");
  const dir = viewer(page, "/home/Quake2/baseq2");
  const chooser = page.waitForEvent("filechooser");
  await dir.locator(".content").click({ button: "right" });
  await page.locator('.menu > .entry[data-text="Upload"]').hover();
  await page.locator('.menu .entry[data-text="Files..."]').click();
  await (await chooser).setFiles(pak);
  await expect(item(dir, "pak0.pak")).toBeVisible({ timeout: 120_000 });
  await item(games, "!Quake2").dblclick();
  const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-is("Yamagi Quake II 8.80 - OpenGL ES 3.0")') });
  await expect(win).toBeVisible({ timeout: 120_000 });
  // (The demo plays behind the menu: a picture with some light in it, not a black or empty window.)
  await expect.poll(() => win.locator("canvas").evaluate((c) => {
    const el = c as HTMLCanvasElement, d = el.getContext("2d")!.getImageData(0, 0, el.width, el.height).data;
    let lit = 0;
    for (let i = 0; i < d.length; i += 4 * 97) if (d[i]! + d[i + 1]! + d[i + 2]! > 120) lit++;
    return lit;
  }), { timeout: 120_000 }).toBeGreaterThan(50);
});

// Vanilla Conquer (components/ossys-games/ports/vanilla-conquer): VanillaTD and VanillaRA, one source, drawn by SDL's
// software path in a window the desktop scales. Without the player's data each says what to copy where. With it (the
// .mix files of either game or its demo, which no test fetches: put them in .cache/vanilla-conquer/td and /ra, or name
// the directories in OSSYS_VANILLATD_DATA and OSSYS_VANILLARA_DATA), uploaded to ~/VanillaTD or ~/VanillaRA, it opens
// its window and draws.
for (const game of ["TD", "RA"]) {
  test(`Vanilla${game} says what data it needs, and with it draws its window`, async ({ page }) => {
    test.setTimeout(300_000);
    await boot(page);
    await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
    await item(viewer(page, "/apps"), "Games").dblclick();
    const games = viewer(page, "/apps/Games");
    await item(games, `!Vanilla${game}`).dblclick();
    await expect(page.locator('.window[data-kind="terminal"] .window-text')).toContainText(`Vanilla${game} needs the game data`, { timeout: 60_000 });
    const data = process.env[`OSSYS_VANILLA${game}_DATA`] ?? `/workspace/.cache/vanilla-conquer/${game.toLowerCase()}`;
    test.skip(!existsSync(data), `no ${game} data`);
    await page.locator('.window[data-kind="terminal"] .close').click();
    const term = await openTerminal(page);
    await sh(page, term, `mkdir -p ~/Vanilla${game} && filer open ~/Vanilla${game}`);
    const dir = viewer(page, `/home/Vanilla${game}`);
    const chooser = page.waitForEvent("filechooser");
    await dir.locator(".content").click({ button: "right" });
    await page.locator('.menu > .entry[data-text="Upload"]').hover();
    await page.locator('.menu .entry[data-text="Files..."]').click();
    const files = readdirSync(data);
    await (await chooser).setFiles(files.map((f) => `${data}/${f}`));
    for (const f of files) await expect(item(dir, f)).toBeVisible({ timeout: 120_000 });
    await dir.locator(".close").click();
    await term.locator(".close").click();
    await item(games, `!Vanilla${game}`).dblclick();
    const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-is("Vanilla Conquer")') });
    await expect(win).toBeVisible({ timeout: 120_000 });
    // (Its title pictures or the briefing: some light in the window, not a black or empty one.)
    await expect.poll(() => win.locator("canvas").evaluate((c) => {
      const el = c as HTMLCanvasElement, d = el.getContext("2d")!.getImageData(0, 0, el.width, el.height).data;
      let lit = 0;
      for (let i = 0; i < d.length; i += 4 * 97) if (d[i]! + d[i + 1]! + d[i + 2]! > 120) lit++;
      return lit;
    }), { timeout: 120_000 }).toBeGreaterThan(50);
  });
}
