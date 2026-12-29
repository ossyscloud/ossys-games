#!/usr/bin/env bash
# Freeciv 3.2.7, the turn-based game of empires, as the application /apps/Games/!Freeciv: the SDL 2 client, and the
# server with its computer players, which the client starts for a game on this computer. Staged under
# .cache/ports/out/apps/Games/!Freeciv (bin/freeciv-sdl2, bin/freeciv-server, share/freeciv, doc, the sprite), which
# `pnpm image` packs beside components/ossys-games/apps/Games/!Freeciv (its !Boot and !Run).
#
# Licence: GPL-2.0-or-later (COPYING), and with it the rulesets, scenarios, pictures and flags, which name their artists
# in their .spec files and state no other terms. A separate program with its own data, built here from its own sources
# with the patches beside this file, its licence and a note of the source in doc/; nothing of it is linked into or
# copied into OSSys's own code. Shipped of the data: one tileset (amplio2, the client's own choice for a square map, and
# misc/), the SDL 2 client's one theme, and the flags those use. Not shipped: the other tilesets, the sounds and music
# (no licence is stated for each), the theme's fonts (its DejaVu Sans is the image's; the Chinese, Japanese and Korean
# ones are for translations, which are not built) and the ruleset editor's files.
#
# How it is built: the release's own Meson build as a cross build (components/ossys-lgpl/ports/gtk3/meson.sh has
# meson and the cross file), with threads (the server saves in a thread, and the tex computer player thinks in one;
# SDL has its own) and -ossys-sjlj (its Lua leaves by longjmp, and FreeType), so no Asyncify: neither program forks. The
# computer players' modules (classic, tex) are linked in, which is what the release does unless asked for modules
# loaded as it runs. tolua, which writes the Lua bindings, is built first for the build machine, from the release's own
# copy; the other generators are Python. The build directory is kept (.cache/ports/freeciv-build).
#
# Linked: ICU (upper and lower case alone, none of its data), zlib, and liblzma, since Freeciv's saved games
# elsewhere are .sav.xz; the client also SDL 2, SDL2_image, SDL2_ttf with FreeType and libpng, and SDL2_gfx's rotozoom
# from the release's own copy (what it does where pkg-config knows no SDL2_gfx). Left out: the metaserver and downloads
# (libcurl) and the database of users (SQLite), by patches/0001; the other clients, sound, the ruleset editor and the
# other tools, readline, ImageMagick and translations.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
source "$(port gtk3)/meson.sh"
here="$(port freeciv)"
"$(port icu)/build.sh"
OSSYS_PORT_THREADS=1 "$(port zlib)/build.sh"
OSSYS_PORT_THREADS=1 "$(port xz)/build.sh"
OSSYS_PORT_THREADS=1 "$(port libcxx)/build.sh"
"$(port sdl2-libs)/build.sh"
"$(port sjlj-libs)/build.sh"

version=3.2.7 sha=2720076d50f29db42cdc5e510e7c098f7793f7c0ac410fdf390a52bc57507917
url="https://files.freeciv.org/stable/freeciv-$version.tar.xz"
appdir='/apps/Games/!Freeciv' stage="$out/apps/Games/!Freeciv" build="$ports/freeciv-build"
jobs="${FREECIV_JOBS:-4}" sjlj="$ports/dev-threads-sjlj"
patches=("$here"/patches/*.patch)
m_up_to_date freeciv icu sdl2-image sdl2-ttf sjlj-libs "$dev/lib/libSDL2.a" "$(port common)/logto.c" "${patches[@]}" \
  && [ -f "$stage/bin/freeciv-sdl2" ] && exit 0

src="$(fetch "$url" "$sha")"
m_patch "$src" "${patches[@]}"

# tolua, for the build machine.
mkdir -p "$build"
tolua="$src/dependencies/tolua-5.2"
quietly "$build/tolua.log" gcc -O1 -w -I"$tolua/include" -I"$src/dependencies/lua-5.4/src" -o "$build/tolua" \
  "$tolua"/src/bin/{tolua,toluabind}.c "$tolua"/src/lib/tolua_{event,is,map,push,to}.c \
  $(ls "$src"/dependencies/lua-5.4/src/l*.c | grep -v '/luac\?\.c$') -lm

# logto.c (OSSYS_LOG_TO: what a program says goes to the system log, as !Run asks for the client) is linked into both
# programs. It and the -ossys-sjlj flavours of FreeType and libpng are named before the libraries Meson finds, whose
# copies are then not taken; the server uses neither library.
"$CC" -pthread -ossys-sjlj -O2 -Wall -Werror -c "$(port common)/logto.c" -o "$build/logto.o"

# The cross build. (The stack: 8 MiB, as a program has elsewhere.)
export OSSYS_CC_STACK=8388608
sed -e "s|^\[binaries\]|&\ntolua = '$build/tolua'|" \
  -e "s|^\[properties\]|&\ncross_inc_path = '$dev/include'|" "$cross" > "$build/cross.new"
cat >> "$build/cross.new" <<EOT

[built-in options]
c_args = ['-ossys-sjlj', '-w', '-I$dev/include', '-DFREECIV_PATIENT_CONNECT']
c_link_args = ['-ossys-sjlj', '-Wl,--strip-all', '$build/logto.o', '$sjlj/lib/libfreetype.a', '$sjlj/lib/libpng16.a', '-L$dev/lib']
EOT
# (Meson does not read a changed cross file into a directory it has set up: then from the beginning, a minute.)
cmp -s "$build/cross.new" "$build/cross.ini" || rm -rf "$build/meson"
mv "$build/cross.new" "$build/cross.ini"
[ -f "$build/meson/build.ninja" ] && again=--reconfigure || again=
OSSYS_CC_NOPOLL=1 quietly "$build/setup.log" env -u CC -u AR -u RANLIB -u STRIP -u PKG_CONFIG "$meson" setup $again "$build/meson" "$src" \
  --cross-file "$build/cross.ini" --prefix="$appdir" --bindir=bin --datadir=share --buildtype=release -Doptimization=2 \
  -Ddefault_library=static -Dwrap_mode=nofallback -Dserver=enabled -Dclients=sdl2 -Dfcmp=[] -Dtools=[] -Daudio=none \
  -Dmetaserver=false -Dfcdb=false -Dnls=false -Dmwand=false -Dsvgflags=false -Dreadline=false -Dsyslua=false
quietly "$build/build.log" nice ninja -C "$build/meson" -j"$jobs"

rm -rf "$build/root" "$stage" && mkdir -p "$stage/share" "$stage/doc/ossys/patches" "$stage/doc/libraries"
quietly "$build/install.log" "$meson" install -C "$build/meson" --no-rebuild --destdir "$build/root"
for p in freeciv-sdl2 freeciv-server; do install -D -m 755 "$build/root$appdir/bin/$p" "$stage/bin/$p"; done
data="$stage/share/freeciv"
cp -r "$build/root$appdir/share/freeciv" "$data"
# (The ruleset editor's own files, and a ruleset to begin a new one from, of no use in a game.)
rm -rf "$data"/{ruledit,stub}
# One tileset, amplio2; its flags are the large ones. No sounds and no music.
rm -rf "$data"/{alio,cimpletoon,hex2t,hexemplio,isophex,isotrident,toonhex,trident}{,.tilespec} "$data"/std{sounds,music}{,.soundspec,.musicspec}
find "$data/flags" -name '*.png' ! -name '*-large.png' -delete
# The theme's font is DejaVu Sans, which the image has. (A relative link, so that it leads there in the staged tree too.)
theme="$data/themes/gui-sdl2/human"
rm -f "$theme"/{fireflysung,sazanami-gothic,UnDotum,DejaVuSans}.ttf "$theme"/COPYING.*
ln -s ../../../../../../../../usr/share/fonts/dejavu/DejaVuSans.ttf "$theme/DejaVuSans.ttf"
install -D -m 644 "$src/data/icons/128x128/freeciv-client.png" "$stage/!Sprites/!freeciv.png"
chmod -R u=rwX,go=rX "$stage/share"

doc="$stage/doc" lib="$stage/doc/libraries"
install -m 644 -t "$doc" "$src"/{COPYING,NEWS-3.2} "$src"/doc/{README,HOWTOPLAY,README.AI,README.rulesets}
install -m 644 "$src/data/flags/credits" "$doc/flags.credits"
install -m 644 "$here/build.sh" "$(port common)/logto.c" "$doc/ossys/"
install -m 644 -t "$doc/ossys/patches" "${patches[@]}"
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot-threads/.built-from")"
tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$lib/musl.COPYRIGHT"
version_of() { sed -n "s/^#define $2 *\"\(.*\)\".*/\1/p" "$1"; }
zlib_version="$(version_of "$dev/include/zlib.h" ZLIB_VERSION)"
icu_version="$(version_of "$dev/include/unicode/uvernum.h" U_ICU_VERSION)"
xz_version="$(sed -n 's/^Version: *//p' "$dev/lib/pkgconfig/liblzma.pc")"
llvm_version="$(sed -n 's/^version=//p' "$(port libcxx)/build.sh")"
install -m 644 "$ports/zlib-$zlib_version/LICENSE" "$lib/zlib.LICENSE"
install -m 644 "$ports/icu4c-$icu_version-sources/LICENSE" "$lib/icu.LICENSE"
install -m 644 "$ports/xz-$xz_version/COPYING.0BSD" "$lib/liblzma.COPYING.0BSD"
pc_version() { sed -n 's/^Version: *//p' "$dev/lib/pkgconfig/$1.pc"; }
sdl_version="$(pc_version sdl2)" image_version="$(pc_version SDL2_image)" ttf_version="$(pc_version SDL2_ttf)"
ft_version="$(sed -n 's/^#define FREETYPE_\(MAJOR\|MINOR\|PATCH\) *\([0-9]*\).*/\2/p' "$sjlj/include/freetype2/freetype/freetype.h" | paste -sd.)"
png_version="$(version_of "$sjlj/include/png.h" PNG_LIBPNG_VER_STRING)"
install -m 644 "$ports/SDL2-$sdl_version/LICENSE.txt" "$lib/SDL2.LICENSE.txt"
install -m 644 "$ports/SDL2_image-$image_version/LICENSE.txt" "$lib/SDL2_image.LICENSE.txt"
install -m 644 "$ports/SDL2_ttf-$ttf_version/LICENSE.txt" "$lib/SDL2_ttf.LICENSE.txt"
install -m 644 "$ports/libpng-$png_version/LICENSE" "$lib/libpng.LICENSE"
sed -n '1,/\*\//p' "$src/dependencies/SDL2_gfx/SDL2_rotozoom.c" > "$lib/SDL2_gfx.LICENSE"
sed -n '/^\* Copyright (C)/,/^\*\*\*/p' "$src/dependencies/lua-5.4/src/lua.h" > "$lib/lua.COPYRIGHT"
[ -s "$lib/lua.COPYRIGHT" ]
install -m 644 "$tolua/README" "$lib/tolua.README"
cat > "$doc/SOURCE" <<EOT
Freeciv $version, as built for OSSys: the SDL 2 client, $appdir/bin/freeciv-sdl2, the server it plays on,
$appdir/bin/freeciv-server, and their data ($appdir/share/freeciv: the rulesets, the nations and the
scenarios, as the release has them, less the ruleset editor's files and the empty ruleset "stub"; the tileset amplio2
with misc/, buildings/ and wonders/; the client's theme; and the large flags. The release's other tilesets, its sounds
and its music are not here).

Freeciv is free software under the GNU General Public License, version 2 or (at your option) any later version
(COPYING, here), its data with it: the pictures' artists are named in the .spec, .tspec and .themespec files beside
them, and the flags' in share/freeciv/misc/flags.spec. Parts of the data are from elsewhere, as those files say:
pictures from Battle for Wesnoth, xgalaga, GIMP, Red Hat's Bluecurve and the GNOME icon theme; the client's arrows, its
turn gear, light bulb, sign and monitor from Ubuntu's Human theme; flags from Sodipodi's and Open Clip Art's
collections, from Wikimedia Commons and by those named; and old engravings in the public domain. The release states no
other terms for any of them. The theme's font is the system's DejaVu Sans, not a part of this.

Libraries in the release, built with it: Lua 5.4 (MIT: libraries/lua.COPYRIGHT), tolua 5.2 (its own terms:
libraries/tolua.README), cvercmp (GPL-2.0-or-later) and SDL2_gfx's rotozoom (Zlib: libraries/SDL2_gfx.LICENSE).
OSSys's changes are under the GPL, version 2 or later.

  The release:  $url
                SHA-256 $sha

OSSys's changes are the patches in ossys/patches (patch -p1 in the release's directory applies them), each with its
reason at its head. ossys/build.sh (OSSys's components/ossys-games/ports/freeciv/build.sh, copied here) applies them and
gives the configuration: Freeciv's own Meson build, as a cross build, the server and the SDL 2 client. One file of
OSSys's own is built in: ossys/logto.c (what a program says to the system log, BSD-3-Clause).

Compiled for WebAssembly by OSSys's ossys-cc (clang and wasm-ld of wasi-sdk 34.0, with threads; -ossys-sjlj, so setjmp
and longjmp are WebAssembly exceptions; then a Binaryen pass that checks for signals in its loops), and statically
linked with, each built by its recipe in OSSys's toolchains/ports:
  ICU $icu_version, its common library (the Unicode Licence v3, with the notices of what ICU carries: libraries/icu.LICENSE);
  SDL $sdl_version with OSSys's video driver (the zlib licence: libraries/SDL2.LICENSE.txt; the client alone, as the next four);
  SDL_image $image_version, with stb_image (public domain) for PNG (the zlib licence: libraries/SDL2_image.LICENSE.txt);
  SDL_ttf $ttf_version (the zlib licence: libraries/SDL2_ttf.LICENSE.txt);
  FreeType $ft_version, built with -ossys-sjlj (the FreeType licence OR GNU GPL version 2 or later: used here under the GPL);
  libpng $png_version, built with -ossys-sjlj (the libpng licence: libraries/libpng.LICENSE);
  zlib $zlib_version (Zlib: libraries/zlib.LICENSE);
  liblzma of XZ Utils $xz_version (0BSD: libraries/liblzma.COPYING.0BSD);
  libc++, libc++abi and libunwind of LLVM $llvm_version (Apache-2.0 WITH LLVM-exception);
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT), and OSSys's
    setjmp runtime (BSD-3-Clause);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception).
EOT
mark_built freeciv
kib() { echo $(( $(stat -c %s "$1") / 1024 )); }
echo "port: freeciv $version -> $stage: client $(kib "$stage/bin/freeciv-sdl2") KiB, server $(kib "$stage/bin/freeciv-server") KiB, data $(du -sk --apparent-size "$data" | cut -f1) KiB in $(find "$data" -type f | wc -l) files"
