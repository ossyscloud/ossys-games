#!/usr/bin/env bash
# Chocolate Doom 3.1.1, the faithful port of the released Doom engine, as the application
# /apps/Games/!Doom, with Freedoom's game data (components/ossys-games/ports/freedoom): the program is staged under
# .cache/ports/out/apps/Games/!Doom, which `pnpm image` packs beside components/ossys-games/apps/Games/!Doom
# (its !Boot, !Run and sprite).
#
# Licence: GPL-2.0-or-later (COPYING.md). It is a separate program, built here from its own
# sources with one change (patches/0001-picture.patch, under the same licence: the 320 by 200 picture is handed to
# the desktop at its own size, SDL_OSSYS_PresentPicture, and scaled there, not by the game), and shipped with its
# licence and a note of the source in doc/ (with this recipe, the patch and the freeze list); nothing of it is
# linked into or copied into OSSys's own code. Only chocolate-doom is built (not Heretic, Hexen, Strife, the
# setup program or the dedicated server).
#
# What it needs: SDL2 and SDL2_mixer (the ports, threads only: toolchains/ports/sdl2-libs). Left
# out: SDL2_net (no network play), libsamplerate, libpng and FluidSynth (the sources' own
# #ifdefs), and textscreen's file chooser and "open a page" (fork, system): of textscreen only
# the screen driver that the ENDOOM page uses is built. Nothing forks or longjmps, so the program
# is built without Asyncify (OSSYS_CC_NOASYNCIFY=1).
#
# Its waits can be frozen for a suspended session: the program is linked keeping its
# function names ($build/chocolate-doom), and packages/cli/src/freeze-build.ts makes the staged one of it with the
# wait-path list chocolate-doom.freeze beside this file (ossys-cc gives no list to a program with threads). The list
# is recorded again with packages/cli/src/freeze-list.ts on $build/chocolate-doom, as its header says; no rebuild.
#
# Music: Doom's MUS music is played by the game's own OPL (Adlib) emulation, through SDL_mixer's
# music hook, with the GENMIDI lump of the game data; it needs no MIDI support in SDL_mixer.
#
# No CMake needed: the sources are compiled one by one, the lists being the release's own
# (src/CMakeLists.txt, src/doom/CMakeLists.txt, opl/, pcsound/), and config.h written here.
# The tarball is GitHub's tag archive, checked here.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
here="$(port chocolate-doom)"
"$(port sdl2-libs)/build.sh"
"$(port freedoom)/build.sh"

export OSSYS_CC_THREADS=1 OSSYS_CC_NOASYNCIFY=1
dev="$ports/dev-threads" version=3.1.1
stage="$out/apps/Games/!Doom"
jobs="${DOOM_JOBS:-4}"
build="$ports/chocolate-doom-build"
finish() { node "$repo/packages/cli/src/freeze-build.ts" "$build/chocolate-doom" "$here/chocolate-doom.freeze" "$stage/chocolate-doom"; }
up_to_date chocolate-doom "$repo/.cache/sysroot-threads/.built-from" "$here"/patches/*.patch "$(port sdl2)/build.sh" "$(port sdl2-mixer)/build.sh" "$(port libvorbis)/build.sh" "$dev"/lib/libSDL2{,_mixer}.a \
  && [ -f "$build/chocolate-doom" ] && [ -f "$stage/chocolate-doom" ] && { finish; exit 0; }

url="https://github.com/chocolate-doom/chocolate-doom/archive/refs/tags/chocolate-doom-$version.tar.gz" sha=1edcc41254bdc194beb0d33e267fae306556c4d24110a1d3d3f865717f25da23
file="$ports/chocolate-doom-$version.tar.gz"
[ -f "$file" ] || curl -fsSL -o "$file" "$url"
echo "$sha  $file" | sha256sum -c - >/dev/null
src="$ports/chocolate-doom-$version-src"
rm -rf "$src" && mkdir -p "$src" && tar -xzf "$file" -C "$src" --strip-components=1
for p in "$here"/patches/*.patch; do patch -s -p1 -d "$src" < "$p"; done

rm -rf "$build" && mkdir -p "$build"
cat > "$build/config.h" <<EOT
#define PACKAGE_NAME "Chocolate Doom"
#define PACKAGE_TARNAME "chocolate-doom"
#define PACKAGE_VERSION "$version"
#define PACKAGE_STRING "Chocolate Doom $version"
#define PROGRAM_PREFIX "chocolate-"
#define HAVE_DIRENT_H 1
#define HAVE_DECL_STRCASECMP 1
#define HAVE_DECL_STRNCASECMP 1
EOT

# The source lists, from the release's own CMake files (a set(NAME ...) or add_library(name STATIC ...) block).
cmake_list() { # <file> <start pattern>: the .c names in the block
  awk -v pat="$2" 'index($0, pat) == 1 { on = 1 } on { print } on && /\)/ { exit }' "$1" | grep -o '[A-Za-z0-9_./-]*\.c\b' || true
}
files=()
for f in $(cmake_list "$src/src/CMakeLists.txt" "set(COMMON_SOURCE_FILES") \
         $(cmake_list "$src/src/CMakeLists.txt" "set(GAME_SOURCE_FILES") \
         $(cmake_list "$src/src/CMakeLists.txt" "set(DEHACKED_SOURCE_FILES"); do files+=("src/$f"); done
for f in $(cmake_list "$src/src/doom/CMakeLists.txt" "add_library(doom"); do files+=("src/doom/$f"); done
for f in $(cmake_list "$src/opl/CMakeLists.txt" "add_library(opl"); do files+=("opl/$f"); done
for f in $(cmake_list "$src/pcsound/CMakeLists.txt" "add_library(pcsound"); do files+=("pcsound/$f"); done
files+=(textscreen/txt_sdl.c textscreen/txt_utf8.c)
# net_gui.c is the "waiting for game start" screen of network play, built from textscreen's widgets: with no
# network play there is nothing to wait for, and a stand-in takes its place.
kept=()
for f in "${files[@]}"; do [ "$f" = src/net_gui.c ] || kept+=("$f"); done
files=("${kept[@]}" ../chocolate-doom-build/net_gui_stub.c)
printf 'void NET_WaitForLaunch(void) {}\n' > "$build/net_gui_stub.c"
[ "${#files[@]}" -gt 120 ] || { echo "port: chocolate-doom: the source lists have changed (${#files[@]} files)" >&2; exit 1; }
# (The Windows-only files compile to nothing elsewhere, as in the release's own build; z_native.c is the zone allocator.)
# i_main.c's main, with the SDL_main of SDL2main, is what the program starts at.
cflags=(-O2 -pthread -w -std=gnu99 -I"$build" -I"$src/src" -I"$src/src/doom" -I"$src/opl" -I"$src/pcsound" -I"$src/textscreen" -I"$dev/include/SDL2" -I"$dev/include" -D_REENTRANT -DDISABLE_SDL2NET=1)
objs=()
for f in "${files[@]}"; do objs+=("$build/$(echo "$f" | tr / _).o"); done
pids=()
fail=0
for i in "${!files[@]}"; do
  ( nice "$CC" "${cflags[@]}" -c "$src/${files[$i]}" -o "${objs[$i]}" >"${objs[$i]}.log" 2>&1 || { tail -20 "${objs[$i]}.log" >&2; exit 1; } ) &
  pids+=($!)
  if [ "${#pids[@]}" -ge "$jobs" ]; then wait "${pids[0]}" || fail=1; pids=("${pids[@]:1}"); fi
done
for pid in "${pids[@]}"; do wait "$pid" || fail=1; done
[ "$fail" = 0 ] || { echo "port: chocolate-doom: compile failed" >&2; exit 1; }
quietly "$build/link.log" "$CC" -pthread -o "$build/chocolate-doom" "${objs[@]}" \
  -L"$dev/lib" -lSDL2_mixer -lvorbisfile -lvorbis -logg -lSDL2 -lm

# --- Stage the program, with its licence and the game data. ---
rm -rf "$stage" && mkdir -p "$stage/doc"
finish
install -m 644 "$src/COPYING.md" "$src/AUTHORS" "$stage/doc/"
cp -r "$ports/freedoom-data/." "$stage/"
# A note of the source (the GPL asks it of whoever distributes the game): the release, what is linked in, with this
# recipe and the freeze list copied beside it and the libraries' licences in libraries/.
mkdir -p "$stage/doc/ossys" "$stage/doc/libraries"
install -m 644 "$here/build.sh" "$here/chocolate-doom.freeze" "$here"/patches/*.patch "$stage/doc/ossys/"
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot-threads/.built-from")"
tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$stage/doc/libraries/musl.COPYRIGHT"
# (The versions linked are read from the libraries' pkg-config files; their sources are unpacked beside this one.)
pc_version() { sed -n 's/^Version: *//p' "$dev/lib/pkgconfig/$1.pc"; }
sdl_version="$(pc_version sdl2)" mixer_version="$(pc_version SDL2_mixer)" vorbis_version="$(pc_version vorbis)" ogg_version="$(pc_version ogg)"
install -m 644 "$ports/SDL2-$sdl_version/LICENSE.txt" "$stage/doc/libraries/SDL2.LICENSE.txt"
install -m 644 "$ports/SDL2_mixer-$mixer_version/LICENSE.txt" "$stage/doc/libraries/SDL2_mixer.LICENSE.txt"
install -m 644 "$ports/libvorbis-$vorbis_version/COPYING" "$stage/doc/libraries/libvorbis.COPYING"
install -m 644 "$ports/libogg-$ogg_version/COPYING" "$stage/doc/libraries/libogg.COPYING"
cat > "$stage/doc/SOURCE" <<EOT
Chocolate Doom $version, as built for OSSys: the program /apps/Games/!Doom/chocolate-doom (Chocolate Doom's Doom
engine only: not its Heretic, Hexen and Strife, setup program or server), with Freedoom's game data.

Chocolate Doom is free software under the GNU General Public License, version 2 or (at your option) any later
version (COPYING.md, here; the sources say which version; AUTHORS, here, names its authors).

  The release:  $url
                SHA-256 $sha
                (GitHub's archive of the repository's tag)

OSSys changed one of the release's files, src/i_video.c, by ossys/0001-picture.patch (patch -p1 in the release's
directory; under Chocolate Doom's licence), which says what it changes and why: the game's 320 by 200 picture is
given to the desktop at its own size and scaled there. ossys/build.sh (OSSys's components/ossys-games/ports/chocolate-doom/build.sh, copied
here) builds it without CMake: it compiles the sources the release's CMake files list, one by one, and writes
config.h (its text is in the recipe). It leaves out network play, of which only one function is called: the
release's src/net_gui.c (the screen that waits for a network game to start) is replaced by a stand-in of one line,
void NET_WaitForLaunch(void) {}, written by the recipe. Of textscreen only txt_sdl.c and txt_utf8.c are built, for
the ENDOOM screen.

The game data is Freedoom 0.13.0 (freedoom1.wad, freedoom2.wad, unchanged), under the BSD-3-Clause licence
(Freedoom-COPYING.txt, here, with Freedoom-CREDITS.txt and Freedoom-CREDITS-MUSIC.txt), from
https://github.com/freedoom/freedoom/releases/download/v0.13.0/freedoom-0.13.0.zip, SHA-256
3f9b264f3e3ce503b4fb7f6bdcb1f419d93c7b546f4df3e874dd878db9688f59 (OSSys's components/ossys-games/ports/freedoom/build.sh). No
other game data is shipped.

Compiled for WebAssembly by OSSys's ossys-cc (clang and wasm-ld of wasi-sdk 34.0, with threads, then a Binaryen pass
that checks for signals in its loops), and statically linked with, each built by its recipe in OSSys's
toolchains/ports:
  SDL $sdl_version with OSSys's video driver (the zlib licence: libraries/SDL2.LICENSE.txt);
  SDL_mixer $mixer_version with its own dr_flac and minimp3 (the zlib licence: libraries/SDL2_mixer.LICENSE.txt;
    dr_flac public domain or MIT-0, minimp3 public domain, as their files say);
  libvorbis $vorbis_version and libogg $ogg_version (BSD-3-Clause: libraries/libvorbis.COPYING, libraries/libogg.COPYING);
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception).
The program is linked keeping its functions' names, and the installed one is then made by OSSys's
packages/cli/src/freeze-build.ts with the list ossys/chocolate-doom.freeze (Binaryen's Asyncify on the listed
functions only, so that the game can be frozen at its waits for a suspended session).
EOT
mark_built chocolate-doom
echo "port: chocolate-doom $version -> $stage: program $(( $(stat -c %s "$stage/chocolate-doom") / 1024 )) KiB, data $(du -sk --exclude=chocolate-doom "$stage" | cut -f1) KiB"
