// The original LinCity, an X program, on the desktop. Moved from the base's tests/e2e/x.spec.ts with the split.
import { expect, test, type Locator } from "@playwright/test";
import { boot } from "@ossys/test-kit/e2e";

// The original LinCity 1.13.1 (components/ossys-games/ports/lincity-x11), an X program in /apps/Games like the SDL games: a
// double-click on !LinCityX in the Filer starts it, the X service starts on its connection, and its window is a
// desktop window of its own. Its opening screen draws (Xlib, a 640 by 480 pixmap in a window of the server's own
// depth), and a click gets it to the game screen.
test("the original LinCity runs from /apps/Games as an X window: its opening screen, then the game", async ({ page }) => {
  test.setTimeout(240_000);
  await page.setViewportSize({ width: 1600, height: 1000 });
  await boot(page);
  await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
  const viewer = (path: string) => page.locator(`.window[data-kind="icons"]`).filter({ has: page.locator(".title", { hasText: new RegExp(`^${path}( —.*)?$`) }) });
  const item = (win: Locator, name: string) => win.locator(".item").filter({ has: page.locator("span", { hasText: new RegExp(`^${name}$`) }) });
  await item(viewer("/apps"), "Games").dblclick();
  await item(viewer("/apps/Games"), "!LinCityX").dblclick();
  const win = page.locator('.window[data-kind="canvas"]').filter({ has: page.locator('.title:text-matches("^xlincity")') });
  await expect(win).toBeVisible({ timeout: 90_000 });
  const canvas = win.locator("canvas");
  /** How many distinct colours there are in a sample of the canvas (a blank window has one). */
  const colours = () => canvas.evaluate((c) => {
    const el = c as HTMLCanvasElement, d = el.getContext("2d")!.getImageData(0, 0, el.width, el.height).data;
    const seen = new Set<number>();
    for (let i = 0; i < d.length; i += 16) seen.add((d[i]! << 16) | (d[i + 1]! << 8) | d[i + 2]!);
    return seen.size;
  });
  await expect.poll(colours, { timeout: 60_000 }).toBeGreaterThan(8);
  /** What share of a part of the canvas is green (the game's land; the opening screen has little of it). */
  const green = (x: number, y: number, w: number, h: number) => canvas.evaluate((c, a) => {
    const d = (c as HTMLCanvasElement).getContext("2d")!.getImageData(a.x, a.y, a.w, a.h).data;
    let n = 0;
    for (let i = 0; i < d.length; i += 4) if (d[i + 1]! > d[i]! + 20 && d[i + 1]! > d[i + 2]! + 20) n++;
    return n / (a.w * a.h);
  }, { x, y, w, h });
  // The opening screen asks for any key (a click is not one; it gives the window the keyboard; the sky and grass of the picture are 18% green at most, the map more than 40%). Then comes the
  // game's own menu, whose "New Game, with random village" (mouse moved there first, as the game wants) shows the map.
  const at = (await canvas.boundingBox())!;
  await page.mouse.click(at.x + 320, at.y + 240);
  await expect.poll(async () => {
    await page.keyboard.press("Space");
    return green(5, 5, 45, 18); // the Menu button
  }, { timeout: 20_000 }).toBeGreaterThan(0.5);
  await page.mouse.move(at.x + 280, at.y + 314);
  await page.waitForTimeout(300);
  await page.mouse.click(at.x + 280, at.y + 314);
  await expect.poll(() => green(70, 10, 420, 390), { timeout: 30_000 }).toBeGreaterThan(0.4);
});
