#!/usr/bin/env bash
# The original LinCity 1.13.1 (Ian Peters, Corey Keasling and others; GPL-2.0-or-later: COPYING, COPYRIGHT; the
# classic game of 1998 to 2004, not LinCity-NG, which has its own recipe), as the application
# /apps/Games/!LinCityX: the program and its data are staged under .cache/ports/out/apps/Games/!LinCityX, which
# `pnpm image` packs beside components/ossys-games/apps/Games/!LinCityX (its !Boot, !Run and sprite).
#
# A separate program with its own data, built here from its own sources, unpatched, and shipped with its licence
# and a note of the source in doc/ (with this recipe); nothing of it is linked into or copied into OSSys's own code. It is plain Xlib (and XShm, which
# Xossys has not: it is left off), libpng and zlib, from the static libraries in .cache/ports/dev. SVGAlib
# is not used. It is built without gettext (the translations are left out) and as one unthreaded program.
#
# No configure (the release's is of 2004): config.h is written here, the source lists are the release's own
# (Makefile.am and modules/Makefile.am). The game finds its data by the environment variable LINCITY_HOME
# (the application's !Run sets it) and keeps saved games in $HOME/.lincity.
#
# Built with -ossys-sjlj (setjmp and longjmp as WebAssembly exceptions, no Asyncify): the game never forks
# (its gzip and the like are system() and popen(), which are posix_spawn), and its one setjmp is readpng.c's,
# for libpng's errors; libpng is the flavour of toolchains/ports/sjlj-libs (.cache/ports/dev-sjlj), linked
# before the ordinary libraries.
#
# The source is the release tarball Debian keeps as its upstream copy (lincity.sourceforge.net's own host
# no longer serves it).
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
source "$(port xorgproto)/x11.sh"
version=1.13.1
stage="$out/apps/Games/!LinCityX"
"$(port sjlj-libs)/build.sh"
up_to_date lincity-x11 "$ports/dev/lib/libX11.a" "$ports/dev/lib/libpng.a" "$(port sjlj-libs)/build.sh" "$repo/toolchains/musl/dl/sjlj.c" \
  && [ -f "$stage/lincity" ] && exit 0
for f in libX11.a libXext.a libpng.a libz.a; do
  [ -f "$ports/dev/lib/$f" ] || { echo "port: lincity-x11 needs $f: run the X and zlib/libpng recipes first" >&2; exit 1; }
done

url=https://snapshot.debian.org/archive/debian/20050312T000000Z/pool/main/l/lincity/lincity_$version.orig.tar.gz sha=7b4cbd11ffd4cbed79a0aadb25f2b1c34e25a8201182fbb259ce2f450fe5015d
src="$(fetch "$url" "$sha")"
build="$src/ossys-build"
mkdir -p "$build"
cat > "$build/config.h" <<EOT
/* Written by components/ossys-games/ports/lincity-x11/build.sh in place of configure's. */
#define PACKAGE "lincity"
#define VERSION "$version"
#define DEFAULT_LIBDIR "/apps/Games/!LinCityX/data"
#define STDC_HEADERS 1
#define HAVE_UNISTD_H 1
#define HAVE_STRING_H 1
#define HAVE_STDLIB_H 1
#define HAVE_LIMITS_H 1
#define HAVE_DIRENT_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_GETCWD 1
#define HAVE_GETTIMEOFDAY 1
#define HAVE_MKDIR 1
#define HAVE_POPEN 1
#define HAVE_STRDUP 1
#define HAVE_STRCASECMP 1
#define HAVE_SETENV 1
#define HAVE_PUTENV 1
#define HAVE_GZIP 1
#define TIME_WITH_SYS_TIME 1
#define SIZEOF_CHAR 1
#define SIZEOF_SHORT 2
#define SIZEOF_INT 4
#define SIZEOF_LONG 4
EOT
cd "$src"
mapfile -t sources < <(echo ldsvgui.c splash.c lchelp.c main.c mouse.c mps.c screen.c pixmap.c cliglobs.c geometry.c pbar.c \
  module_buttons.c dialbox.c lcx11.c lclib.c power.c ldsvguts.c engine.c transport.c market.c simulate.c shrtypes.c \
  lintypes.c readpng.c timer.c fileutil.c shrglobs.c stats.c | tr ' ' '\n'; ls modules/*.c)
objects=()
for s in "${sources[@]}"; do
  o="$build/$(echo "$s" | tr / _ | sed 's/\.c$/.o/')"
  # (Old C: a few globals are tentative definitions in headers, merged at the link by --allow-multiple-definition,
  # all zero. OSSYS_CC_FPCAST=1: calls through mismatched function pointers are what WebAssembly traps on.)
  OSSYS_CC_FPCAST=1 nice "$CC" -ossys-sjlj -O2 -w -std=gnu89 -DHAVE_CONFIG_H -DLC_X11=1 -I"$build" -I. -Imodules -I"$ports/dev/include" -c "$s" -o "$o" &
  objects+=("$o")
  while [ "$(jobs -r | wc -l)" -ge 4 ]; do wait -n; done
done
wait
for o in "${objects[@]}"; do [ -f "$o" ] || { echo "port: lincity-x11: $o failed to compile" >&2; exit 1; }; done
quietly "$build/link.log" nice "$CC" -ossys-sjlj -Wl,--strip-all -Wl,--allow-multiple-definition -o "$build/lincity" "${objects[@]}" \
  -L"$ports/dev-sjlj/lib" -L"$ports/dev/lib" \
  -lXext -lX11 -lxcb -lXau -lpng16 -lz -lm

rm -rf "$stage" && mkdir -p "$stage/data" "$stage/doc"
install -m 755 "$build/lincity" "$stage/lincity"
for d in help icons messages opening; do
  find "$d" -type f ! -path '*/CVS/*' ! -path '*/ca/*' | while read -r f; do install -D -m 644 "$f" "$stage/data/$f"; done
done
install -m 644 colour.pal "$stage/data/colour.pal"
install -m 644 -t "$stage/doc" COPYING COPYRIGHT Acknowledgements README CHANGES
# A note of the source (the GPL asks it of whoever distributes the game): the release, what is linked in, with this
# recipe copied beside it and the libraries' licences in libraries/.
mkdir -p "$stage/doc/ossys" "$stage/doc/libraries"
install -m 644 "$(port lincity-x11)/build.sh" "$stage/doc/ossys/build.sh"
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot/.built-from")"
tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$stage/doc/libraries/musl.COPYRIGHT"
# (The versions linked are read from the libraries' headers and pkg-config files; their sources are unpacked beside
# this one.)
pc_version() { sed -n 's/^Version: *//p' "$ports/dev/lib/pkgconfig/$1.pc"; }
version_of() { sed -n "s/^#define $2 *\"\(.*\)\".*/\1/p" "$1"; }
x11_version="$(pc_version x11)" xext_version="$(pc_version xext)" xcb_version="$(pc_version xcb)" xau_version="$(pc_version xau)"
png_version="$(version_of "$ports/dev-sjlj/include/png.h" PNG_LIBPNG_VER_STRING)"
zlib_version="$(version_of "$ports/dev/include/zlib.h" ZLIB_VERSION)"
install -m 644 "$ports/libX11-$x11_version/COPYING" "$stage/doc/libraries/libX11.COPYING"
install -m 644 "$ports/libXext-$xext_version/COPYING" "$stage/doc/libraries/libXext.COPYING"
install -m 644 "$ports/libxcb-$xcb_version/COPYING" "$stage/doc/libraries/libxcb.COPYING"
install -m 644 "$ports/libXau-$xau_version/COPYING" "$stage/doc/libraries/libXau.COPYING"
install -m 644 "$ports/libpng-$png_version/LICENSE" "$stage/doc/libraries/libpng.LICENSE"
install -m 644 "$ports/zlib-$zlib_version/LICENSE" "$stage/doc/libraries/zlib.LICENSE"
cat > "$stage/doc/SOURCE" <<EOT
LinCity $version, as built for OSSys: the program /apps/Games/!LinCityX/lincity and its data (data/: the
release's help, icons, messages, opening screens and colour.pal; its translations are left out).

LinCity is free software under the GNU General Public License (COPYRIGHT and README, here, name the licence;
COPYING, here, is version 2 of it). Neither names a version, so under the licence's section 9 any version the
Free Software Foundation has published may be chosen. The data is part of the release and under the same licence.

  The release:  $url
                SHA-256 $sha
                (the release's tarball as Debian keeps it: its own site no longer serves it)

OSSys changed none of the release's files. ossys/build.sh (OSSys's components/ossys-games/ports/lincity-x11/build.sh, copied
here) builds it without configure: it writes config.h (its text is in the recipe), and compiles the sources the
release's Makefile.am and modules/Makefile.am list, for X (LC_X11), without translations.

Compiled for WebAssembly by OSSys's ossys-cc (clang and wasm-ld of wasi-sdk 34.0; -ossys-sjlj, so its setjmp and
longjmp are WebAssembly exceptions; adapters for calls through function pointers of the wrong type; then a
Binaryen pass that checks for signals in its loops), and statically linked with, each built by its recipe in
OSSys's toolchains/ports:
  libX11 $x11_version, libXext $xext_version, libxcb $xcb_version and libXau $xau_version (MIT/X11-style licences:
    libraries/libX11.COPYING, libXext.COPYING, libxcb.COPYING, libXau.COPYING);
  libpng $png_version, built with -ossys-sjlj (the libpng licence: libraries/libpng.LICENSE);
  zlib $zlib_version (Zlib: libraries/zlib.LICENSE);
  musl $musl, the C library, with OSSys's port to wasm32 (MIT: libraries/musl.COPYRIGHT), and OSSys's setjmp runtime
    (BSD-3-Clause);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception).
EOT
# Its sprite for the icon (our own drawing: a small city by a river; components/ossys-games/apps/Games/!LinCityX/!Boot names the directory).
mkdir -p "$stage/!Sprites"
cat > "$stage/!Sprites/!lincityx.svg" <<'EOT'
<svg xmlns="http://www.w3.org/2000/svg" width="34" height="34" viewBox="0 0 34 34">
<rect x="1" y="1" width="32" height="32" rx="3" fill="#6fae4a" stroke="#2b5a1e"/>
<path d="M1 24 Q12 18 20 25 T33 21 V28 Q22 32 14 28 T1 30 Z" fill="#3f86c8"/>
<rect x="6" y="10" width="7" height="9" fill="#d9d2c0" stroke="#555"/><rect x="15" y="5" width="6" height="14" fill="#b9b2a0" stroke="#555"/>
<rect x="23" y="12" width="7" height="7" fill="#e0b070" stroke="#555"/><path d="M5 10 L9.5 6 L14 10 Z" fill="#a33" stroke="#555"/>
</svg>
EOT
mark_built lincity-x11
echo "port: lincity-x11 $version -> $stage: program $(( $(stat -c %s "$stage/lincity") / 1024 )) KiB, data $(du -sk "$stage/data" | cut -f1) KiB"
