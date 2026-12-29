# ossys-games

The GPL games: a component of OSSys. It holds
Chocolate Doom with Freedoom, LinCity-NG, the original LinCity (under X),
OpenTTD, Freeciv, Widelands, Yamagi Quake II, Vanilla Conquer's VanillaTD and VanillaRA, Open Annihilation, and ScummVM (these five with the player's own game data: ScummVM's launcher adds a game from a directory of the player's, and no game is here, in the image or in a test; it is built with every engine its release counts as stable that OSSys has the libraries for, 106 of them, and decodes MP3 with libmad, `ports/libmad`, which is here for its licence, the GPL, and FLAC with libFLAC, the base's `flac`; `SCUMMVM_ENGINES=classic` builds the 16 best-known engines alone, a program a third of the size). Chocolate Doom has one patch, `ports/chocolate-doom/patches`: its picture is handed to the desktop at its own size and scaled there. OpenTTD's music plays through ossys-lgpl's FluidSynth; Quake II's is the player's own Ogg Vorbis files, the CD's tracks in `~/Quake2/baseq2/music` (`02.ogg` to `11.ogg`) or GOG's in `~/Quake2/music` (`Track02.ogg` to `Track21.ogg`).

Freeciv (`ports/freeciv`, `apps/Games/!Freeciv`) is its SDL 2 client and its server with the computer players, which
the client starts for a game on this computer and which ends with it. Of the release's data it has every ruleset but
the empty one, the scenarios but two, the tileset amplio2 and its flags, two small tilesets for maps of hexagons
(isophex and hex2t), and the sounds and the music, but for one sound: each of these has a licence that `doc/SOURCE`
states with where it was found. The other tilesets are left out for
their size, or because they name artists nobody knows. The theme's icons from Ubuntu's Human theme, whose licence cannot
be combined with the GPL, are drawn anew by `theme-icons.py`. The mouse: select chooses a unit or a city, and held sends
the unit there; menu centres the map, and held opens a menu for the place. The keys: the arrows or the keypad move the
unit, with Shift the map; B founds a city; W passes on to the next unit; Shift-Return ends the turn. A game saves itself
every fifth turn and as it is left, in `~/.local/share/freeciv/saves`, and keeps the three newest of those saves.

Between people: Join Game takes the name and port of a Freeciv 3.2 server elsewhere (a network relay is needed), whose
map may be of hexagons. `freeciv-host` in a Terminal runs a game that others can join, for as long as it is open, with a
password unless `-n` says not; `freeciv-host -h` says how people outside reach it (`ssh -R` to a computer of your own, or
a tunnel's forwarded port). Who joins has the command level "basic": no command that uses a file or changes the game's
settings. The public server list, looking on the local network, and the add-on installer are not here.

Open Annihilation (`ports/open-annihilation`, `apps/Games/!OpenAnnihilation`) is an independent engine for the game data of
Total Annihilation (1997), under the GPL, version 3 only: a separate program here, as Vanilla Conquer is. The data is the
player's own folder, as `~/OpenAnnihilation`. Its project keeps all rights in its icons, so none is here: `icons.py` draws
others. It makes no request over HTTP (`patches/0004`), so maps and mods are files the player puts in its folder.

Licence: GPL (each game's own). NOTICE says which files are under which
licence; OSSys's own files here (the recipes, the scripts, the applications and the tests) are under GPL-2.0-or-later, as the component is.

Optional: an image built without it simply has none of its applications. It
builds on the base and on ossys-lgpl.

## How it is built

`pnpm ports`, in the base, runs the recipes `component.json` lists under
`ports`, in that order, after the base's own and those of the components this
one needs; a recipe not listed is run by another that needs it. Each recipe
sources the base's `toolchains/ports/lib.sh` (through `OSSYS_ROOT`) and names
another recipe, of this component or any other, as `port <name>`, found along
`OSSYS_PORTS_PATH`. What a recipe installs goes into the base's cache
(`.cache/ports`), as for the base's own.

The applications (`apps`, under `apps/` here, each at its place under /apps)
are packed into the image by the base's `pnpm image`, with what the recipes
stage for them.

## Tests

Its own tests are in `tests/`: Vitest files (`*.test.ts`, the whole stack in
Node) and Playwright specs (`*.spec.ts`, the desktop in a browser). They import
the base's helpers only from `@ossys/test-kit` (the base's packages/test-kit),
so they are run from a base checkout, against the image as built there:

    pnpm components check ossys-games            # its Vitest files, and its specs in Chromium
    pnpm components check ossys-games --record   # the same; once they pass, `tested-with` in component.json

The base's `pnpm check` runs them when this component's files have changed,
and `pnpm check:full` always, in both browsers. The base's own tests do not
assume this component. The recipes' own tests (`ports/<name>/test/run.ts`) are
run by hand with node, as each says. `component.json`'s `tests` lists them all.

Here: `tests/sdl.spec.ts` (LinCity-NG, OpenTTD, Freeciv, alone and joining a game of `freeciv-host`'s through the relay, Doom, Widelands, Quake II, VanillaTD, VanillaRA, Open Annihilation, and ScummVM's launcher and its own test engine, which also plays an MP3 and a FLAC track made by the test), `tests/x.spec.ts` (the original LinCity under X); `tests/media.test.ts` (OpenTTD's music through FluidSynth; Freeciv's server playing a small game of computer players, keeping the newest of its saves, and going on from one; and libmad, with the two fixes its recipe applies, given MP3 streams that are not well formed, in the recipe's own `madcheck`), `tests/checkpoint.test.ts` (Doom and LinCity-NG frozen and thawed).

## Corresponding source

What an OSSys image carries from this component is built from three things, which
together are its complete corresponding source, with the scripts that control its
compilation and installation:

- each program's upstream release, which its recipe (`ports/<name>/build.sh`) names by
  URL and SHA-256 and refuses in any other form (the image's
  `/usr/share/doc/<name>/SOURCE`, or an application's `doc/SOURCE`, repeats both);
- this repository at the commit the base's `components.json` pins: the recipes, the
  patches, the files compiled with the programs, and the edits the recipes make in place;
- the base repository at the commit the image was built from: its `toolchains/` (`lib.sh`,
  `ossys-cc`, the C library's port, the scripts that pin the compilers) and the files of
  its own that recipes compile in (`packages/c` among them).

Whoever distributes binaries built from this component (an image, or a site that serves
one: a browser fetching the image's files receives copies of them) must give those who
receive them that source, under the same licence. The way that suits every licence here
is to offer it from the same place as the binaries: copies of this repository and of the
base at their commits, and a copy of each release the recipes name, since those addresses
are third parties' and may change. For programs under version 3 of the GPL, LGPL or AGPL
sent over a network, that equivalent access from the same place (or from another server
the distributor makes sure stays available) is what the licence asks (GPL-3.0 section
6(d)). For programs under version 2 of the GPL or 2.1 of the LGPL, and under version 3
only with copies on a physical medium (GPL-3.0 section 6(b)), a written offer will do
instead (GPL-2.0 section 3(b), LGPL-2.1 section 6(c)), worded for instance:

    For at least three years from the date you received this copy, <distributor> will
    give anyone who asks, for no more than the cost of making and sending it, a complete
    machine-readable copy of the corresponding source of the programs in this OSSys
    image that are under the GNU GPL, LGPL or AGPL, on a medium customarily used for
    software interchange. Write to <address>. Each program's SOURCE note in
    /usr/share/doc (or its application's doc/) names its release, the changes made to
    it and the recipe it was built with.

Two of OpenTTD's base sets are shipped compiled, and their sources are archives of their
own, which the OpenTTD recipe fetches into the build's cache (not into the image) so that a
site's mirror of the releases holds them with the rest: OpenGFX's, upstream's repository at
the tag 8.0 (https://github.com/OpenTTD/OpenGFX/archive/refs/tags/8.0.tar.gz), of which the
OSSys project keeps a copy at https://github.com/ossyscloud/OpenGFX, which must exist
wherever OpenGFX is served; and OpenSFX's
(https://cdn.openttd.org/opensfx-releases/1.0.3/opensfx-1.0.3-source.tar.xz). OpenMSX's
source is shipped in the application's `doc/`. The recipe's SOURCE note gives each one's
SHA-256.

## Where it lives

Its repository is named in the base's `components.json`
(https://github.com/ossyscloud/ossys-games), which pins the commit the base is
built with. In a checkout of the base it sits at `components/ossys-games`, or
`pnpm components fetch` puts it in `.cache/components/ossys-games`.
