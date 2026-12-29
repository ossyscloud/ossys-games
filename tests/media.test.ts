// OpenTTD's music through FluidSynth (components/ossys-games/ports/openttd: its music driver "fluidsynth" playing OpenMSX),
// run once on the whole stack in Node. Skipped if they are not built (pnpm ports). Moved from the base's
// packages/personalities/test/media.test.ts with the split.
// And Freeciv's server (ports/freeciv) with computer players alone: skipped if the recipe has not been run.
// And libmad, ScummVM's MP3 decoder (ports/libmad), given streams that are not well formed, in a program of the
// recipe's own, madcheck: skipped if the recipe has not been run.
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

// Freeciv's server, no client: three computer players on a map of 1,000 tiles play 12 turns, saving every second, and
// the game ends by itself; then the server is started from the save of turn 10 and plays on to turn 16. Of the saves a game
// makes by itself the three newest are kept; one asked for, or another game's, stays (patches/0015).
const server = "apps/Games/!Freeciv/";
describe.skipIf(!existsSync(new URL(`${server}bin/freeciv-server`, out)))("Freeciv's server", () => {
  it("plays a game of computer players to its last turn, saves it, and goes on from the save", async () => {
    const f: Record<string, URL> = {};
    for (const name of ["bash", "sh"]) f[`bin/${name}`] = new URL(`bin/${name}`, out);
    for (const name of ["cat", "ls", "mkdir", "tail"]) f[`bin/${name}`] = new URL("bin/coreutils", out);
    for (const path of readdirSync(new URL(server, out), { recursive: true, encoding: "utf8" })) {
      if (/^(bin|share)\//.test(path) && statSync(new URL(server + path, out)).isFile()) f[server + path] = new URL(server + path, out);
    }
    const m = await bootStack(f, {}, { mounts: "/=memfs /dev=devfs /proc=procfs" });
    const script = await m.root.openAtAsync("tmp/play.sh", FsOpenFlags.write | FsOpenFlags.create | FsOpenFlags.truncate, 0o644);
    if (!script.ok) throw new Error(script.error);
    await script.value.writeAsync(new TextEncoder().encode(`export HOME=/tmp; cd /tmp
serve() { '/${server}bin/freeciv-server' -p 5601 -A none -b 127.0.0.1 -e "$@" > log 2>&1; echo status=$?; [ -d "\${!#}" ] || tail -n 20 log; }
printf 'set %s\\n' 'mapsize FULLSIZE' 'size 1' 'aifill 3' 'minplayers 0' 'mapseed 7' 'gameseed 7' 'endturn 12' 'saveturns 2' 'timeout -1' > new.serv
printf 'start\\n' >> new.serv; printf 'set endturn 16\\nstart\\n' > on.serv
serve -r new.serv -s first; ls first
save=(first/freeciv-*-T0010-*.sav.xz); name=\${save#first/}; name=\${name%-T0010-*}
mkdir second; for old in $name-T0002-Y-1-auto $name-T0002-Y-1-manual freeciv-1-T0002-Y-1-auto; do : > second/$old.sav.xz; done
serve -f "$save" -r on.serv -s second; ls second
`));
    await script.value.dropAsync();
    const shown = await m.run("/bin/bash /tmp/play.sh", 60_000);
    expect(shown.match(/status=0/g), shown).toHaveLength(2);
    // (A game's last save is made as it ends, in the turn after the last.)
    const saves = [...shown.matchAll(/^freeciv-(\d{4}-\d\d-\d\d-\d{4}|1)-(T\d{4})-Y-?\d+-([a-z]+)\.sav\.xz$/gm)].map(([, name, turn, why]) => `${name === "1" ? "another's " : ""}${turn} ${why}`);
    expect(saves, shown).toEqual([
      "T0008 auto", "T0010 auto", "T0012 auto", "T0013 final",
      "another's T0002 auto", "T0002 manual", "T0012 auto", "T0014 auto", "T0016 auto", "T0017 final",
    ]);
  }, 90_000);
});

// libmad as it is built here (the release of 2004 with Debian's two fixes, ports/libmad/patches), given MP3 streams
// that are not well formed, made here from the tone ScummVM's Testbed plays in tests/sdl.spec.ts (MPEG-1 layer III,
// 44.1 kHz, mono, 32 kbit/s: frames of 104 bytes, a header of 4, side information of 17, then the main data). The
// recipe's madcheck decodes each to its end, as it is and with the guard bytes a player adds, and says how many frames
// came of it: every one must be decoded to the end of its data with no trap, and what is well formed still decoded.
const madcheck = new URL("../libmad-check/madcheck", out);
describe.skipIf(!existsSync(madcheck))("libmad and streams that are not well formed", () => {
  const good = () => { const f = new Uint8Array(104); f.set([0xff, 0xfb, 0x10, 0xc0, 0, 0, 0, 0x0c, 0x21, 0x98, 0, 0x04, 0x2c, 0, 0x01, 0x84, 0x33, 0, 0, 0x85, 0x80, 0x48]); return f; };
  /** `n` frames one after another, each as `change` leaves it (given the frame and its number), then `tail`. */
  const stream = (n: number, change?: (f: Uint8Array, i: number) => Uint8Array | void, tail: Uint8Array = new Uint8Array(0)): Uint8Array => {
    const frames = Array.from({ length: n }, (_, i) => { const f = good(); return change?.(f, i) ?? f; });
    const all = new Uint8Array(frames.reduce((sum, f) => sum + f.length, 0) + tail.length);
    let at = 0;
    for (const f of [...frames, tail]) { all.set(f, at); at += f.length; }
    return all;
  };
  /** A frame of `size` bytes at a "free" bitrate (bitrate index 0) and 32 kHz: the decoder takes its length from where the next one starts. */
  const free = (size: number) => (f: Uint8Array) => { const big = new Uint8Array(size); big.set(f.subarray(0, size)); big[2] = 0x08; return big; };
  // (A generator of its own, so that the same streams are made each time.)
  let seed = 0x2545f491;
  const random = (below: number) => { seed ^= seed << 13; seed ^= seed >>> 17; seed ^= seed << 5; return (seed >>> 0) % below; };
  const streams: Record<string, Uint8Array> = {
    tone: stream(77),
    // A frame cut short at the end: in its main data, in its side information, in its header.
    "cut-data": stream(10, undefined, good().subarray(0, 30)),
    "cut-side": stream(10, undefined, good().subarray(0, 12)),
    "cut-header": stream(10, undefined, good().subarray(0, 3)),
    // main_data_begin (the side information's first nine bits) asks for 511 bytes of the frames before: of the first
    // frame, which has none before it, and of a later one, before which there are not as many.
    "begin-first": stream(20, (f, i) => { if (i === 0) { f[4] = 0xff; f[5]! |= 0x80; } }),
    "begin-later": stream(20, (f, i) => { if (i === 7) { f[4] = 0xff; f[5]! |= 0x80; } }),
    "begin-all": stream(20, (f) => { f[4] = 0xff; f[5]! |= 0x80; }),
    // A bitrate index that is no bitrate (15), in one frame and in all.
    "rate-one": stream(20, (f, i) => { if (i === 5) f[2] = 0xf0; }),
    "rate-all": stream(20, (f) => { f[2] = 0xf0; }),
    // The "free" bitrate: frames whose main data is more than the decoder's buffer for it (2,880 bytes: 640 kbit/s at
    // 32 kHz, the most the decoder allows), more than it allows at all, and fewer than a frame's own parts.
    "free-2880": stream(6, free(2880)),
    "free-4000": stream(4, free(4000)),
    "free-24": stream(30, free(24)),
    // Lengths the main data does not have: part2_3_length and big_values at their most, and scale factors of 4 and 3
    // bits each (scalefac_compress 15) in a granule said to hold 4 bits.
    "lengths-most": stream(20, (f) => { f[6]! |= 0x3f; f[7] = 0xff; f[8]! |= 0xfe; }),
    "lengths-scale": stream(20, (f) => { f[6]! &= 0xc0; f[7] = 0x10 | (f[7]! & 0x03); f[9]! |= 0x01; f[10]! |= 0xe0; }),
    // Layers II and I by their headers, with a frame cut short at the end, and layer II with a CRC word that is not there.
    "layer2-cut": stream(6, (f) => { f[1] = 0xfd; f.fill(0xa5, 4); }, good().subarray(0, 6).map((b, i) => (i === 1 ? 0xfd : b))),
    "layer1-cut": stream(6, (f) => { f[1] = 0xff; f.fill(0x5a, 4); }, good().subarray(0, 6).map((b, i) => (i === 1 ? 0xff : b))),
    "layer2-crc": stream(3, (f) => { f[1] = 0xfc; }, Uint8Array.of(0xff, 0xfc, 0x10, 0xc0, 0x12)),
  };
  // And the tone with a few bytes of each frame's header and side information changed at random, a stream each.
  for (let n = 0; n < 48; n++) streams[`random-${n}`] = stream(12, (f) => { for (let k = 0; k < 1 + random(4); k++) f[1 + random(21)] = random(256); }, good().subarray(0, random(104)));

  let said = "";
  beforeAll(async () => {
    const m = await bootStack({ "bin/madcheck": madcheck }, {}, { mounts: "/=memfs /dev=devfs /proc=procfs" });
    for (const [name, bytes] of Object.entries(streams)) {
      const f = await m.root.openAtAsync(`tmp/${name}.mp3`, FsOpenFlags.write | FsOpenFlags.create | FsOpenFlags.truncate, 0o644);
      if (!f.ok) throw new Error(f.error);
      await f.value.writeAsync(bytes);
      await f.value.dropAsync();
    }
    said = (await m.run(`/bin/madcheck ${Object.keys(streams).map((n) => `/tmp/${n}.mp3`).join(" ")}`, 120_000)).replaceAll("\r\n", "\n");
  }, 180_000);
  const line = (name: string, guarded = true) => said.split("\n").find((l) => l.startsWith(`/tmp/${name}.mp3${guarded ? ":guarded" : ""}: `)) ?? `(nothing said of ${name})`;

  it("decodes every stream to the end of its data: no trap, and the decoder is never left going round", () => {
    const lines = said.split("\n").filter((l) => l.startsWith("/tmp/"));
    expect(lines.filter((l) => !/: frames=\d+ errors=\d{1,4} peak=\d+ end=buflen$/.test(l)), said.slice(-2000)).toEqual([]);
    expect(lines.length).toBe(2 * Object.keys(streams).length);
  });

  it("still decodes what is well formed, around a frame that is not", () => {
    // (The last frame of a stream is decoded only with the guard bytes after it.)
    // (And the guard bytes themselves are one error, a frame looked for and not found, before the data runs out.)
    expect(line("tone")).toMatch(/frames=77 errors=1 peak=[1-9]\d{5,} /);
    expect(line("tone", false)).toMatch(/frames=76 errors=0 /);
    expect(line("cut-data")).toMatch(/frames=10 errors=0 /);
    expect(line("rate-one")).toMatch(/frames=19 errors=[1-9]/);
    expect(line("rate-all")).toMatch(/frames=0 /);
  });

  it("refuses main data that is more than its buffer, main data the frames before did not leave, and samples past a frame's end", () => {
    // (The release as it was decoded all six of these, from main data copied past its buffer's end.)
    expect(line("free-2880")).toMatch(/frames=0 errors=6 /);
    expect(line("begin-first")).toMatch(/frames=19 errors=2 /);
    expect(line("begin-all")).toMatch(/frames=0 errors=21 /);
    // (Layer II frames whose bit allocations ask for more samples than the frame holds: once read from the frame after.)
    expect(line("layer2-cut")).toMatch(/frames=0 errors=6 /);
  });
});
