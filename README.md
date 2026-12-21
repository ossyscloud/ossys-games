# ossys-games

The GPL games: a component of OSSys. It holds
Chocolate Doom with Freedoom, LinCity-NG, the original LinCity (under X),
OpenTTD, Widelands, Yamagi Quake II and Vanilla Conquer's VanillaTD and VanillaRA (these three with the player's own game data). OpenTTD's music plays through ossys-lgpl's FluidSynth; Quake II's is the player's own Ogg Vorbis files, the CD's tracks in `~/Quake2/baseq2/music` (`02.ogg` to `11.ogg`) or GOG's in `~/Quake2/music` (`Track02.ogg` to `Track21.ogg`).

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

Here: `tests/sdl.spec.ts` (LinCity-NG, OpenTTD, Doom, Widelands, Quake II, VanillaTD and VanillaRA), `tests/x.spec.ts` (the original LinCity under X); `tests/media.test.ts` (OpenTTD's music through FluidSynth), `tests/checkpoint.test.ts` (Doom and LinCity-NG frozen and thawed).

## Where it lives

Its repository is named in the base's `components.json`
(https://github.com/ossyscloud/ossys-games), which pins the commit the base is
built with. In a checkout of the base it sits at `components/ossys-games`, or
`pnpm components fetch` puts it in `.cache/components/ossys-games`.
