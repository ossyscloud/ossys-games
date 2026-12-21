#!/usr/bin/env bash
# Vanilla Conquer, the portable engine of the first two real-time strategy games Westwood Studios built on it, made
# from the source Electronic Arts released, as two applications from the one source: /apps/Games/!VanillaTD (the
# program vanillatd, for the game data of 1995's Tiberian Dawn) and /apps/Games/!VanillaRA (vanillara, for 1996's Red
# Alert). The programs are staged under .cache/ports/out/apps/Games/!VanillaTD and !VanillaRA, which `pnpm image` packs
# beside components/ossys-games/apps/Games/!VanillaTD and !VanillaRA (their !Boot, !Run and sprite).
#
# Licence: GPL-3.0 (License.txt), with additional terms from Electronic Arts under the GPL's section 7, at the end of
# License.txt: no trademark or publicity rights are granted, and a modification may not be distributed using any
# Electronic Arts trademark or claiming any affiliation with it; every copy must carry that notice and those terms;
# whoever takes on contractual liability for it indemnifies Electronic Arts; modified versions must be marked as
# such and not identified as the original program; and a further disclaimer of warranty. So the applications carry
# Vanilla Conquer's own names, not the games' (the games' names appear only where !Run and the documents say which
# game data each program reads), License.txt is shipped whole in doc/, and doc/SOURCE says that this build is
# modified, and how. It is a separate program, built here from its own sources and shipped with its licence and a
# note of the source in doc/ (with this recipe and OSSys's sound driver); nothing of it is linked into or copied
# into OSSys's own code.
#
# No game data: it is the player's own (the games were given away as freeware by their publisher; see !Run), and
# each application looks for it in a directory of /home (~/VanillaTD, ~/VanillaRA). Nothing of it is in the image.
#
# How it is built: the release's CMake as a cross build (the build machine's cmake and ninja, a toolchain file
# naming ossys-cc and ossys-c++), with SDL 2 for the picture, the keyboard and the mouse (OSSys's video driver),
# threads (SDL's sound has a thread of its own), no exceptions (the sources throw none) and no Asyncify (nothing forks
# or longjmps: OSSYS_CC_NOASYNCIFY=1). Its sound is OpenAL's or DirectSound's or none; OpenAL Soft is LGPL and not a
# port of the base, so the game's sound goes through SDL's audio instead: soundio_sdl.cpp, beside this recipe
# (OSSys's, under the GPL-3.0 as part of the program), implements the small interface its OpenAL driver implements
# (soundio_imp.h), mixing the game's streams in SDL's audio callback; the recipe puts it in the place of the release's
# soundio_null.cpp in the list that builds without OpenAL (common/CMakeLists.txt), with soundio_common.cpp (the
# release's own mixer of sound effects and music, which calls that interface). The movies' sound (vqaaudio) stays
# the release's silent one. Left out: network play (NETWORKING=OFF), the scenario editor, the Remastered
# Collection's libraries, the modding tools and the unit tests.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
here="$(port vanilla-conquer)"
"$(port sdl2)/build.sh"
OSSYS_PORT_THREADS=1 "$(port libcxx)/build.sh"

export OSSYS_CC_THREADS=1 OSSYS_CC_NOASYNCIFY=1
dev="$ports/dev-threads"
commit=9103a8e5aa9189ac222b74b5e439d0ae2c4fc39a sha=f075f2cd0249f873bd1197dbc7c298aa89f0c3c4829a5d50af1148d4fb9e4f8d
jobs="${VANILLA_CONQUER_JOBS:-4}"
build="$ports/vanilla-conquer-build"
td="$out/apps/Games/!VanillaTD" ra="$out/apps/Games/!VanillaRA"
up_to_date vanilla-conquer "$repo/.cache/sysroot-threads/.built-from" "$(port sdl2)/build.sh" "$here/soundio_sdl.cpp" "$(port common)/logto.c" "$dev/lib/libSDL2.a" \
  && [ -f "$td/vanillatd" ] && [ -f "$ra/vanillara" ] && exit 0
command -v cmake >/dev/null && command -v ninja >/dev/null || { echo "port: vanilla-conquer: needs cmake and ninja (scripts/setup-dev.sh installs them)" >&2; exit 1; }

# --- The source: GitHub's archive of the commit (the project tags no releases but a moving "latest"). ---
url="https://github.com/TheAssemblyArmada/Vanilla-Conquer/archive/$commit.tar.gz"
file="$ports/vanilla-conquer-$commit.tar.gz"
[ -f "$file" ] || curl -fsSL -o "$file" "$url"
echo "$sha  $file" | sha256sum -c - >/dev/null
src="$ports/vanilla-conquer-src"
rm -rf "$src" && mkdir -p "$src" && tar -xzf "$file" -C "$src" --strip-components=1
# The sound: OSSys's SDL driver in the place of the silent one, in the list built without OpenAL.
install -m 644 "$here/soundio_sdl.cpp" "$src/common/soundio_sdl.cpp"
sed -i 's|^    list(APPEND COMMONV_SRC soundio_null.cpp vqaaudio_null.cpp)$|    list(APPEND COMMONV_SRC soundio_common.cpp soundio_sdl.cpp vqaaudio_null.cpp)|' "$src/common/CMakeLists.txt"
grep -q 'soundio_common.cpp soundio_sdl.cpp vqaaudio_null.cpp' "$src/common/CMakeLists.txt" || { echo "port: vanilla-conquer: common/CMakeLists.txt has changed" >&2; exit 1; }

# --- Configure and build. ---
mkdir -p "$build/compat/linux"
# (paths_posix.cpp takes PATH_MAX from Linux's own header, which musl has no copy of: it is in <limits.h>.)
printf '#include <limits.h>\n' > "$build/compat/linux/limits.h"
cat > "$build/ossys.cmake" <<EOF
# OSSys: a cross build with ossys-cc.
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR wasm32)
set(CMAKE_C_COMPILER "$CC")
set(CMAKE_CXX_COMPILER "$repo/toolchains/musl/ossys-c++")
set(CMAKE_AR "$AR")
set(CMAKE_RANLIB "$RANLIB")
set(CMAKE_FIND_ROOT_PATH "$dev")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF
# (OSSys's logto.c, so that !Run is of the plain form: what the program prints goes where OSSYS_LOG_TO says.)
"$CC" -pthread -O2 -Wall -Werror -c "$(port common)/logto.c" -o "$build/logto.o"
rm -f "$build/CMakeCache.txt"
quietly "$build/configure.log" cmake -S "$src" -B "$build" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$build/ossys.cmake" -DCMAKE_BUILD_TYPE=Release -DCMAKE_SKIP_RPATH=ON \
  -DCMAKE_C_FLAGS="-pthread -w" -DCMAKE_CXX_FLAGS="-pthread -w -isystem $build/compat" \
  -DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG" -DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG" \
  -DCMAKE_EXE_LINKER_FLAGS="-pthread -Wl,--strip-all $build/logto.o" -DCMAKE_CXX_STANDARD_LIBRARIES="-lm" \
  -DSDL2_INCLUDE_DIR="$dev/include/SDL2" -DSDL2_LIBRARY="$dev/lib/libSDL2.a" \
  -DBUILD_VANILLATD=ON -DBUILD_VANILLARA=ON -DBUILD_REMASTERTD=OFF -DBUILD_REMASTERRA=OFF -DMAP_EDITORTD=OFF -DMAP_EDITORRA=OFF \
  -DNETWORKING=OFF -DSDL2=ON -DSDL1=OFF -DOPENAL=OFF -DBUILD_TOOLS=OFF -DBUILD_TESTS=OFF \
  -DCMAKE_DISABLE_FIND_PACKAGE_ClangFormat=ON
rm -f "$build/vanillatd" "$build/vanillara"
quietly "$build/build.log" nice ninja -C "$build" -j"$jobs" VanillaTD VanillaRA

# --- Stage each program with its licence and the note of its source. ---
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot-threads/.built-from")"
sdl_version="$(sed -n 's/^Version: *//p' "$dev/lib/pkgconfig/sdl2.pc")"
for app in td ra; do
  if [ "$app" = td ]; then stage="$td" prog=vanillatd name=VanillaTD game="Tiberian Dawn (1995)"
  else stage="$ra" prog=vanillara name=VanillaRA game="Red Alert (1996)"; fi
  rm -rf "$stage" && mkdir -p "$stage/doc/ossys" "$stage/doc/libraries"
  install -m 755 "$build/$prog" "$stage/$prog"
  install -m 644 "$src/License.txt" "$stage/doc/License.txt"
  install -m 644 "$src/README.md" "$stage/doc/README.md"
  install -m 644 "$here/build.sh" "$here/soundio_sdl.cpp" "$stage/doc/ossys/"
  tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$stage/doc/libraries/musl.COPYRIGHT"
  install -m 644 "$ports/SDL2-$sdl_version/LICENSE.txt" "$stage/doc/libraries/SDL2.LICENSE.txt"
  cat > "$stage/doc/SOURCE" <<EOT
$name, as built for OSSys: the program /apps/Games/!$name/$prog of Vanilla Conquer, for the game data of
$game, which is the player's own and is not shipped.

THIS IS A MODIFIED VERSION of Vanilla Conquer, which is itself a modified version of the source code Electronic Arts
Inc. released under the GNU General Public License, version 3, with additional terms under its section 7. It is not
the original program, it is not made, endorsed or supported by Electronic Arts or by the Vanilla Conquer project,
and no trademark of Electronic Arts is used for it. License.txt, here, is the licence and the additional terms,
unchanged; they apply to this program as a whole.

  The source:   $url
                SHA-256 $sha
                (GitHub's archive of the commit $commit of Vanilla Conquer's repository)

What OSSys changed (each change under the same licence and terms):
  - common/soundio_sdl.cpp is added (ossys/soundio_sdl.cpp, here): the game's sound through SDL's audio, in place
    of OpenAL, implementing the release's common/soundio_imp.h.
  - common/CMakeLists.txt: in the list of sources for a build without OpenAL, soundio_null.cpp is replaced by
    soundio_common.cpp and soundio_sdl.cpp (the one line is in ossys/build.sh, here).
No other file of the release is changed. ossys/build.sh (OSSys's components/ossys-games/ports/vanilla-conquer/build.sh,
copied here) builds it with the release's CMake, without network play, the scenario editor or OpenAL; the movies
have no sound.

Compiled for WebAssembly by OSSys's ossys-cc and ossys-c++ (clang and wasm-ld of wasi-sdk, with threads, then a
Binaryen pass that checks for signals in its loops), and statically linked with, each built by its recipe in OSSys's
toolchains/ports:
  SDL $sdl_version with OSSys's video driver (the zlib licence: libraries/SDL2.LICENSE.txt);
  libc++ and libc++abi, from LLVM (Apache-2.0 WITH LLVM-exception);
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception);
  and OSSys's logto.c (BSD-3-Clause), which sends what the program prints to the system log.
EOT
done
mark_built vanilla-conquer
size() { echo "$(( $(stat -c %s "$1") / 1024 )) KiB"; }
echo "port: vanilla-conquer ${commit:0:7} -> $td ($(size "$td/vanillatd")), $ra ($(size "$ra/vanillara"))"
