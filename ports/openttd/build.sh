#!/usr/bin/env bash
# OpenTTD 15.3, the transport simulation game, as the application /apps/Games/!OpenTTD: the
# program and its data are staged under .cache/ports/out/apps/Games/!OpenTTD, which `pnpm image`
# packs beside components/ossys-games/apps/Games/!OpenTTD (its !Boot and !Run).
#
# Licences: OpenTTD is GPL-2.0-only (COPYING.md); its own fonts (media/baseset/OpenTTD-*.ttf) are
# under the licence in OpenTTD-font.md. The base graphics are OpenGFX 8.0 (GPL-2.0) and the base
# sounds OpenSFX 1.0.3 (its sounds CC BY-SA 3.0 since 1.0, the rest GPL-2.0-or-later or CDDL-1.1:
# both may be redistributed); each set's licence and readme are shipped in its directory. The base
# music is OpenMSX 0.4.2 (GPL-2.0), MIDI files played by FluidSynth (components/ossys-lgpl/ports/fluidsynth,
# LGPL-2.1, linked in) through the General MIDI soundfont that recipe ships at
# /usr/share/soundfonts/default.sf2 (FluidSynth's default, which OpenTTD's driver loads): the music
# driver "fluidsynth" renders into the game's own mixer, so music and sounds share SDL's one audio
# stream. Each is a separate work with its own files, built and shipped as it is; nothing of it is
# linked or copied into OSSys's own code. doc/ holds the licences, a SOURCE note naming every release (the game's
# and each set's) with what OSSys changed, this recipe and the changes as a patch; OpenMSX's source archive is
# shipped there too (114 KiB). OpenGFX's .grf files are compiled from a source of about 10 MiB, which is not
# shipped in the image: the note names it exactly, and the OSSys project keeps a copy of it (the repository below).
#
# 15.3 (April 2026) is the current release, on SDL2. What it needs: SDL2, zlib, liblzma, libpng
# and FreeType (the ports, threads only: toolchains/ports/sdl2-libs) and the C++ runtime with
# threads and exceptions (toolchains/ports/libcxx, OSSYS_PORT_THREADS=1), and FluidSynth (above). Left out: LZO (only for
# saves from before 2007), fontconfig, HarfBuzz and ICU (no right-to-left text shaping), libcurl
# (no content download: OpenTTD's "none" HTTP backend), OpenGL and the external MIDI
# player (music/extmidi.cpp, which would start a player by fork and exec).
#
# The build is OpenTTD's CMake and ninja (the build machine's), as a cross build: a toolchain file
# names ossys-cc and ossys-c++. CMake also generates sources with two tools of the game's own,
# strgen (the language files and table/strings.h) and settingsgen (table/settings.h), which run on
# the build machine: OpenTTD's own tools-only build makes them with the build machine's g++, and the
# cross build is pointed at it (HOST_BINARY_DIR), as OpenTTD's cross builds do.
#
# The release's tarball is .tar.xz: it is checked here and unpacked with Python's tarfile ('data'
# filter). The base sets are zips of tars, unpacked the same way.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
here="$(port openttd)"
"$(port sdl2-libs)/build.sh"
OSSYS_PORT_THREADS=1 "$(port libcxx)/build.sh"
"$(port fluidsynth)/build.sh"

export OSSYS_CC_THREADS=1 OSSYS_CXX_EXCEPTIONS=1
dev="$ports/dev-threads" version=15.3
stage="$out/apps/Games/!OpenTTD"
jobs="${OPENTTD_JOBS:-4}"
# (The libraries themselves are inputs: a change to SDL's driver is a new program.)
up_to_date openttd "$repo/.cache/sysroot-threads/.built-from" "$(port sdl2)/build.sh" "$(port freetype)/build.sh" "$(port xz)/build.sh" "$(port libpng)/build.sh" "$(port zlib)/build.sh" "$(port fluidsynth)/build.sh" "$dev"/lib/lib{SDL2,freetype,lzma,png16,z,fluidsynth}.a \
  && [ -f "$stage/openttd" ] && exit 0
command -v cmake >/dev/null && command -v ninja >/dev/null && command -v g++ >/dev/null || { echo "port: openttd: needs cmake, ninja and g++ (scripts/setup-dev.sh installs them)" >&2; exit 1; }

# unpack <url> <sha256> <dir>: fetches (once), checks and unpacks a .tar.xz, a .tar or a .zip
# (whose tars are unpacked too) into a fresh <dir>, without the archive's top directory.
unpack() {
  local file="$ports/$(basename "$1")"
  [ -f "$file" ] || curl -fsSL -o "$file" "$1"
  echo "$2  $file" | sha256sum -c - >/dev/null
  rm -rf "$3" && mkdir -p "$3"
  python3 -I -c "
import io, sys, tarfile, zipfile
def untar(t, to):
    ms = [m for m in t.getmembers() if '/' in m.name]
    for m in ms: m.name = m.name.split('/', 1)[1]
    t.extractall(to, members=ms, filter='data')
if sys.argv[1].endswith('.zip'):
    for name in zipfile.ZipFile(sys.argv[1]).namelist():
        data = zipfile.ZipFile(sys.argv[1]).read(name)
        if name.endswith('.tar'): untar(tarfile.open(fileobj=io.BytesIO(data)), sys.argv[2])
else:
    untar(tarfile.open(sys.argv[1]), sys.argv[2])" "$file" "$3"
}

# --- The sources. ---
src="$ports/openttd-$version"
url="https://cdn.openttd.org/openttd-releases/$version/openttd-$version-source.tar.xz" sha=5ea21eea7d59c78a42071924ac18c6bc0116088f2e96b14cfee9369175973be7
if [ -z "${OPENTTD_KEEP_SOURCE:-}" ] || [ ! -f "$src/CMakeLists.txt" ]; then
  unpack "$url" "$sha" "$src"
  # No link-time optimisation: ossys-cc's steps after linking want an ordinary object.
  sed -i 's|^check_ipo_supported(RESULT IPO_FOUND)$|set(IPO_FOUND NO)|' "$src/CMakeLists.txt"
  grep -q '^set(IPO_FOUND NO)$' "$src/CMakeLists.txt" || { echo "port: openttd: CMakeLists.txt has changed" >&2; exit 1; }
  # No external MIDI player: it starts one with fork and exec, which would put Asyncify on the whole game.
  sed -i '/^        extmidi.h$/{n;s|CONDITION UNIX|CONDITION OSSYS_EXTMIDI|}' "$src/src/music/CMakeLists.txt"
  grep -q 'CONDITION OSSYS_EXTMIDI' "$src/src/music/CMakeLists.txt" || { echo "port: openttd: music/CMakeLists.txt has changed" >&2; exit 1; }
fi
gfx="$ports/opengfx-8.0" sfx="$ports/opensfx-1.0.3" msx="$ports/openmsx-0.4.2"
unpack https://cdn.openttd.org/opengfx-releases/8.0/opengfx-8.0-all.zip 43a0c1dabf39cb865394f3a6cc36d4da5c10ecfaaf55652043104806810903be "$gfx"
unpack https://cdn.openttd.org/opensfx-releases/1.0.3/opensfx-1.0.3-all.zip e0a218b7dd9438e701503b0f84c25a97c1c11b7c2f025323fb19d6db16ef3759 "$sfx"
unpack https://cdn.openttd.org/openmsx-releases/0.4.2/openmsx-0.4.2-all.zip 5a4277a2e62d87f2952ea5020dc20fb2f6ffafdccf9913fbf35ad45ee30ec762 "$msx"
# OpenMSX's source (GPL-2.0), shipped in doc/: the CDN publishes this checksum in the release's manifest.yaml.
msx_source="$ports/openmsx-0.4.2-source.tar.xz"
[ -f "$msx_source" ] || curl -fsSL -o "$msx_source" https://cdn.openttd.org/openmsx-releases/0.4.2/openmsx-0.4.2-source.tar.xz
echo "0f5196f9045c9123ed9207930a73871811654e46e7de2d079be8f8ee501ba840  $msx_source" | sha256sum -c - >/dev/null
# The sources of OpenGFX's compiled .grf files and of OpenSFX's packed sounds (in the SOURCE note below), fetched into
# the cache only, not used here: so that a site's mirror of the releases (ADR 0111) holds them beside the rest. Either
# failing (GitHub's archive of a tag is made on demand, and its bytes are not promised) says so and stops nothing.
keep_source() {
  [ -f "$1" ] || curl -fsSL -o "$1" "$2" || { rm -f "$1"; echo "port: openttd: could not fetch $2 (only a site's mirror misses it)" >&2; return 0; }
  echo "$3  $1" | sha256sum -c - >/dev/null 2>&1 || { rm -f "$1"; echo "port: openttd: $2 is not the archive pinned (only a site's mirror misses it)" >&2; }
}
keep_source "$ports/OpenGFX-8.0.tar.gz" https://github.com/OpenTTD/OpenGFX/archive/refs/tags/8.0.tar.gz 0c3575cf70fb3ccaa2c2a8d3525598d10534a1f4401fa70a98814ecab5287e56
keep_source "$ports/opensfx-1.0.3-source.tar.xz" https://cdn.openttd.org/opensfx-releases/1.0.3/opensfx-1.0.3-source.tar.xz 43cacb3ca2d86e5729d19c7fcf2533e1bb9c9a32a39f515cf6cbe665ec32635c

# Every C++ file: fmt and other headers count on <cstdlib> having been included by some other
# standard header, which libc++ does not do.
cxxflags=(-pthread -fexceptions -include cstdlib)

# --- The build tools, for the build machine: OpenTTD's tools-only build, which exports strgen.cmake
# and settingsgen.cmake for the cross build to import. ---
tools="$ports/openttd-tools"
rm -rf "$tools" && mkdir -p "$tools"
quietly "$tools/configure.log" env -u CC -u CXX -u AR -u RANLIB -u PKG_CONFIG cmake -S "$src" -B "$tools" -G Ninja \
  -DCMAKE_C_COMPILER=gcc -DCMAKE_CXX_COMPILER=g++ -DCMAKE_BUILD_TYPE=Release -DOPTION_TOOLS_ONLY=ON
quietly "$tools/build.log" nice ninja -C "$tools" -j"$jobs" tools

# --- The game, by CMake and ninja. ---
build="$ports/openttd-build"
mkdir -p "$build"
cat > "$build/ossys.cmake" <<EOF
# Written by components/ossys-games/ports/openttd/build.sh: OSSys as CMake's target.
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
appdir="/apps/Games/!OpenTTD"
no=()
for pkg in LZO CURL unofficial-breakpad Allegro Fontconfig Harfbuzz ICU OpusFile OpenGL Doxygen Grfcodec SSE; do
  no+=(-DCMAKE_DISABLE_FIND_PACKAGE_"$pkg"=ON)
done
if [ ! -f "$build/build.ninja" ] || [ "$here/build.sh" -nt "$build/build.ninja" ]; then
  rm -f "$build/CMakeCache.txt"  # (A choice cached by an earlier configure, such as a package left out, would stay.)
  quietly "$build/configure.log" cmake -S "$src" -B "$build" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$build/ossys.cmake" -DCMAKE_BUILD_TYPE=Release -DCMAKE_SKIP_RPATH=ON -DHOST_BINARY_DIR="$tools" \
    -DCMAKE_CXX_FLAGS="${cxxflags[*]} -w" -DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG" \
    -DCMAKE_EXE_LINKER_FLAGS="-pthread -fexceptions -Wl,--strip-all" -DCMAKE_CXX_STANDARD_LIBRARIES="-lpng16 -lz -lm" \
    -DFluidsynth_INCLUDE_DIR="$dev/include" -DFluidsynth_LIBRARY="$dev/lib/libfluidsynth.a" -DGLOBAL_DIR="$appdir" -DPERSONAL_DIR=".openttd" -DOPTION_INSTALL_FHS=OFF "${no[@]}"
fi
grep -q 'music/fluidsynth.cpp' "$build/build.ninja" || { echo "port: openttd: CMake did not take FluidSynth (see $build/configure.log)" >&2; exit 1; }
# (Linked afresh each time: ninja does not know the libraries given by -l.)
rm -f "$build/openttd"
quietly "$build/build.log" nice ninja -C "$build" -j"$jobs" openttd

# --- Stage the program and its data as the image has them. ---
rm -rf "$stage" && mkdir -p "$stage/doc"
install -m 755 "$build/openttd" "$stage/openttd"
cp -r "$build/lang" "$build/baseset" "$stage/"
mkdir -p "$stage/ai" "$stage/game"
cp -r "$build/ai/." "$stage/ai/" 2>/dev/null || true
cp -r "$build/game/." "$stage/game/" 2>/dev/null || true
mkdir -p "$stage/baseset/opengfx" "$stage/baseset/opensfx" "$stage/baseset/openmsx"
cp -r "$gfx/." "$stage/baseset/opengfx/"
cp -r "$sfx/." "$stage/baseset/opensfx/"
cp -r "$msx/." "$stage/baseset/openmsx/"
install -m 644 -t "$stage/doc" "$src"/COPYING.md "$src"/README.md "$src"/CREDITS.md "$src"/changelog.md "$src"/media/baseset/OpenTTD-font.md
# Each base set's licence and readme (also in its own directory, where OpenTTD reads the set), OpenMSX's source, this
# recipe, OSSys's changes as a patch against the release (patch -p1 in its directory), and the note.
for set in opengfx opensfx openmsx; do
  mkdir -p "$stage/doc/$set"
  install -m 644 -t "$stage/doc/$set" "$stage/baseset/$set"/{license,readme,changelog}.txt
done
install -m 644 "$msx_source" "$stage/doc/openmsx/"
mkdir -p "$stage/doc/ossys" "$stage/doc/libraries"
install -m 644 "$here/build.sh" "$stage/doc/ossys/build.sh"
orig="$(mktemp)"
for f in CMakeLists.txt src/music/CMakeLists.txt; do
  tar -xJOf "$ports/$(basename "$url")" "openttd-$version/$f" > "$orig"
  diff -u --label "a/$f" --label "b/$f" "$orig" "$src/$f" || [ $? = 1 ]
done > "$stage/doc/ossys/changes.diff"
rm -f "$orig"
[ "$(grep -c '^+++ ' "$stage/doc/ossys/changes.diff")" = 2 ]
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot-threads/.built-from")"
tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$stage/doc/libraries/musl.COPYRIGHT"
cat > "$stage/doc/SOURCE" <<EOT
OpenTTD $version, as built for OSSys: the program /apps/Games/!OpenTTD/openttd, its data (lang/, baseset/, ai/,
game/) and three base sets, OpenGFX, OpenSFX and OpenMSX, in baseset/.

OpenTTD is free software under the GNU General Public License, version 2 only (COPYING.md, here); its fonts are
under the terms in OpenTTD-font.md. OSSys's changes to it are under the same licence.

  OpenTTD's release:  $url
                      SHA-256 $sha

OSSys changed two of the release's build files and none of its sources; ossys/changes.diff holds both changes, and
ossys/build.sh (OSSys's components/ossys-games/ports/openttd/build.sh, copied here) makes them, with the reasons, and gives the
configuration:
- CMakeLists.txt: no link-time optimisation (IPO_FOUND is set to NO rather than tested).
- src/music/CMakeLists.txt: the external MIDI player (music/extmidi.cpp, which starts a player by fork and exec) is
  built only under a condition OSSys never sets, OSSYS_EXTMIDI, in place of UNIX.

The base sets are the releases below, unchanged, each in its own directory under baseset/ with its licence and
readme, which are also here (opengfx/, opensfx/, openmsx/).

  OpenGFX 8.0, the base graphics: GNU GPL version 2 (opengfx/license.txt).
    As shipped:  https://cdn.openttd.org/opengfx-releases/8.0/opengfx-8.0-all.zip
                 SHA-256 43a0c1dabf39cb865394f3a6cc36d4da5c10ecfaaf55652043104806810903be
    Its .grf files are compiled (by NML, from NML code and PNG images). Their source is OpenGFX's repository at
    the tag 8.0, commit e68bd9b7cb60305aa98c687b6836e0e0b08e2847: https://github.com/OpenTTD/OpenGFX, as the archive
                 https://github.com/OpenTTD/OpenGFX/archive/refs/tags/8.0.tar.gz
                 11688335 bytes, SHA-256 0c3575cf70fb3ccaa2c2a8d3525598d10534a1f4401fa70a98814ecab5287e56
                 (as fetched on 9 December 2026; the project publishes no checksum of it).
    That source is not in the image; where a site serves OSSys, that archive is kept with the other releases (its
    Source code page, source.html, says where). Its complete source, upstream's repository with the tag 8.0 (that commit), is
    also kept by the OSSys project, which distributes this copy of OpenGFX:
                 https://github.com/ossyscloud/OpenGFX

  OpenSFX 1.0.3, the base sounds: the sounds under Creative Commons Attribution-ShareAlike 3.0 Unported, every
    other file under the GNU GPL version 2 or later or the CDDL 1.1 (opensfx/readme.txt, opensfx/license.txt;
    the readme credits each sound's author and source).
    As shipped:  https://cdn.openttd.org/opensfx-releases/1.0.3/opensfx-1.0.3-all.zip
                 SHA-256 e0a218b7dd9438e701503b0f84c25a97c1c11b7c2f025323fb19d6db16ef3759
    Its source (the sounds before they were packed into opensfx.cat, and the build files), not in the image, but
    kept with the other releases where a site serves OSSys (its Source code page, source.html, says where):
                 https://cdn.openttd.org/opensfx-releases/1.0.3/opensfx-1.0.3-source.tar.xz
                 9943616 bytes, SHA-256 43cacb3ca2d86e5729d19c7fcf2533e1bb9c9a32a39f515cf6cbe665ec32635c

  OpenMSX 0.4.2, the base music (MIDI files): GNU GPL version 2 (openmsx/license.txt, openmsx/readme.txt).
    As shipped:  https://cdn.openttd.org/openmsx-releases/0.4.2/openmsx-0.4.2-all.zip
                 SHA-256 5a4277a2e62d87f2952ea5020dc20fb2f6ffafdccf9913fbf35ad45ee30ec762
    Its source, shipped here as openmsx/openmsx-0.4.2-source.tar.xz:
                 https://cdn.openttd.org/openmsx-releases/0.4.2/openmsx-0.4.2-source.tar.xz
                 SHA-256 0f5196f9045c9123ed9207930a73871811654e46e7de2d079be8f8ee501ba840

Compiled for WebAssembly by OSSys's ossys-c++ (clang and wasm-ld of wasi-sdk 34.0, with threads and C++ exceptions,
then a Binaryen pass that checks for signals in its loops), and statically linked with, each built by its recipe in
OSSys's toolchains/ports:
  FluidSynth 2.6.3, for the music (GNU LGPL 2.1 or later: /usr/share/doc/fluidsynth/LICENSE), with the General MIDI
    soundfont TimGM6mb (GNU GPL version 2: /usr/share/doc/timgm6mb);
  SDL 2.32.10 with OSSys's video driver (zlib licence), zlib 1.4 (zlib licence), liblzma 5.8.4 (0BSD),
    libpng 1.6.59 (libpng licence), FreeType 2.15.0 (FreeType licence OR GNU GPL version 2 or later: used here
    under the GPL);
  libc++, libc++abi and libunwind of LLVM 23.1.0 (Apache-2.0 WITH LLVM-exception);
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception).
EOT
install -D -m 644 "$src/media/openttd.64.png" "$stage/!Sprites/!openttd.png"
mark_built openttd
echo "port: openttd $version -> $stage: program $(( $(stat -c %s "$stage/openttd") / 1024 )) KiB, data $(du -sk --exclude=openttd "$stage" | cut -f1) KiB"
