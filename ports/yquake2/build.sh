#!/usr/bin/env bash
# Yamagi Quake II 8.80, the engine of id Software's Quake II as Yamagi Quake II keeps it, as the application
# /apps/Games/!Quake2: the program, its OpenGL ES 3 renderer and the game's own code are staged under
# .cache/ports/out/apps/Games/!Quake2, which `pnpm image` packs beside components/ossys-games/apps/Games/!Quake2
# (its !Boot, !Run and sprite).
#
# Licence: GPL-2.0-or-later (LICENSE, which also gives the licences of the code it carries: miniz, stb, glad). It is a
# separate program, built here from its own sources, unchanged, and shipped with its licence and a note of the source
# in doc/ (with this recipe); nothing of it is linked into or copied into OSSys's own code. OSSys's
# toolchains/ports/common/logto.c (BSD-3-Clause; OSSYS_LOG_TO, so that !Run is of the plain form) is linked into the
# program.
#
# No game data: Quake II's is the user's own (the full game's baseq2, or the free demo's), and the application looks
# for it in ~/Quake2/baseq2 (!Run says so when there is none). Nothing of it is in the image. Nor is the music, which
# is Ogg Vorbis files of the player's own (ripped from the CD into ~/Quake2/baseq2/music as 02.ogg to 11.ogg, or GOG's
# music directory as ~/Quake2/music, Track02.ogg to Track21.ogg): the release always builds src/client/sound/ogg.c,
# which decodes them with the stb_vorbis it carries, so music needs no library and no definition of its own.
#
# How it is built: as upstream builds it on Linux, three pieces. The program (`quake2`: client, server, sound by SDL,
# input by SDL) loads its renderer, `ref_gles3.so`, from its own directory when the video starts, and the game's
# code, `baseq2/game.so`, from the search path at each map's start, both by dlopen: so the program is linked
# `ossys-cc -dynamic` and the two libraries `-dynamic -shared -fPIC` (ADR 0027; they are always Asyncify'd), all with
# threads (SDL's audio has a thread of its own, which runs while the renderer and the game are loaded). The renderer
# calls SDL's functions in the program and GL by the pointers SDL_GL_GetProcAddress gives (its glad loader), so the
# program is linked with every function of OpenGL ES (libGLESv2.a whole) and with the SDL functions the renderer
# names (-u, from the list the renderer's own link reports). Quake II leaves a frame by longjmp at an error
# (ERR_DROP), so the program has Asyncify as every program with setjmp has.
#
# Left out: SDL 3 (OSSys has SDL 2), OpenAL (sound is SDL's), cURL (no downloads from servers), the backtrace on a
# crash (execinfo), and the other renderers (OpenGL 1.4 and 3.2, which want desktop GL, the GL ES 1 one, and the
# software renderer). The sources are compiled as the release's Makefile lists them (its lists are read from it), with
# the definitions it gives for Linux with SDL 2, one by one here: its Makefile asks the build machine's pkg-config and
# sdl2-config, and its CMake file wants CMake 3.31.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
here="$(port yquake2)"
"$(port gles)/build.sh"
"$(port sdl2)/build.sh"

export OSSYS_CC_THREADS=1
dev="$ports/dev-threads" version=8.80 tag=QUAKE2_8_80
stage="$out/apps/Games/!Quake2"
jobs="${YQUAKE2_JOBS:-4}"
build="$ports/yquake2-build"
up_to_date yquake2 "$repo/.cache/sysroot-threads/.built-from" "$(port common)/logto.c" "$(port sdl2)/build.sh" "$dev"/lib/lib{SDL2,GLESv2}.a \
  && [ -f "$stage/quake2" ] && [ -f "$stage/ref_gles3.so" ] && [ -f "$stage/baseq2/game.so" ] && exit 0

url="https://github.com/yquake2/yquake2/archive/refs/tags/$tag.tar.gz" sha=1e03a46bc74f727c0da7177814b8db580371be2ee0ecf9d837d01ebd78e7cedd
file="$ports/yquake2-$version.tar.gz"
[ -f "$file" ] || curl -fsSL -o "$file" "$url"
echo "$sha  $file" | sha256sum -c - >/dev/null
src="$ports/yquake2-$version-src"
rm -rf "$src" && mkdir -p "$src" && tar -xzf "$file" -C "$src" --strip-components=1

# --- The source lists, from the release's Makefile: a "NAME := \" (or "=") block of .o names. ---
make_list() { # <variable>: the .c files of its first block
  awk -v v="$1" '$1 == v && ($2 == ":=" || $2 == "=") { on = 1; next } on { print; if ($0 !~ /\\$/) exit }' "$src/Makefile" \
    | grep -o 'src/[A-Za-z0-9_./-]*\.o' | sed 's/\.o$/.c/'
}
client=($(make_list CLIENT_OBJS_)
  src/common/unzip/ioapi.c src/common/unzip/unzip.c src/common/unzip/miniz/miniz.c src/common/unzip/miniz/miniz_tdef.c src/common/unzip/miniz/miniz_tinfl.c
  src/client/input/sdl2.c src/client/vid/glimp_sdl2.c
  src/backends/unix/main.c src/backends/unix/network.c src/backends/unix/signalhandler.c src/backends/unix/system.c src/backends/unix/shared/hunk.c)
renderer=($(make_list REFGL3_OBJS_) src/client/refresh/gl3/glad-gles3/src/glad.c src/backends/unix/shared/hunk.c)
game=($(make_list GAME_OBJS_))
[ "${#client[@]}" -gt 70 ] && [ "${#renderer[@]}" -gt 20 ] && [ "${#game[@]}" -gt 40 ] \
  || { echo "port: yquake2: the Makefile's source lists have changed (${#client[@]}, ${#renderer[@]}, ${#game[@]} files)" >&2; exit 1; }
for f in "${client[@]}" "${renderer[@]}" "${game[@]}"; do [ -f "$src/$f" ] || { echo "port: yquake2: no $f" >&2; exit 1; }; done

# The Makefile's flags for Linux with SDL 2, no cURL, no OpenAL, no execinfo, XDG directories; -O2, as it asks. Its
# -fvisibility=hidden matters: the program and both libraries have hunk.c's variables, each its own, and only GetRefAPI
# and GetGameAPI are exported (Q2_DLL_EXPORTED). (ossys-cc defines __linux__ but not the older __linux, by which
# src/backends/generic/misc.c finds the program's own path in /proc.)
common=(-O2 -pthread -dynamic -fvisibility=hidden -w -std=gnu99 -fno-strict-aliasing -fwrapv -fno-common -D__linux=1
  -DYQ2OSTYPE='"Linux"' -DYQ2ARCH='"wasm32"' -DNOUNCRYPT -I"$dev/include/SDL2" -I"$dev/include" -D_REENTRANT)
cflags_client=("${common[@]}" -DUSE_XDG)
cflags_renderer=("${common[@]}" -fPIC -DYQ2_GL3_GLES3 -DYQ2_GL3_GLES -I"$src/src/client/refresh/gl3/glad-gles3/include")
cflags_game=("${common[@]}" -fPIC)

rm -rf "$build" && mkdir -p "$build"/{client,renderer,game}
compile() { # <part> <file>...: objects in $build/<part>, named by their paths
  local part="$1" f o pids=() fail=0; shift
  local -n flags="cflags_$part"
  for f in "$@"; do
    o="$build/$part/$(echo "${f#src/}" | tr / _ | sed 's/\.c$/.o/')"
    ( nice "$CC" "${flags[@]}" -c "$src/$f" -o "$o" >"$o.log" 2>&1 || { tail -20 "$o.log" >&2; exit 1; } ) &
    pids+=($!)
    if [ "${#pids[@]}" -ge "$jobs" ]; then wait "${pids[0]}" || fail=1; pids=("${pids[@]:1}"); fi
  done
  for f in "${pids[@]}"; do wait "$f" || fail=1; done
  [ "$fail" = 0 ] || { echo "port: yquake2: compiling the $part failed" >&2; exit 1; }
}
compile client "${client[@]}"
compile renderer "${renderer[@]}"
compile game "${game[@]}"

# --- The libraries: what they leave undefined is the program's (the C library's, SDL's). ---
quietly "$build/renderer.log" "$CC" -pthread -dynamic -shared -o "$build/ref_gles3.so" "$build"/renderer/*.o
quietly "$build/game.log" "$CC" -pthread -dynamic -shared -o "$build/game.so" "$build"/game/*.o
# (The SDL functions the renderer calls: each is pulled into the program, which exports it.)
sdl_wanted=($(node "$here/imports.ts" "$build/ref_gles3.so" '^SDL_'))
[ "${#sdl_wanted[@]}" -gt 3 ] || { echo "port: yquake2: the renderer names no SDL function?" >&2; exit 1; }
undefined=()
for f in "${sdl_wanted[@]}"; do undefined+=("-Wl,-u,$f"); done

# --- The program. ---
"$CC" -pthread -O2 -Wall -Werror -c "$(port common)/logto.c" -o "$build/logto.o"
quietly "$build/link.log" "$CC" -pthread -dynamic -o "$build/quake2" "$build"/client/*.o "$build/logto.o" "${undefined[@]}" \
  -L"$dev/lib" -lSDL2 -Wl,--whole-archive "$dev/lib/libGLESv2.a" -Wl,--no-whole-archive -lm
# (Everything the libraries import from "env" must be the program's.)
node "$here/imports.ts" --check "$build/quake2" "$build/ref_gles3.so" "$build/game.so"

# --- Stage the program, its libraries and its licence. ---
rm -rf "$stage" && mkdir -p "$stage/baseq2" "$stage/doc"
install -m 755 "$build/quake2" "$stage/quake2"
install -m 644 "$build/ref_gles3.so" "$stage/ref_gles3.so"
install -m 644 "$build/game.so" "$stage/baseq2/game.so"
install -m 644 "$src/LICENSE" "$stage/doc/LICENSE"
install -m 644 "$src/README.md" "$src/CHANGELOG" "$src/doc/020_installation.md" "$stage/doc/"
# A note of the source (the GPL asks it of whoever distributes the program): the release, and what is linked in, with
# this recipe copied beside it and the libraries' licences in libraries/.
mkdir -p "$stage/doc/ossys" "$stage/doc/libraries"
install -m 644 "$here/build.sh" "$here/imports.ts" "$stage/doc/ossys/"
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot-threads/.built-from")"
tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$stage/doc/libraries/musl.COPYRIGHT"
sdl_version="$(sed -n 's/^Version: *//p' "$dev/lib/pkgconfig/sdl2.pc")"
install -m 644 "$ports/SDL2-$sdl_version/LICENSE.txt" "$stage/doc/libraries/SDL2.LICENSE.txt"
cat > "$stage/doc/SOURCE" <<EOT
Yamagi Quake II $version, as built for OSSys: the program /apps/Games/!Quake2/quake2, its OpenGL ES 3 renderer
ref_gles3.so, and the game's code baseq2/game.so (Quake II's own game, "baseq2"). No game data is shipped: Quake II's
is the player's own.

Nor is music shipped. The game plays the CD's tracks as Ogg Vorbis files of the player's own, decoded by the
stb_vorbis Yamagi Quake II carries: tracks ripped from the CD go in ~/Quake2/baseq2/music as 02.ogg to 11.ogg, and the
GOG release's music directory goes beside baseq2, as ~/Quake2/music with Track02.ogg to Track21.ogg in it
(020_installation.md, here, says how to rip them). The game's menu has the music's switch and volume (Options).

Yamagi Quake II is free software under the GNU General Public License, version 2 or (at your option) any later
version; LICENSE, here, gives it and the licences of the code it carries (miniz, stb, glad).

  The release:  $url
                SHA-256 $sha
                (GitHub's archive of the repository's tag)

OSSys changed none of the release's files. ossys/build.sh (OSSys's components/ossys-games/ports/yquake2/build.sh,
copied here) compiles the sources the release's Makefile lists for Linux with SDL 2, with its definitions, without
cURL, OpenAL or execinfo, and builds the OpenGL ES 3 renderer alone; ossys/imports.ts is a helper of the build that
reads what the libraries import.

Compiled for WebAssembly by OSSys's ossys-cc (clang and wasm-ld of wasi-sdk 34.0, with threads, then Binaryen's
Asyncify and a pass that checks for signals in its loops), the program able to load libraries and the two
libraries loaded by it (OSSys's dynamic linking), and statically linked with, each built by its recipe in OSSys's
toolchains/ports:
  SDL $sdl_version with OSSys's video driver (the zlib licence: libraries/SDL2.LICENSE.txt);
  OSSys's OpenGL ES 2.0 and 3.0 and EGL (toolchains/ports/gles; Khronos's headers, under the MIT licence as their
    files say), which call WebGL 2 in the browser;
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception);
  and OSSys's logto.c (BSD-3-Clause), which sends what the program prints to the system log.
EOT
mark_built yquake2
size() { echo "$(( $(stat -c %s "$1") / 1024 )) KiB"; }
echo "port: yquake2 $version -> $stage: program $(size "$stage/quake2"), renderer $(size "$stage/ref_gles3.so"), game $(size "$stage/baseq2/game.so")"
