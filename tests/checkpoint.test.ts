// The games frozen as they run in one whole stack in Node and thawed in another, freshly booted, where they draw on
// (ports given a wait-path list after the link). Moved from the base's
// packages/personalities/test/checkpoint.test.ts with the split; the test is the test kit's.
import { existsSync } from "node:fs";
import { describe } from "vitest";
import { out } from "@ossys/test-kit";
import { drawsOn, filesOf } from "@ossys/test-kit/checkpoint";

if (!existsSync(new URL("bin/bash", out))) throw new Error("The ports are not built. Run: pnpm image");

describe("ports with a wait-path list made after the link", () => {
  const games = new URL("apps/Games/", out);
  drawsOn("Doom", { "bin/doom": new URL("!Doom/chocolate-doom", games), "doom/freedoom1.wad": new URL("!Doom/freedoom1.wad", games) }, "/bin/doom -iwad /doom/freedoom1.wad -window -geometry 640x480");
  drawsOn("LinCity-NG", filesOf(new URL("!LinCity/", games), "apps/Games/!LinCity"), "/apps/Games/!LinCity/lincity-ng --window --size 800x544", false);
});
