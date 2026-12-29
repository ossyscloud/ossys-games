#!/usr/bin/env bash
# Open Annihilation 0.9.13, an independent engine for the game data of Total Annihilation (1997), as the application
# /apps/Games/!OpenAnnihilation (the program open-annihilation). It is staged under
# .cache/ports/out/apps/Games/!OpenAnnihilation, which `pnpm image` packs beside
# components/ossys-games/apps/Games/!OpenAnnihilation (its !Boot, !Run and sprite).
#
# Licence: GPL-3.0-only (LICENSE), with parts under others (ATTRIBUTIONS.md and licenses/, all shipped in doc/). It is a
# separate program, built here from its own sources and shipped with its licence and a note of the source; nothing of it
# is linked into or copied into OSSys's own code, nor into this component's GPL-2.0-or-later programs. The project's
# icons are not used: icons.py draws others (branding/ is taken away before anything is built).
#
# No game data: it is the player's own, looked for in ~/OpenAnnihilation (see !Run). Nothing of it is in the image, and
# nothing here fetches it.
#
# How it is built: the release's CMake as a cross build, with SDL 3 (picture, sound, keyboard, mouse), threads, C++
# exceptions, and -ossys-sjlj for the setjmp of its Lua and of FreeType, so no Asyncify. First, for the build machine,
# its own oa-tool, which packs the computer player's brain, with zlib and FreeType; and the fonts by the
# project's own tool, which checks each download by its SHA-256 (the fonts, and from PyPI the fontTools that cuts them).
# Left out: the 3D renderer that needs SDL's GPU API, the online service, self-update, starting other processes, the
# folder dialogue, the screen reader, TLS and, by a patch, every download over HTTP. patches/ each say why at the head.
#
# About 17 minutes at four jobs.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
here="$(port open-annihilation)"
"$(port sdl3)/build.sh"
OSSYS_PORT_THREADS=1 "$(port libcxx)/build.sh"

export OSSYS_CC_THREADS=1
version=0.9.13 sha=5dd7209fb866e368db05c1448e39a03c2d7ae74ebb3feb719467e08112878600
dev="$ports/dev-threads" sjlj="$ports/dev-threads-sjlj"
jobs="${OPEN_ANNIHILATION_JOBS:-4}"
work="$ports/open-annihilation-build"
stage="$out/apps/Games/!OpenAnnihilation"
up_to_date open-annihilation "$repo/.cache/sysroot-threads/.built-from" "$here/build.sh" "$here/icons.py" "$here"/patches/*.patch "$here"/bench/* \
  "$(port common)/logto.c" "$dev/lib/libSDL3.a" "$sjlj/lib/libfreetype.a" && [ -f "$stage/open-annihilation" ] && exit 0
command -v cmake >/dev/null && command -v ninja >/dev/null || { echo "port: open-annihilation: needs cmake and ninja (scripts/setup-dev.sh installs them)" >&2; exit 1; }

# --- The source: GitHub's archive of the tag, with OSSys's patches and icons. ---
url="https://github.com/open-annihilation/open-annihilation/archive/refs/tags/v$version.tar.gz"
file="$ports/open-annihilation-$version.tar.gz"
[ -f "$file" ] || curl -fsSL -o "$file" "$url"
echo "$sha  $file" | sha256sum -c - >/dev/null
src="$ports/open-annihilation-src"
rm -rf "$src" "$work/game" && mkdir -p "$src" "$work/game" && tar -xzf "$file" -C "$src" --strip-components=1
for p in "$here"/patches/*.patch; do patch -s -d "$src" -p1 < "$p"; done
rm -rf "$src/branding" && mkdir "$src/branding"
python3 -I "$here/icons.py" "$src/branding"
# (The build asks git which commit it is of: not OSSys's. It then reads the release's own note.)
export GIT_CEILING_DIRECTORIES="$ports"

# --- The fonts. ---
quietly "$work/fonts.log" python3 "$src/tools/bootstrap_text_fonts.py" --deps "$work/deps" --fonts-only
fonts="$work/deps/text-fonts"
# (Noted as a recipe's own downloads are, for the list of what the image was built from.)
while read -r url sum name; do note_fetched "$url" "$sum" "$name"; done < <(PYTHONPATH="$src/tools" python3 -B -c '
import bootstrap_text_fonts as fonts
for name, url, sum in fonts.DOWNLOADS.values(): print(url, sum, name)')

# --- For the build machine: oa-tool. ---
host="$work/host"
native=(-G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=gcc -DCMAKE_CXX_COMPILER=g++ -DCMAKE_PREFIX_PATH="$host/deps"
  -DCMAKE_INSTALL_PREFIX="$host/deps" -DBUILD_SHARED_LIBS=OFF)
zlib_src="$(ls -d "$ports"/zlib-1.*/ | tail -1)" freetype_src="$(ls -d "$ports"/freetype-2.*/ | tail -1)"
mkdir -p "$host"
if [ ! -f "$host/deps/.built" ]; then
  quietly "$host/zlib.log" cmake -S "$zlib_src" -B "$host/zlib" "${native[@]}" -DZLIB_BUILD_TESTING=OFF -DZLIB_BUILD_SHARED=OFF
  quietly "$host/zlib.log" cmake --build "$host/zlib" -j "$jobs" --target install
  quietly "$host/freetype.log" cmake -S "$freetype_src" -B "$host/freetype" "${native[@]}" -DFT_DISABLE_PNG=ON -DFT_DISABLE_BZIP2=ON -DFT_DISABLE_BROTLI=ON -DFT_DISABLE_HARFBUZZ=ON
  quietly "$host/freetype.log" cmake --build "$host/freetype" -j "$jobs" --target install
  touch "$host/deps/.built"
fi
off=(-DBUILD_TESTING=OFF -DOA_SELF_CHECKS=OFF -DOA_PROCESS_SPAWNING=OFF -DOA_SELF_UPDATE=OFF -DOA_NATIVE_FOLDER_DIALOG=OFF -DOA_SCREEN_READER=OFF
  -DOA_BONEYARDS=OFF -DOA_HTTP_TLS=OFF -DOA_TEXT_FONTS_DIR="$fonts" -DOA_TEXT_FONT_TESTS_DIR="$work/deps/text-fonts-tests")
quietly "$host/configure.log" cmake -S "$src" -B "$host/tool" "${native[@]}" "${off[@]}" -DOA_BUILD_PLATFORM=OFF
quietly "$host/build.log" nice cmake --build "$host/tool" -j "$jobs" --target oa-tool

# --- The game. ---
build="$work/game"
cat > "$build/ossys.cmake" <<END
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
END
"$CC" -pthread -O2 -Wall -Werror -c "$(port common)/logto.c" -o "$build/logto.o"
# (FreeType and libpng from dev-threads-sjlj, whose setjmp is of the kind the program is linked with.)
quietly "$work/configure.log" cmake -S "$src" -B "$build" -G Ninja -DCMAKE_TOOLCHAIN_FILE="$build/ossys.cmake" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_FLAGS="-pthread -ossys-sjlj" -DCMAKE_CXX_FLAGS="-pthread -fexceptions" \
  -DCMAKE_EXE_LINKER_FLAGS="-pthread -ossys-sjlj -Wl,--strip-all -Wl,-u,eglGetDisplay $build/logto.o" \
  -DFREETYPE_LIBRARY_RELEASE="$sjlj/lib/libfreetype.a" \
  -DCMAKE_CXX_STANDARD_LIBRARIES="-L$sjlj/lib -L$dev/lib -lGLESv2 -lEGL -lpng16 -lz -lm" \
  "${off[@]}" -DOA_PACKAGER_NAME=OSSys -DOA_HOST_OA_TOOL="$(find "$host/tool" -name oa-tool -type f | head -1)"
quietly "$work/build.log" nice cmake --build "$build" -j "$jobs" --target open-annihilation

# --- Stage it: the program with its files beside it, the licences and the note of the source. ---
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot-threads/.built-from")"
rm -rf "$stage" && mkdir -p "$stage/bench" "$stage/doc/ossys" "$stage/doc/libraries"
install -m 755 "$build/open-annihilation" "$stage/open-annihilation"
cp -r "$build/fonts" "$build/brains" "$build/languages" "$build/registries" "$stage/"
install -m 644 "$here"/bench/* "$src/tools/bench/battle.stage" "$stage/bench/"
install -m 644 "$src/LICENSE" "$src/COPYRIGHT" "$src/ATTRIBUTIONS.md" "$stage/doc/"
cp -r "$src/licenses" "$stage/doc/"
rm "$stage/doc/licenses/LicenseRef-OpenAnnihilation-Branding.txt" # (The terms of the icons that are not here.)
cp -r "$here/build.sh" "$here/icons.py" "$here/patches" "$here/bench" "$stage/doc/ossys/"
tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$stage/doc/libraries/musl.COPYRIGHT"
install -m 644 "$(ls -d "$ports"/SDL3-3.*/ | tail -1)LICENSE.txt" "$stage/doc/libraries/SDL3.LICENSE.txt"
cat > "$stage/doc/SOURCE" <<EOT
OpenAnnihilation, as built for OSSys: the program /apps/Games/!OpenAnnihilation/open-annihilation, Open Annihilation
$version, for the game data of Total Annihilation (1997), which is the player's own and is not shipped.

THIS IS A MODIFIED VERSION of Open Annihilation, an independent project's engine. It is not the original game's
program, and neither it nor OSSys is made, endorsed or supported by those who made or own Total Annihilation, nor by
the Open Annihilation project. LICENSE, here, is its licence, the GNU General Public License, version 3 only;
ATTRIBUTIONS.md and licenses/ are its own notices of the parts under other licences, unchanged.

  The source:   $url
                SHA-256 $sha

What OSSys changed (each change under the same licence):
  - the patches in ossys/patches, each with its reason at its head;
  - bench/ is added: OSSys's script that measures a battle, its view and its settings; battle.stage there is the project's own;
  - the project's icons (its branding/ directory, all rights reserved) are not used, nor their terms shipped:
    ossys/icons.py draws the ones in the program.
ossys/build.sh (OSSys's components/ossys-games/ports/open-annihilation/build.sh, copied here) builds it with the
release's CMake, without the renderer that needs SDL's GPU API, the online service, self-update, the folder dialogue,
the screen reader, TLS, or any download.

The fonts in fonts/ are made by the release's own tools/bootstrap_text_fonts.py from their projects' releases: DejaVu
Sans 2.37, Barlow 1.422 and Noto Emoji 3.002 whole, and cuts of Noto Sans CJK 2.004 and Noto Sans Bengali 3.011 (their
licences are in licenses/).

Compiled for WebAssembly by OSSys's ossys-cc and ossys-c++ (clang and wasm-ld of wasi-sdk, with threads), and
statically linked with, each built by its recipe in OSSys's toolchains/ports:
  SDL $(sed -n 's/^Version: *//p' "$dev/lib/pkgconfig/sdl3.pc") with OSSys's video driver (the zlib licence: libraries/SDL3.LICENSE.txt);
  FreeType (the FreeType licence), libpng and zlib (their own licences), OSSys's OpenGL ES (BSD-3-Clause);
  libc++ and libc++abi, and compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception);
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT);
  and OSSys's logto.c (BSD-3-Clause), which sends what the program prints to the system log.
EOT
mark_built open-annihilation
echo "port: open-annihilation $version -> $stage ($(( $(stat -c %s "$stage/open-annihilation") / 1024 )) KiB)"
