#!/usr/bin/env bash
# LinCity-NG 2.14.2, the city simulation game, as the application /apps/Games/!LinCity: the program
# and its data are staged under .cache/ports/out/apps/Games/!LinCity, which `pnpm image` packs
# beside components/ossys-games/apps/Games/!LinCity (its !Boot, !Run and sprite).
#
# Licence: GPL-2.0-or-later (COPYING.txt); its data under GPL-2.0-or-later and CC BY-SA
# (COPYING-data.txt), its font under the Bitstream Vera licence (COPYING-fonts.txt). It is a
# separate program with its own data, built here from its own sources with the two changes below
# (the licences go with it, in its doc directory, with a note of the source, this recipe and the
# changes as a patch); nothing of it is linked into or copied into OSSys's own code.
#
# 2.14.2 is the last release on SDL2: 2.15 (May 2026) moved to SDL3, which OSSys has no port of.
# What it needs: SDL2, SDL2_image, SDL2_mixer, SDL2_ttf, libxml2 and zlib (the ports, threads only,
# toolchains/ports/sdl2-libs), libxml++ 5 and fmt (both built here: libxml++ 5.6.1, LGPL-2.1, as
# a static library from its sources; fmt 11.2.0, MIT, header-only), the C++ runtime with threads
# and exceptions (toolchains/ports/libcxx, OSSYS_PORT_THREADS=1), and, on the build machine,
# xsltproc (libxslt 1.1.45 over libxml2, both MIT, built here with gcc), which makes its dialog
# descriptions from their XSLT sources. No translations of the program's text by gettext (it
# carries its own, tinygettext, which reads the .po files), no OpenGL.
#
# Not built by CMake: the sources are compiled one by one, the lists being the
# release's own (src/*/CMakeLists.txt), and config.h written here. The program runs in a window
# of SDL's ossys video driver (a pixel surface) and plays its music and sounds through /dev/dsp.
#
# Built with -ossys-sjlj (setjmp and longjmp as WebAssembly exceptions, no Asyncify): LinCity-NG never
# forks, and its only setjmp is libpng's and FreeType's error handling, which it links in the flavours of
# toolchains/ports/sjlj-libs (.cache/ports/dev-threads-sjlj, before the ordinary libraries).
#
# The releases of LinCity-NG, libxml++ and libxslt are only .tar.xz: each is checked here and
# unpacked with Python's tarfile ('data' filter, which refuses links and names that leave the directory).
#
# Its waits can be frozen for a suspended session: the program is linked keeping its
# function names ($build/lincity-ng), and packages/cli/src/freeze-build.ts makes the staged one of it with the
# wait-path list lincity-ng.freeze beside this file (ossys-cc gives no list to a program with threads, -ossys-sjlj
# or exceptions). The list is recorded again with packages/cli/src/freeze-list.ts on $build/lincity-ng, as its header
# says; that needs no rebuild of the port.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
here="$(port lincity-ng)"
"$(port sdl2-libs)/build.sh"
"$(port sjlj-libs)/build.sh"
OSSYS_PORT_THREADS=1 "$(port libcxx)/build.sh"

export OSSYS_CC_THREADS=1 OSSYS_CXX_EXCEPTIONS=1
CXX="$repo/toolchains/musl/ossys-c++"
dev="$ports/dev-threads" sjlj="$ports/dev-threads-sjlj" version=2.14.2
stage="$out/apps/Games/!LinCity"
jobs="${LINCITY_JOBS:-4}"
build="$ports/lincity-ng-$version/ossys-build"
finish() { node "$repo/packages/cli/src/freeze-build.ts" "$build/lincity-ng" "$here/lincity-ng.freeze" "$stage/lincity-ng"; }
up_to_date lincity-ng "$repo/.cache/sysroot-threads/.built-from" "$(port sdl2)/build.sh" "$(port sdl2-image)/build.sh" "$(port sdl2-ttf)/build.sh" "$(port sdl2-mixer)/build.sh" "$(port libxml2)/build.sh" "$(port freetype)/build.sh" "$(port libvorbis)/build.sh" "$(port sjlj-libs)/build.sh" "$dev"/lib/libSDL2.a "$repo/toolchains/musl/dl/sjlj.c" "$repo/toolchains/musl/dl/sjlj-cleanups.ts" \
  && [ -f "$stage/lincity-ng" ] && [ -f "$build/lincity-ng" ] && { finish; exit 0; }

# fetch_xz <url> <sha256> <dir>: as lib.sh's fetch, for a .tar.xz (Python's tarfile unpacks it).
fetch_xz() {
  local file="$ports/$(basename "$1")"
  [ -f "$file" ] || curl -fsSL -o "$file" "$1"
  echo "$2  $file" | sha256sum -c - >/dev/null
  rm -rf "$3" && mkdir -p "$3"
  python3 -I -c "
import tarfile, sys
t = tarfile.open(sys.argv[1])
ms = [m for m in t.getmembers() if '/' in m.name]
for m in ms: m.name = m.name.split('/', 1)[1]
t.extractall(sys.argv[2], members=ms, filter='data')" "$file" "$3"
}

# --- xsltproc, for the build machine: libxml2 (the port's tarball) and libxslt, with gcc. ---
host="$ports/lincity-host"
if [ ! -x "$host/bin/xsltproc" ]; then
  fetch_xz https://download.gnome.org/sources/libxslt/1.1/libxslt-1.1.45.tar.xz 9acfe68419c4d06a45c550321b3212762d92f41465062ca4ea19e632ee5d216e "$ports/libxslt-host"
  fetch_xz https://download.gnome.org/sources/libxml2/2.15/libxml2-2.15.4.tar.xz 98087fd181d9070724f3fbc65c7377db03038eb92bd882374daff44940138821 "$ports/libxml2-host"
  printf '#!/bin/sh\ncase "$1" in --version) echo 0.29.2 ;; --atleast-pkgconfig-version) exit 0 ;; *) exit 1 ;; esac\n' > "$ports/libxml2-host/no-pkg-config"
  chmod +x "$ports/libxml2-host/no-pkg-config"
  (cd "$ports/libxml2-host" && CC=gcc AR=ar RANLIB=ranlib PKG_CONFIG="$PWD/no-pkg-config" quietly configure.log ./configure --prefix="$host" \
    --disable-shared --enable-static --without-python --without-icu --without-zlib --without-http --without-readline --without-modules \
    && quietly build.log nice make -j"$jobs" libxml2.la && quietly install.log make install-libLTLIBRARIES install-pkgconfigDATA \
    && quietly install-headers.log make -C include install)
  (cd "$ports/libxslt-host" && CC=gcc AR=ar RANLIB=ranlib PKG_CONFIG="$ports/libxml2-host/no-pkg-config" quietly configure.log ./configure --prefix="$host" \
    --disable-shared --enable-static --without-python --without-crypto --without-debugger --without-plugins --without-profiler \
    LIBXML_CFLAGS="-I$host/include/libxml2" LIBXML_LIBS="-L$host/lib -lxml2 -lm" \
    && quietly build.log nice make -j"$jobs" && install -D -m 755 xsltproc/xsltproc "$host/bin/xsltproc")
fi

# --- The sources. ---
src="$ports/lincity-ng-$version"
url="https://github.com/lincity-ng/lincity-ng/releases/download/lincity-ng-$version/lincity-ng-$version-Source.tar.xz" sha=772c0d127d396b307e1d612c41c569196c536b1ed87d242a5403aa3de8de687d
fetch_xz "$url" "$sha" "$src"
# MapPoint.hpp declares std::hash itself, which a library whose std is an inline namespace (libc++
# here, std::__2) then finds twice; the declaration's own header is included in its place.
sed -i 's|^namespace std { template<class Key> struct hash; }.*$|#include <functional>|' "$src/src/lincity/MapPoint.hpp"
grep -q '^#include <functional>' "$src/src/lincity/MapPoint.hpp" || { echo "port: lincity-ng: MapPoint.hpp has changed" >&2; exit 1; }
# Config.cpp instantiates Config::Option before defining its members, which clang then leaves out
# (GCC does not); the instantiations are moved to the end of the file.
grep '^template class Config::Option<' "$src/src/lincity-ng/Config.cpp" > "$src/instances"
[ "$(wc -l < "$src/instances")" = 4 ] || { echo "port: lincity-ng: Config.cpp has changed" >&2; exit 1; }
sed -i '/^template class Config::Option</d' "$src/src/lincity-ng/Config.cpp"
cat "$src/instances" >> "$src/src/lincity-ng/Config.cpp"
xmlpp="$ports/libxml++-5.6.1"
fetch_xz https://github.com/libxmlplusplus/libxmlplusplus/releases/download/5.6.1/libxml++-5.6.1.tar.xz \
  4996e8a73995e8a4cd656c8591dce38181146edfc30cb47c97d1db3c56990ad7 "$xmlpp"
fmt="$ports/fmt-11.2.0"
[ -f "$fmt.tar.gz" ] || curl -fsSL -o "$fmt.tar.gz" https://github.com/fmtlib/fmt/archive/refs/tags/11.2.0.tar.gz
echo "bc23066d87ab3168f27cef3e97d545fa63314f5c79df5ea444d41d56f962c6af  $fmt.tar.gz" | sha256sum -c - >/dev/null
rm -rf "$fmt" && mkdir -p "$fmt" && tar -xzf "$fmt.tar.gz" -C "$fmt" --strip-components=1

build="$src/ossys-build"
mkdir -p "$build/obj"
cxxflags=(-pthread -fexceptions -ossys-sjlj -std=c++17 -O2 -w -DNDEBUG)

# --- libxml++ 5.6.1, a static library. ---
cat > "$xmlpp/libxml++config.h" <<'EOF'
/* Written by components/ossys-games/ports/lincity-ng/build.sh in place of libxml++'s meson configuration. */
#ifndef _LIBXMLPP_CONFIG_H
#define _LIBXMLPP_CONFIG_H
#define LIBXMLXX_HAVE_EXCEPTION_PTR 1
#define LIBXMLXX_MAJOR_VERSION 5
#define LIBXMLXX_MINOR_VERSION 6
#define LIBXMLXX_MICRO_VERSION 1
#define LIBXMLXX_STATIC 1
#define LIBXMLPP_API
#define LIBXMLPP_VISIBILITY_DEFAULT
#define LIBXMLPP_MEMBER_METHOD
#endif
EOF
cp "$xmlpp/libxml++config.h" "$xmlpp/libxml++/libxml++config.h"
# One make rule per object, run by make -j: the simplest parallel build without a build system.
mkfile() { # mkfile <makefile> <compiler and flags...> -- <sources...>
  local mk="$1"; shift
  local cmd=() s o objs=()
  while [ "$1" != -- ]; do cmd+=("$1"); shift; done; shift
  : > "$mk"
  for s in "$@"; do
    o="$build/obj/$(echo "${s#"$src/"}" | sed 's|^/.*/libxml++-5.6.1/|xmlpp/|; s|/|_|g; s|\.cc$|.o|; s|\.cpp$|.o|')"
    objs+=("$o")
    printf '%s: %s\n\t@%s -c %s -o %s\n' "$o" "$s" "${cmd[*]}" "$s" "$o" >> "$mk"
  done
  printf 'all: %s\n' "${objs[*]}" >> "$mk"
  echo "${objs[*]}"
}
mapfile -t xmlpp_sources < <(find "$xmlpp/libxml++" -name '*.cc' | sort)
xmlpp_objects="$(mkfile "$build/xmlpp.mk" "$CXX" "${cxxflags[@]}" -I"$xmlpp" -I"$dev/include/libxml2" -DLIBXMLPP_BUILD -- "${xmlpp_sources[@]}")"
quietly "$build/xmlpp.log" nice make -f "$build/xmlpp.mk" -j"$jobs" all
rm -f "$build/libxml++.a"
# shellcheck disable=SC2086
"$AR" rcs "$build/libxml++.a" $xmlpp_objects

# --- LinCity-NG. ---
appdata="/apps/Games/!LinCity/data"
cat > "$build/config.h" <<EOF
/* Written by components/ossys-games/ports/lincity-ng/build.sh in place of CMake's src/config.h.in. */
#ifndef __LINCITYNG_CONFIG_H__
#define __LINCITYNG_CONFIG_H__
#define PACKAGE_NAME "lincity-ng"
#define PACKAGE_VERSION "$version"
#define INSTALL_PREFIX "/apps/Games/!LinCity"
#define INSTALL_BINDIR "."
#define INSTALL_DATADIR "data"
#define INSTALL_APPDATADIR "data"
#define INSTALL_FULL_BINDIR "/apps/Games/!LinCity"
#define INSTALL_FULL_DATADIR "$appdata"
#define INSTALL_FULL_APPDATADIR "$appdata"
#endif
EOF
s="$src/src"
mapfile -t lc_sources < <(find "$s/gui" "$s/lincity" "$s/lincity-ng" "$s/tinygettext" -name '*.cpp' -not -path '*/PainterGL/*' | sort)
lc_objects="$(mkfile "$build/lincity.mk" "$CXX" "${cxxflags[@]}" -DUNIX -DDISABLE_GL_MODE -DFMT_HEADER_ONLY '-DDEFAULT_LIBDIR=\"lib\"' \
  -I"$build" -I"$s" -I"$s/gui" -I"$s/lincity" -I"$s/lincity/modules" -I"$s/lincity-ng" -I"$s/tinygettext" -I"$src/external/cfgpath" \
  -I"$fmt/include" -I"$xmlpp" -I"$dev/include/SDL2" -I"$dev/include/libxml2" -I"$dev/include" -- "${lc_sources[@]}")"
quietly "$build/lincity.log" nice make -f "$build/lincity.mk" -j"$jobs" all
# shellcheck disable=SC2086
quietly "$build/link.log" nice "$CXX" "${cxxflags[@]}" -o "$build/lincity-ng" $lc_objects "$build/libxml++.a" -L"$sjlj/lib" -L"$dev/lib" \
  -lSDL2_mixer -lvorbisfile -lvorbis -logg -lSDL2_image -lSDL2_ttf -lfreetype -lpng16 -lz -lxml2 -lSDL2 -lm

# --- Stage the program and its data as the image has them. ---
rm -rf "$stage" && mkdir -p "$stage/data" "$stage/doc"
finish
d="$src/data"
(cd "$d" && find fonts help music sounds -type f; find images -type f \( -name '*.png' -o -name '*.xml' \); find locale -name '*.po'; find opening -name '*.scn.gz') \
  | while read -r f; do install -D -m 644 "$d/$f" "$stage/data/$f"; done
[ -f "$d/lincityconfig.xml" ] && install -m 644 "$d/lincityconfig.xml" "$stage/data/"
# The dialogs and windows, through their style sheets, as the release's build does.
for f in "$d"/gui/*.xml "$d"/gui/dialogs/*.xml; do
  rel="${f#"$d/"}"
  mkdir -p "$stage/data/$(dirname "$rel")"
  (cd "$(dirname "$f")" && quietly "$build/xslt.log" "$host/bin/xsltproc" -o "$stage/data/$rel" "$(basename "$f")")
done
# Its icon, as the application's sprite (components/ossys-games/apps/Games/!LinCity/!Boot names the directory).
install -D -m 644 "$d/io.github.lincity_ng.lincity-ng.png" "$stage/!Sprites/!lincity.png"
install -m 644 -t "$stage/doc" "$src"/COPYING.txt "$src"/COPYING-data.txt "$src"/COPYING-fonts.txt "$src"/README.md "$src"/CHANGELOG.md
# A note of the source (the GPL asks it of whoever distributes the game): the releases, what OSSys changed and what is
# linked in, with this recipe and the freeze list copied beside it, the changed files against the release's as a
# patch (patch -p1 in its directory), and the libraries' licences in libraries/.
mkdir -p "$stage/doc/ossys" "$stage/doc/libraries"
install -m 644 "$here/build.sh" "$here/lincity-ng.freeze" "$stage/doc/ossys/"
orig="$(mktemp)"
for f in src/lincity/MapPoint.hpp src/lincity-ng/Config.cpp; do
  tar -xJOf "$ports/$(basename "$url")" "lincity-ng-$version-Source/$f" > "$orig"
  diff -u --label "a/$f" --label "b/$f" "$orig" "$src/$f" || [ $? = 1 ]
done > "$stage/doc/ossys/changes.diff"
rm -f "$orig"
[ "$(grep -c '^+++ ' "$stage/doc/ossys/changes.diff")" = 2 ]
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot-threads/.built-from")"
lib="$stage/doc/libraries"
tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$lib/musl.COPYRIGHT"
# (The versions linked are read from the libraries' headers and pkg-config files; their sources are unpacked beside
# this one.)
pc_version() { sed -n 's/^Version: *//p' "$dev/lib/pkgconfig/$1.pc"; }
version_of() { sed -n "s/^#define $2 *\"\(.*\)\".*/\1/p" "$1"; }
sdl_version="$(pc_version sdl2)" image_version="$(pc_version SDL2_image)" ttf_version="$(pc_version SDL2_ttf)"
mixer_version="$(pc_version SDL2_mixer)" vorbis_version="$(pc_version vorbis)" ogg_version="$(pc_version ogg)"
xml2_version="$(pc_version libxml-2.0)"
ft_version="$(sed -n 's/^#define FREETYPE_\(MAJOR\|MINOR\|PATCH\) *\([0-9]*\).*/\2/p' "$sjlj/include/freetype2/freetype/freetype.h" | paste -sd.)"
png_version="$(version_of "$sjlj/include/png.h" PNG_LIBPNG_VER_STRING)"
zlib_version="$(version_of "$dev/include/zlib.h" ZLIB_VERSION)"
install -m 644 "$ports/SDL2-$sdl_version/LICENSE.txt" "$lib/SDL2.LICENSE.txt"
install -m 644 "$ports/SDL2_image-$image_version/LICENSE.txt" "$lib/SDL2_image.LICENSE.txt"
install -m 644 "$ports/SDL2_ttf-$ttf_version/LICENSE.txt" "$lib/SDL2_ttf.LICENSE.txt"
install -m 644 "$ports/SDL2_mixer-$mixer_version/LICENSE.txt" "$lib/SDL2_mixer.LICENSE.txt"
install -m 644 "$ports/libvorbis-$vorbis_version/COPYING" "$lib/libvorbis.COPYING"
install -m 644 "$ports/libogg-$ogg_version/COPYING" "$lib/libogg.COPYING"
install -m 644 "$ports/libpng-$png_version/LICENSE" "$lib/libpng.LICENSE"
install -m 644 "$ports/zlib-$zlib_version/LICENSE" "$lib/zlib.LICENSE"
install -m 644 "$ports/libxml2-$xml2_version/Copyright" "$lib/libxml2.Copyright"
install -m 644 "$xmlpp/COPYING" "$lib/libxml++.COPYING"
install -m 644 "$fmt/LICENSE" "$lib/fmt.LICENSE"
cat > "$stage/doc/SOURCE" <<EOT
LinCity-NG $version, as built for OSSys: the program /apps/Games/!LinCity/lincity-ng and its data (data/: a part of
the release's data directory, as listed in ossys/build.sh, with the dialogs made from their XSLT sources as the
release's own build makes them).

LinCity-NG is free software under the GNU General Public License, version 2 or (at your option) any later version
(COPYING.txt, here; the sources say which version). Its data (models, images, sounds, music and XML files) is under
both the GNU GPL and Creative Commons Attribution-ShareAlike 2.0 (COPYING-data.txt, here); its font, data/fonts/
sans.ttf, is DejaVu Sans, under the Bitstream Vera licence with DejaVu's changes in the public domain
(COPYING-fonts.txt, here). The release's own tinygettext (src/tinygettext) is GPL-2.0-or-later and cfgpath
(external/cfgpath) is in the public domain. The data's sources, such as the Blender models the images are rendered
from (data/models), are in the release, not shipped. OSSys's changes are under the GPL, version 2 or later.

  The release:  $url
                SHA-256 $sha

OSSys changed two of the release's files; ossys/changes.diff holds both changes (patch -p1 in the release's
directory applies it), and ossys/build.sh (OSSys's components/ossys-games/ports/lincity-ng/build.sh, copied here) makes them,
with the reasons:
- src/lincity/MapPoint.hpp: its own declaration of std::hash is replaced by #include <functional> (with libc++,
  whose std is an inline namespace, the declaration names a second std::hash).
- src/lincity-ng/Config.cpp: the explicit instantiations of Config::Option are moved to the end of the file, after
  the members they need (clang leaves the members out otherwise).
ossys/build.sh also builds it without CMake: it writes config.h (its text is in the recipe) and compiles the sources
under src/gui, src/lincity, src/lincity-ng and src/tinygettext, without OpenGL.

Built with it, by the same recipe, from their releases (unchanged):
  libxml++ 5.6.1 (GNU LGPL 2.1 or later: libraries/libxml++.COPYING), linked in statically; its config header,
    libxml++config.h, is written by the recipe in place of its meson configuration.
    https://github.com/libxmlplusplus/libxmlplusplus/releases/download/5.6.1/libxml++-5.6.1.tar.xz
    SHA-256 4996e8a73995e8a4cd656c8591dce38181146edfc30cb47c97d1db3c56990ad7
  fmt 11.2.0, header only (MIT: libraries/fmt.LICENSE).
    https://github.com/fmtlib/fmt/archive/refs/tags/11.2.0.tar.gz
    SHA-256 bc23066d87ab3168f27cef3e97d545fa63314f5c79df5ea444d41d56f962c6af
  xsltproc, from libxslt 1.1.45 and libxml2 2.15.4 (MIT), run on the build machine only, to make the dialogs.

Compiled for WebAssembly by OSSys's ossys-c++ (clang and wasm-ld of wasi-sdk 34.0, with threads and C++ exceptions;
-ossys-sjlj, so setjmp and longjmp are WebAssembly exceptions; then a Binaryen pass that checks for signals in its
loops), and statically linked with, each built by its recipe in OSSys's toolchains/ports:
  SDL $sdl_version with OSSys's video driver (the zlib licence: libraries/SDL2.LICENSE.txt);
  SDL_image $image_version, with stb_image (public domain) for PNG and JPEG (the zlib licence:
    libraries/SDL2_image.LICENSE.txt);
  SDL_ttf $ttf_version (the zlib licence: libraries/SDL2_ttf.LICENSE.txt);
  SDL_mixer $mixer_version with its own dr_flac and minimp3 (the zlib licence: libraries/SDL2_mixer.LICENSE.txt;
    dr_flac public domain or MIT-0, minimp3 public domain, as their files say);
  libvorbis $vorbis_version and libogg $ogg_version (BSD-3-Clause: libraries/libvorbis.COPYING, libraries/libogg.COPYING);
  FreeType $ft_version, built with -ossys-sjlj (the FreeType licence OR GNU GPL version 2 or later: used here under the
    GPL);
  libpng $png_version, built with -ossys-sjlj (the libpng licence: libraries/libpng.LICENSE);
  libxml2 $xml2_version (MIT: libraries/libxml2.Copyright);
  zlib $zlib_version (Zlib: libraries/zlib.LICENSE);
  libc++, libc++abi and libunwind of LLVM $(sed -n 's/^version=//p' "$(port libcxx)/build.sh") (Apache-2.0 WITH LLVM-exception);
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT), and OSSys's
    setjmp runtime (BSD-3-Clause);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception).
The program is linked keeping its functions' names, and the installed one is then made by OSSys's
packages/cli/src/freeze-build.ts with the list ossys/lincity-ng.freeze (Binaryen's Asyncify on the listed
functions only, so that the game can be frozen at its waits for a suspended session).
EOT
mark_built lincity-ng
echo "port: lincity-ng $version -> $stage: program $(( $(stat -c %s "$stage/lincity-ng") / 1024 )) KiB, data $(du -sk "$stage/data" | cut -f1) KiB"
