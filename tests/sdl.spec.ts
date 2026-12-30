// The SDL games on the desktop (components/ossys-games/ports): LinCity-NG, OpenTTD, Freeciv, Doom, Widelands, Quake II, VanillaTD, VanillaRA, Open Annihilation and ScummVM from /apps/Games.
// Moved from the base's tests/e2e/sdl.spec.ts with the split.
import { execFileSync, spawn } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, rmSync } from "node:fs";
import { connect, createServer, type AddressInfo, type Socket } from "node:net";
import { tmpdir } from "node:os";
import { fileURLToPath } from "node:url";
import { expect, test } from "@playwright/test";
import { boot, item, openTerminal, repo, sh, textOf, viewer } from "@ossys/test-kit/e2e";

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

// Freeciv (components/ossys-games/ports/freeciv), its SDL 2 client, from /apps/Games: Start New Game on its menu starts
// a server of its own and shows the page before a game, Start makes the map, B founds a city with the first unit that
// can (W passes on to the next), and Shift+Return ends the turn. With the window closed neither program is left, and the
// save the server makes as it goes is what says that the city was there and the turn had ended.
test("Freeciv runs from /apps/Games: a new game from its menu, a city, the end of a turn, and no server left but a save", async ({ page }) => {
  test.setTimeout(240_000);
  await boot(page);
  await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
  await item(viewer(page, "/apps"), "Games").dblclick();
  await item(viewer(page, "/apps/Games"), "!Freeciv").dblclick();
  const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-is("Freeciv")') });
  await expect(win).toBeVisible({ timeout: 60_000 });
  const canvas = win.locator("canvas");
  const { width, height } = (await canvas.boundingBox())!;
  const click = (x: number, y: number) => canvas.click({ position: { x, y } });
  /** Which of these places are light (the parchment of its pages and dialogues), as "1" and "0". */
  const light = (...at: [number, number][]) => canvas.evaluate((el, at) => {
    const g = (el as HTMLCanvasElement).getContext("2d")!;
    return at.map(([x, y]) => { const d = g.getImageData(x, y, 1, 1).data; return d[0]! + d[1]! + d[2]! > 500 ? 1 : 0; }).join("");
  }, at);
  // The menu, bottom right, on a dark ground; then the page before a game, all parchment; then the map, black at the top.
  const page1 = () => light([width - 160, height - 160], [20, height - 80], [width - 20, 40]);
  await expect.poll(page1, { timeout: 60_000 }).toBe("100");
  await click(width - 105, height - 127);
  await expect.poll(page1, { timeout: 60_000 }).toBe("111");
  await click(width - 50, height - 24);
  await expect.poll(() => light([width - 20, 60], [width - 20, height - 80]), { timeout: 60_000 }).toBe("01");
  // The dialogue that asks the city's name, over the middle of the map: its title bar and its ground.
  const asked = () => light([width / 2 + 80, height / 2 - 42], [width / 2 + 108, height / 2 - 20], [width / 2 - 108, height / 2 + 45]);
  await expect(async () => {
    await page.keyboard.press("w");
    // (The unit's orders follow it a moment later; a B before them is lost, and the round of the units comes by again.)
    await page.waitForTimeout(300);
    await page.keyboard.press("b");
    await expect.poll(asked, { timeout: 1_500 }).toBe("111");
  }).toPass({ timeout: 60_000 });
  await page.keyboard.press("Enter");
  await expect.poll(asked).not.toBe("111");
  // (The line at the top, with the city's people in it by now, says the year.)
  await page.waitForTimeout(1000);
  const line = () => canvas.evaluate((el, x) => (el as HTMLCanvasElement).getContext("2d")!.getImageData(x, 0, 480, 24).data.reduce((h, v) => (h * 31 + v) | 0, 0), width / 2 - 240);
  const before = await line();
  await page.keyboard.press("Shift+Enter");
  await expect.poll(line, { timeout: 60_000 }).not.toBe(before);
  await win.getByRole("button", { name: "Close" }).click();
  await expect(win).toHaveCount(0, { timeout: 15_000 });
  // (The console it was started with, never shown, goes a moment after it: /apps and Games are left.)
  await expect(page.locator(".window")).toHaveCount(2);
  const term = await openTerminal(page);
  await sh(page, term, "while pgrep freeciv; do sleep 0.5; done", 30_000);
  const save = "~/.local/share/freeciv/saves/freeciv-????-??-??-????-T0002-*-interrupted.sav.xz";
  expect(await sh(page, term, `xz -dc ${save} | sed -n '/^username="user"/,/^ncities/p' | tail -n 1`)).toContain("ncities=1");
});

// Freeciv between people. freeciv-host runs a game others can join, here on 127.0.0.1 of OSSys as ssh -R wants it, and in
// ssh's place a few lines of Python carry one connection from outside to it. Join Game reaches that outside address
// through the relay helper: so one page is host and guest, and the guest comes from outside. The password refuses, then
// lets in; the guest stays at the level "basic", alone or not, and gets no more even from the console; the two are in one
// game; and when the host ends it the guest is told and the game is saved.
test("Freeciv joins a game outside OSSys through the relay, one that freeciv-host runs: its password, and what a guest may do", async ({ page }) => {
  test.setTimeout(240_000);
  // The place where they meet: the first connection, the host's, is joined to the second, the guest's.
  const ends: Socket[] = [];
  const outside = createServer((c) => { c.on("error", () => c.destroy()); if (ends.push(c) === 2) { ends[0]!.pipe(c); c.pipe(ends[0]!); } });
  await new Promise<void>((r) => outside.listen(0, "127.0.0.1", r));
  const port = (outside.address() as AddressInfo).port;
  const free = createServer();
  await new Promise<void>((r) => free.listen(0, "127.0.0.1", r));
  const relay = (free.address() as AddressInfo).port;
  await new Promise((r) => free.close(r));
  const helper = spawn("python3", [new URL("tools/ossys-netd/ossys-netd.py", repo).pathname, "--port", String(relay)], { env: { ...process.env, OSSYS_NETD_TOKEN: "playwright-freeciv-token" }, stdio: "ignore" });
  try {
    await expect.poll(() => new Promise((r) => { const c = connect(relay, "127.0.0.1", () => { c.destroy(); r(true); }); c.on("error", () => r(false)); })).toBe(true);
    await page.addInitScript((o) => localStorage.setItem("ossys-options", JSON.stringify(o)), [["network.mode", "Relay only"], ["network.relay", `ws://127.0.0.1:${relay}/ossys-net/1`], ["network.token", "playwright-freeciv-token"]]);
    await boot(page);
    const term = await openTerminal(page), said = textOf(term);
    const front = () => term.locator(".titlebar").click({ position: { x: 200, y: 4 } });
    const line = async (text: string) => { await page.keyboard.type(text); await page.keyboard.press("Enter"); };
    await sh(page, term, `python -c $'import socket as s, threading as t\\ndef go(a, b, d):\\n while d: b.sendall(d); d = a.recv(65536)\\n b.close()\\no = s.create_connection(("127.0.0.1", ${port}))\\nd = o.recv(65536)\\ni = s.create_connection(("127.0.0.1", 5556))\\nt.Thread(target=go, args=(i, o, i.recv(65536))).start() if not i.sendall(d) else 0\\ngo(o, i, o.recv(65536))' 2>/dev/null &`);
    await expect.poll(() => ends.length, { timeout: 20_000 }).toBe(1);
    await line("freeciv-host");
    await expect(said).toContainText("A password for those who join");
    await line("open sesame");
    await expect(said).toContainText("OTHERS CAN JOIN THIS GAME by port 5556", { timeout: 60_000 });
    await expect(said).toContainText("The password is: open sesame");

    await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
    await item(viewer(page, "/apps"), "Games").dblclick();
    await item(viewer(page, "/apps/Games"), "!Freeciv").dblclick();
    const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-is("Freeciv")') });
    await expect(win).toBeVisible({ timeout: 60_000 });
    const canvas = win.locator("canvas");
    const { width, height } = (await canvas.boundingBox())!, x = width / 2, y = height / 2;
    const click = (x: number, y: number) => canvas.click({ position: { x, y } });
    /** Which of these places are light, as "1" and "0" (the parchment of its pages and dialogues). */
    const light = (...at: [number, number][]) => canvas.evaluate((el, at) => {
      const g = (el as HTMLCanvasElement).getContext("2d")!;
      return at.map(([x, y]) => { const d = g.getImageData(x, y, 1, 1).data; return d[0]! + d[1]! + d[2]! > 500 ? 1 : 0; }).join("");
    }, at);
    const field = async (x: number, y: number, text: string) => {
      await click(x, y);
      await page.keyboard.press("End");
      for (let i = 0; i < 20; i++) await page.keyboard.press("Backspace");
      await line(text);
    };
    const menu = () => light([width - 160, height - 160], [20, height - 80], [width - 20, 40]);
    await expect.poll(menu, { timeout: 60_000 }).toBe("100");
    await click(width - 105, height - 80);
    // (The dialogue that asks name, computer and port, then the smaller one that asks the password.)
    const dialogue = () => light([x - 150, y + 37], [x - 150, y + 130]);
    await expect.poll(dialogue).toBe("11");
    await field(x + 10, y - 15, "Guest");
    await field(x + 10, y + 22, "127.0.0.1");
    await field(x + 10, y + 60, String(port));
    await click(x - 70, y + 103);
    await expect(said).toContainText("Connection request from Guest", { timeout: 30_000 });
    for (const password of ["open barley", "open sesame"]) {
      await expect.poll(dialogue, { timeout: 20_000 }).toBe("10");
      await expect(said).not.toContainText("Guest has connected");
      await field(x, y - 9, password);
      await click(x - 70, y + 25);
      await page.waitForTimeout(3000); // (the server takes a second to say no)
    }
    await expect(said).toContainText("Guest has connected", { timeout: 20_000 });
    await expect.poll(menu, { timeout: 20_000 }).toBe("111");
    const commands = ["/set aifill 2", "/load x", "/read x", "/save x", "/cmdlevel hack", "/rulesetdir classic", "/quit"];
    for (const text of [...commands, "that is all"]) { await click(x, height - 54); await line(text); }
    await expect(said).toContainText("<Guest> that is all", { timeout: 20_000 });
    await front();
    await line("cmdlevel hack Guest");
    await expect(said).toContainText("nobody is given more than 'ctrl'");
    await line("list connections");
    await expect(said).toContainText("Guest from localhost (player Guest) command access level basic");
    await line("show aifill");
    await expect(said).toContainText(/aifill +\+ +7 /);
    expect((await said.textContent())!.split("Connection request from Guest")[1]).not.toMatch(/Loading|classic rules|vote/i);

    // The game, begun by the guest's Start, and ended by the host.
    await win.locator(".titlebar").click({ position: { x: width - 100, y: 4 } });
    await expect(async () => { await click(width - 50, height - 24); await expect.poll(() => light([width - 20, 60], [width - 20, height - 80]), { timeout: 10_000 }).toBe("01"); }).toPass({ timeout: 60_000 });
    await front();
    await page.keyboard.press("Control+c");
    await page.waitForTimeout(200);
    await page.keyboard.press("Control+c");
    await expect(said).toContainText("The game has ended: nobody can join now.", { timeout: 20_000 });
    expect(await sh(page, term, "ls ~/.local/share/freeciv/saves /tmp /tmp/.ossys")).toMatch(/T0001-.*-interrupted\.sav\.xz\n(?!.*freeciv-host)/s);
    // (The menu again, with the box that says so over it.)
    await expect.poll(async () => `${await menu()} ${await light([x - 120, y + 38])}`, { timeout: 20_000 }).toBe("100 1");
    // The saved game taken up again by its name, this time for anybody.
    await front();
    await line("freeciv-host -n $(ls ~/.local/share/freeciv/saves)");
    await expect(said).toContainText("THERE IS NO PASSWORD: whoever reaches the port can play.", { timeout: 60_000 });
    await line("list players");
    await expect(said).toContainText(/List of players:[^]*user Guest/);
  } finally {
    outside.close();
    for (const c of ends) c.destroy();
    helper.kill();
  }
});

// Chocolate Doom with Freedoom (components/ossys-games/ports/chocolate-doom), the third game: a double-click on !Doom opens its window, after it has cached its sounds,
// (640 by 480, from its !Run) with the title picture, the game's 320 by 200 scaled by the desktop, and Escape (a raw key to the game) brings its menu up over it.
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
  // The picture is the game's own 320 by 200, which the desktop scales to the window and shows 4 to 3 (SDL_OSSYS_PresentPicture).
  expect(await canvas.evaluate((c) => { const el = c as HTMLCanvasElement, r = el.getBoundingClientRect(); return [el.width, el.height, Math.round(r.width), Math.round(r.height)]; })).toEqual([320, 200, 640, 480]);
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
    if (await win.isVisible()) await win.getByRole("button", { name: "Send to back" }).click({ timeout: 5000 }).catch(() => {}); // (it may close meanwhile)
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

// Open Annihilation (components/ossys-games/ports/open-annihilation; SDL 3): without the player's data it says what to copy where.
// With it (a small game of our own, which open-annihilation/made.py makes: no part of any other) it opens its window on the main
// menu, and Exit ends it, with nothing left running. Then a staged battle of 50 units, by the script that measures one: in the
// middle of it both sides are drawn, and it ends by itself with its figures.
test("Open Annihilation says what data it needs, and plays a game of our own", async ({ page }) => {
  test.setTimeout(300_000);
  const data = mkdtempSync(`${tmpdir()}/open-annihilation-`);
  try {
    execFileSync("python3", ["-I", fileURLToPath(new URL("open-annihilation/made.py", import.meta.url)), data]);
    await boot(page);
    await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
    await item(viewer(page, "/apps"), "Games").dblclick();
    const games = viewer(page, "/apps/Games");
    await item(games, "!OpenAnnihilation").dblclick();
    await expect(page.locator('.window[data-kind="terminal"] .window-text')).toContainText("OpenAnnihilation needs the game data", { timeout: 60_000 });
    await page.locator('.window[data-kind="terminal"] .close').click();
    let term = await openTerminal(page);
    await sh(page, term, "mkdir -p ~/OpenAnnihilation && filer open ~/OpenAnnihilation");
    const dir = viewer(page, "/home/OpenAnnihilation");
    const chooser = page.waitForEvent("filechooser");
    await dir.locator(".content").click({ button: "right" });
    await page.locator('.menu > .entry[data-text="Upload"]').hover();
    await page.locator('.menu .entry[data-text="Files..."]').click();
    await (await chooser).setFiles(["totala1.hpi", "made.stage", "made.bench"].map((f) => `${data}/${f}`));
    for (const f of ["totala1.hpi", "made.stage", "made.bench"]) await expect(item(dir, f)).toBeVisible({ timeout: 60_000 });
    await dir.locator(".close").click();
    await term.locator(".close").click();
    await item(games, "!OpenAnnihilation").dblclick();
    const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-is("Open Annihilation")') });
    await expect(win).toBeVisible({ timeout: 120_000 });
    const canvas = win.locator("canvas");
    // How many colours a part of the picture has (left, top, width and height as parts of the whole).
    const colours = (l: number, t: number, w: number, h: number) => canvas.evaluate((el, [l, t, w, h]) => {
      const c = el as HTMLCanvasElement, copy = new OffscreenCanvas(c.width, c.height).getContext("2d")!;
      copy.drawImage(c, 0, 0);
      const d = copy.getImageData(l! * c.width, t! * c.height, w! * c.width, h! * c.height).data, seen = new Set<number>();
      for (let i = 0; i < d.length; i += 4) seen.add(d[i]! << 16 | d[i + 1]! << 8 | d[i + 2]!);
      return seen.size;
    }, [l, t, w, h]);
    await expect.poll(() => colours(0, 0, 1, 1), { timeout: 60_000 }).toBeGreaterThan(5);
    await win.locator(".close").click();
    await expect(win).toHaveCount(0, { timeout: 30_000 });
    term = await openTerminal(page);
    await expect.poll(() => sh(page, term, "ps | grep -c '[o]pen-annihilation'")).toBe("0\n");
    await page.keyboard.type("BENCH=~/OpenAnnihilation/made.bench MAP='Made Ground' sh '/apps/Games/!OpenAnnihilation/bench/bench.sh' off\n");
    await expect(win).toBeVisible({ timeout: 60_000 });
    await expect.poll(() => colours(0.4, 0.2, 0.4, 0.6), { timeout: 60_000 }).toBeGreaterThan(40);
    await expect(term.locator(".window-text")).toContainText(/ended with status 0[\s\S]*RESULT label=made [\s\S]*COUNTS units 5\d/, { timeout: 120_000 });
  } finally {
    rmSync(data, { recursive: true, force: true });
  }
});

// ScummVM (components/ossys-games/ports/scummvm), with no game: none is in the image, and no test has or fetches one.
// A double-click on !ScummVM opens its launcher (640 by 480: its orange ground, the empty list, its buttons); Add
// Game... opens its file browser, which starts in /home; Choose there finds no game and says so; Return answers that
// (the browser is back), Escape closes the browser, and Quit ends the program, which has saved its settings: the
// music device !Run set the first time, and the directory the browser chose.
test("ScummVM runs from /apps/Games: its launcher, Add Game's browser at /home, keys, and Quit", async ({ page }) => {
  test.setTimeout(180_000);
  await boot(page);
  await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
  await item(viewer(page, "/apps"), "Games").dblclick();
  await item(viewer(page, "/apps/Games"), "!ScummVM").dblclick();
  const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-is("ScummVM 2026.4.0")') });
  await expect(win).toBeVisible({ timeout: 90_000 });
  const canvas = win.locator("canvas");
  /** Whether the canvas's pixel there is that colour, nearly. */
  const is = (x: number, y: number, rgb: readonly [number, number, number]) => canvas.evaluate((c, a) => {
    const d = (c as HTMLCanvasElement).getContext("2d")!.getImageData(a.x, a.y, 1, 1).data;
    return Math.abs(d[0]! - a.rgb[0]) + Math.abs(d[1]! - a.rgb[1]) + Math.abs(d[2]! - a.rgb[2]) < 24;
  }, { x, y, rgb });
  const ground = [205, 101, 0] as const, dimmed = [98, 48, 0] as const, button = [131, 28, 0] as const, paper = [255, 242, 205] as const;
  const shows = (...what: [number, number, readonly [number, number, number]][]) =>
    expect.poll(async () => (await Promise.all(what.map((w) => is(...w)))).every(Boolean), { timeout: 30_000 }).toBe(true);
  // The launcher: its ground, the empty list, and the buttons Add Game... and Quit.
  await shows([20, 450, ground], [300, 300, paper], [515, 194, button], [515, 398, button]);
  const at = (await canvas.boundingBox())!;
  // Add Game...: the launcher dims behind the browser, whose Choose button is where the list was.
  await page.mouse.click(at.x + 548, at.y + 201);
  await shows([20, 450, dimmed], [385, 398, button]);
  // Choose: no game in /home, says a box with an OK button, over the launcher.
  await page.mouse.click(at.x + 433, at.y + 406);
  await shows([20, 450, ground], [275, 247, button]);
  // Return answers it, and the browser is back; Escape closes that.
  await page.keyboard.press("Enter");
  await shows([20, 450, dimmed], [275, 247, paper]);
  await page.keyboard.press("Escape");
  await shows([20, 450, ground], [385, 398, paper]);
  // Quit ends it; its settings are saved under the home directory.
  await page.mouse.click(at.x + 562, at.y + 405);
  await expect(win).toHaveCount(0, { timeout: 30_000 });
  // (The Terminal by its title: the console the Filer gave the program, never shown, is a window too.)
  await page.locator('#iconbar .icon[data-icon-name="Terminal"]').click();
  const term = page.locator('.window[data-kind="terminal"]').filter({ has: page.locator('.title:text-is("Terminal")') });
  await expect(term.locator(".window-text")).toHaveText(/\$ $/, { timeout: 20_000 });
  expect(await sh(page, term, "pgrep -c scummvm; grep -c -x -e music_driver=adlib -e browser_lastpath=/home ~/.config/scummvm/scummvm.ini")).toMatch(/^0\n2\n/);
});

// ScummVM's own test engine, Testbed, on a directory made for it (the files its script create-testbed-data.sh makes:
// no game). Without interaction it tries files (read whatever the case of their names, written, a directory made),
// saved games (written, removed, renamed, listed, in ~/.local/share/scummvm/saves), the clock, timers and mutexes.
// Then, asked for its sound test alone, its two beeps (1 kHz sines through ScummVM's mixer) are measured at the
// desktop's output; its questions are answered with Return. Last, its Audio CD test plays two tracks made here (no
// music: a tone each, written by a few lines of Python): an MP3 of 77 identical frames whose one spectral line is at
// 1.15 kHz (decoded by libmad), then a FLAC of uncompressed frames holding 2 kHz (libFLAC), each heard at its pitch.
test("ScummVM's Testbed passes its tests of files, saved games and timers, its beeps are heard at 1 kHz, and an MP3 and a FLAC track at their pitches", async ({ page }, info) => {
  test.setTimeout(300_000);
  await boot(page);
  const term = await openTerminal(page);
  const files = [["test1", "file.txt"], ["Test2", "File.txt"], ["TEST3", "FILE.txt"], ["tEST4", "fILe.txt"], ["test5", "file."]];
  const made = await sh(page, term, `cd ~ && mkdir tb && echo 'ScummVM rocks!' > tb/TESTBED && ${files.map(([d, f]) => `mkdir tb/${d} && echo 'It works!' > tb/${d}/${f}`).join(" && ")} && /apps/Games/!ScummVM/scummvm --add --path=/home/tb 2>&1 | tail -1 && echo interactive-mode=false >> .config/scummvm/scummvm.ini`, 60_000);
  expect(made).toContain("Added 1 games");
  const win = page.locator('.window[data-kind="canvas"]');
  const canvas = win.locator("canvas");
  const run = "(APP=/apps/Games/!ScummVM /apps/Games/!ScummVM/!Run testbed; echo exit $? > /tmp/tb.st) &";
  /** A dialog of ScummVM's is drawn (their paper): Testbed's first question, or its results at the end. */
  const dialog = () => expect.poll(() => canvas.evaluate((c) => {
    const el = c as HTMLCanvasElement, d = el.getContext("2d")!.getImageData(0, 0, el.width, el.height).data;
    let paper = 0;
    for (let i = 0; i < d.length; i += 4 * 53) if (d[i] === 255 && d[i + 1]! > 230 && d[i + 2]! > 190 && d[i + 2]! < 220) paper++;
    return paper;
  }), { timeout: 60_000 }).toBeGreaterThan(100);
  /** Closes Testbed's window, which ends it and its log, and gives the log. */
  const ended = async () => {
    await win.locator(".close").click();
    await expect(win).toHaveCount(0, { timeout: 30_000 });
    await term.locator(".titlebar .title").click();
    return sh(page, term, "wait; cat /tmp/tb.st ~/tb/testbed.log", 40_000);
  };
  await sh(page, term, run);
  await expect(win).toBeVisible({ timeout: 90_000 });
  // (Its results are shown when the tests are done.)
  await dialog();
  const first = await ended();
  expect(first).toContain("exit 0\n");
  // Testbed's Datetime test reads the clock, waits two seconds and passes only if the seconds then read exactly two
  // more: `t1.tm_sec + 2 == t2.tm_sec` (engines/testbed/misc.cpp), with no allowance for the minute ending in between
  // (58 or 59 s: one start in thirty, on any machine) or for the wait running late across one more second (as likely
  // as the lateness in milliseconds over a thousand: a busy machine's). Its verdict is therefore not taken: the two
  // times it logged are, and the clock must have gone on by the two seconds, and by no more than two more (the
  // machine's lateness). Where Testbed failed it, that must be for one of those two reasons, and is its only failure.
  const clock = /Current Time and Date: (\d+):(\d+):(\d+) on \S+ \(dd\/mm\/yyyy\)\s+Time and Date 2s later: (\d+):(\d+):(\d+) on \S+ \(dd\/mm\/yyyy\)\s+Result: (Passed|Failed)/.exec(first);
  if (!clock) throw new Error(`Testbed's Datetime test logged no times:\n${first}`);
  const [h1, m1, s1, h2, m2, s2] = clock.slice(1, 7).map(Number) as [number, number, number, number, number, number];
  const went = ((h2 * 3600 + m2 * 60 + s2) - (h1 * 3600 + m1 * 60 + s1) + 86400) % 86400;
  info.annotations.push({ type: "Testbed's clock", description: `${went} s in its wait of 2 s, from ${h1}:${m1}:${s1}; its own verdict: ${clock[7]}` });
  expect(went).toBeGreaterThanOrEqual(2);
  expect(went).toBeLessThanOrEqual(4);
  expect(clock[7]).toBe(s1 + 2 === s2 ? "Passed" : "Failed");
  const late = clock[7] === "Failed" ? 1 : 0;
  for (const [suite, passed, failed] of [["FS", 3, 0], ["SaveGames", 5, 0], ["Misc", 3 - late, late]] as const) expect(first).toMatch(new RegExp(`Subsystem: ${suite} \\(Tests Executed: ${passed + failed}\\)\\s+Passed: ${passed} Skipped: \\d+ Failed: ${failed}`));
  for (const name of ["Timers", "Mutexes"]) expect(first).toMatch(new RegExp(`Executing Test: ${name}\\s[^]*?Result: Passed`));
  // (The files test's own count: of the 15 names it tried, in whatever case.)
  expect(first).toContain("Failed 0 out of 15");
  expect(first.match(/Failed: [1-9]/g) ?? []).toHaveLength(late);
  expect(await sh(page, term, "ls ~/.local/share/scummvm/saves | grep -c tBed")).toMatch(/^[1-9]/);

  // The sound test alone, with its questions: every other suite is turned off in Testbed's own configuration file.
  const off = ["FS", "SaveGames", "Misc", "GFX", "Events", "Image", "MIDI", "TinyGL", "Video", "Speech", "Cloud", "Networking", "Webserver", "Printing", "ImGui"];
  const sound = (on: string) => `${off.map((n) => `[${n}]\\nthis=false\\n`).join("")}[SoundSubsystem]\\nthis=true\\n${["SimpleBeeps", "MixSounds", "MODPlayback", "SampleRates", "AudiocdOutput"].map((t) => `${t}=${t === on}\\n`).join("")}`;
  await sh(page, term, `rm ~/tb/testbed.log /tmp/tb.st; printf '${sound("SimpleBeeps")}' > ~/tb/testbed.config; sed -i 's/^interactive-mode=false$/interactive-mode=true/' ~/.config/scummvm/scummvm.ini`);
  await sh(page, term, run);
  await expect(win).toBeVisible({ timeout: 90_000 });
  await dialog();
  await canvas.click({ position: { x: 5, y: 5 } });
  type Measure = { hz: number; level: number | null };
  const audio = () => page.evaluate(() => {
    const a = (window as unknown as { __ossysAudio: { state(): string; measure(): Measure; streams(): { underruns: number }[] } }).__ossysAudio;
    return { state: a.state(), measure: a.measure(), underruns: a.streams().reduce((n, s) => n + s.underruns, 0) };
  });
  // Proceed, OK (the left beep), Yes (the right beep), Yes: a Return each 1.2 s, the output sampled between.
  let best: Measure = { hz: 0, level: null }, underruns = 0, state = "";
  for (let key = 0; key < 4; key++) {
    await page.keyboard.press("Enter");
    for (let i = 0; i < 12; i++) {
      const now = await audio();
      if (typeof now.measure.level === "number" && now.measure.level > (best.level ?? -Infinity)) best = now.measure;
      underruns = Math.max(underruns, now.underruns);
      state = now.state;
      await page.waitForTimeout(100);
    }
  }
  expect(await ended()).toMatch(/Executing Test: SimpleBeeps\s+Result: Passed/);
  info.annotations.push({ type: "Testbed's beeps", description: JSON.stringify({ state, ...best, underruns }) });
  // (A browser that cannot run an audio context here plays nothing to measure.)
  if (state === "running") {
    expect(best.hz).toBeGreaterThan(900);
    expect(best.hz).toBeLessThan(1100);
    expect(best.level).toBeGreaterThan(-60);
  }

  // The Audio CD test alone: track 1 is found as track01.mp3 and track 2 as track2.flac (tracks 3 and 4 are empty).
  // The MP3 frame: MPEG-1 layer III, 44.1 kHz, mono, 32 kbit/s; in each granule one pair of table 1, (1, 0), at lines 30 and 31.
  const tracks = [
    "def crc(d, p, n):",
    "    c = 0",
    "    for b in d:",
    "        c ^= b << n - 8",
    "        for _ in range(8): c = (c << 1 ^ p if c >> n - 1 else c << 1) & (1 << n) - 1",
    "    return c",
    "def frame(i):",
    "    h = bytes([255, 248, 20, 8, i]); h += bytes([crc(h, 7, 8), 2]) + bytes.fromhex('00001f400000e0c0') * 48",
    "    return h + crc(h, 0x8005, 16).to_bytes(2, 'big')",
    "info = (((192 << 16 | 192) << 76 | 8000 << 8 | 15) << 36 | 84 * 192).to_bytes(18, 'big') + bytes(16)",
    "open('tb/track2.flac', 'wb').write(b'fLaC' + bytes([128, 0, 0, 34]) + info + b''.join(frame(i) for i in range(84)))",
    "open('tb/track01.mp3', 'wb').write((bytes.fromhex('fffb10c00000000c219800042c000184330000858048') + bytes(82)) * 77)",
    "for n in '234': open('tb/track0' + n + '.mp3', 'wb').close()",
  ];
  await sh(page, term, `printf '%s\\n' ${tracks.map((l) => `"${l}"`).join(" ")} > tracks.py && python tracks.py && rm ~/tb/testbed.log /tmp/tb.st; printf '${sound("AudiocdOutput")}' > ~/tb/testbed.config`, 60_000);
  await sh(page, term, run);
  await expect(win).toBeVisible({ timeout: 90_000 });
  await dialog();
  await canvas.click({ position: { x: 5, y: 5 } });
  // Proceed, OK; the tracks play (two seconds each, then the empty ones); Yes.
  const heard = new Set<number>();
  for (let key = 0; key < 3; key++) {
    await page.keyboard.press("Enter");
    for (let i = 0; i < (key === 1 ? 80 : 12); i++) {
      const now = await audio();
      if (key === 1 && typeof now.measure.level === "number" && now.measure.level > -50) heard.add(Math.round(now.measure.hz / 50) * 50);
      await page.waitForTimeout(100);
    }
  }
  expect(await ended()).toMatch(/Executing Test: AudiocdOutput\s+Result: Passed/);
  info.annotations.push({ type: "Testbed's tracks", description: JSON.stringify([...heard]) });
  // (The tracks were opened and played to their ends even where nothing is heard: Testbed lists the test only with its files there.)
  if (state !== "running") return;
  expect([...heard].some((hz) => hz >= 1100 && hz <= 1200)).toBe(true);
  expect([...heard].some((hz) => hz >= 1950 && hz <= 2050)).toBe(true);
});
