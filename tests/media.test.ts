// OpenTTD's music through FluidSynth (components/ossys-games/ports/openttd: its music driver "fluidsynth" playing OpenMSX),
// run once on the whole stack in Node. Skipped if they are not built (pnpm ports). Moved from the base's
// packages/personalities/test/media.test.ts with the split.
import { existsSync, readdirSync, statSync } from "node:fs";
import { beforeAll, describe, expect, it } from "vitest";
import { bootStack, FakeAudio, FsOpenFlags, out, type Stack } from "@ossys/test-kit";

const game = "apps/Games/!OpenTTD/";
const ready = ["usr/bin/ffmpeg", "usr/bin/fluidsynth", "usr/share/soundfonts/default.sf2"].every((p) => existsSync(new URL(p, out)));
const withGame = ready && existsSync(new URL(`${game}baseset/openmsx`, out));

function files(): Record<string, URL> {
  const f: Record<string, URL> = {};
  for (const name of ["bash", "sh", "grep", "sed"]) f[`bin/${name}`] = new URL(`bin/${name}`, out);
  for (const name of ["cat", "rm", "mkdir", "od", "head", "tr", "wc", "sleep", "sort", "tail"]) f[`bin/${name}`] = new URL("bin/coreutils", out);
  // (ffprobe and ffplay are links to ffmpeg in the image: the program goes by the name it is run as.)
  for (const name of ["ffmpeg", "ffprobe", "ffplay"]) f[`usr/bin/${name}`] = new URL("usr/bin/ffmpeg", out);
  f["usr/bin/fluidsynth"] = new URL("usr/bin/fluidsynth", out);
  f["usr/share/soundfonts/default.sf2"] = new URL("usr/share/soundfonts/default.sf2", out);
  if (withGame) {
    // The game, its base sets and one language (its AI and game scripts are not needed).
    f[`${game}openttd`] = new URL(`${game}openttd`, out);
    f[`${game}lang/english.lng`] = new URL(`${game}lang/english.lng`, out);
    const walk = (dir: string) => {
      for (const name of readdirSync(new URL(dir, out))) {
        const path = `${dir}${name}`;
        if (statSync(new URL(path, out)).isDirectory()) walk(`${path}/`);
        else f[path] = new URL(path, out);
      }
    };
    walk(`${game}baseset/`);
  }
  return f;
}

/** A MIDI file (format 0, 480 ticks a beat at 120 beats a minute): a C major chord on the piano for one beat, then rest. */
function tune(): Uint8Array {
  const events = [0x00, 0xc0, 0x00, 0x00, 0x90, 60, 100, 0x00, 0x90, 64, 100, 0x00, 0x90, 67, 100,
    0x83, 0x60, 0x80, 60, 0, 0x00, 0x80, 64, 0, 0x00, 0x80, 67, 0, 0x00, 0xff, 0x2f, 0x00];
  return new Uint8Array([0x4d, 0x54, 0x68, 0x64, 0, 0, 0, 6, 0, 0, 0, 1, 0x01, 0xe0,
    0x4d, 0x54, 0x72, 0x6b, 0, 0, 0, events.length, ...events]);
}

let s: Stack;
const audio = new FakeAudio("running");

beforeAll(async () => {
  if (!ready) return;
  s = await bootStack(files(), {}, { mounts: "/=memfs /dev=devfs /proc=procfs", audio });
  const f = await s.root.openAtAsync("tmp/tune.mid", FsOpenFlags.write | FsOpenFlags.create | FsOpenFlags.truncate, 0o644);
  if (!f.ok) throw new Error(f.error);
  await f.value.writeAsync(tune());
  await f.value.dropAsync();
}, 180_000);

/** Runs a script with bash from the Supervisor and returns what it printed. */
async function bash(script: string, timeout = 120_000): Promise<string> {
  const f = await s.root.openAtAsync("tmp/script.sh", FsOpenFlags.write | FsOpenFlags.create | FsOpenFlags.truncate, 0o644);
  if (!f.ok) throw new Error(f.error);
  await f.value.writeAsync(new TextEncoder().encode(`export PATH=/usr/bin:/bin HOME=/tmp; cd /tmp\n${script}\n`));
  await f.value.dropAsync();
  return (await s.run("/bin/bash /tmp/script.sh", timeout)).replaceAll("\r\n", "\n");
}

/** The loudest sample a stream the stand-in for the page played, at the given rate (0: any), came to. */
function loudest(rate: number): number {
  let peak = 0;
  for (const g of [...audio.gone, ...audio.streams.values()]) if (!rate || g.ring.rate === rate) for (const v of g.played) peak = Math.max(peak, Math.abs(v));
  return peak;
}

describe.skipIf(!ready)("FFmpeg and FluidSynth", () => {
  it.skipIf(!withGame)("OpenTTD plays its music, OpenMSX, through FluidSynth and the soundfont into its own sound", async () => {
    // (The null video driver runs the title game for a number of ticks as fast as it can, then ends: enough of them that
    // the first song is under way, mixed into the SDL audio stream the stand-in for the page plays. The song's first
    // note comes some seconds in by the clock, not by ticks: 6,000 ticks once took that long and now pass in three
    // seconds on a quiet machine, before it, so 20,000.)
    audio.run(1);
    const shown = await bash(`'/${game}openttd' -v null:ticks=20000 -s sdl -m fluidsynth -d driver=1 > ottd.log 2>&1; echo status=$?; grep -o -e "Successfully loaded [a-z]* driver '[a-z]*'" -e 'Fluidsynth: samplerate [0-9]*' -e 'Could not.*' ottd.log | sort -u`, 300_000);
    audio.stop();
    expect(shown).toContain("status=0");
    expect(shown).toContain("Successfully loaded music driver 'fluidsynth'");
    expect(shown).toContain("Successfully loaded sound driver 'sdl'");
    expect(shown).toMatch(/Fluidsynth: samplerate \d+/);
    expect(shown).not.toContain("Could not");
    // (The title screen makes no sound of its own: what is heard is the music.)
    expect(loudest(0)).toBeGreaterThan(0.02);
  }, 300_000);
});
