#!/usr/bin/env bash
# Freeciv 3.2.7, the turn-based game of empires, for the application /apps/Games/!Freeciv: so far its server alone,
# with the computer players, the rulesets and the nations (no scenarios yet: the release installs those with a client), staged under
# .cache/ports/out/apps/Games/!Freeciv (bin/freeciv-server, share/freeciv, doc). `pnpm image` packs that only once
# components/ossys-games/apps/Games/!Freeciv is there (its !Boot, !Run and sprite), which comes with the client.
#
# Licence: GPL-2.0-or-later (COPYING), rulesets and scenarios with it. A separate program with its own data, built
# here from its own sources with the patches beside this file, its licence and a note of the source in doc/; nothing
# of it is linked into or copied into OSSys's own code. Its tilesets, flags, sounds and music are not staged yet.
#
# How it is built: the release's own Meson build as a cross build (components/ossys-lgpl/ports/gtk3/meson.sh has
# meson and the cross file), with threads (the server saves in a thread, and the tex computer player thinks in one)
# and -ossys-sjlj (its Lua leaves by longjmp), so no Asyncify: the server never forks. The computer players' modules
# (classic, tex) are linked in, which is what the release does unless asked for modules loaded as it runs. tolua,
# which writes the Lua bindings, is built first for the build machine, from the release's own copy; the other
# generators are Python. The build directory is kept (.cache/ports/freeciv-build): another option below, such as a
# client, compiles what it adds.
#
# Linked: ICU (upper and lower case alone, none of its data), zlib, and liblzma, since Freeciv's saved games
# elsewhere are .sav.xz. Left out: the metaserver and downloads (libcurl) and the database of users (SQLite), by
# patches/0001; the clients, the ruleset editor and the other tools, readline, ImageMagick and translations.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
source "$(port gtk3)/meson.sh"
here="$(port freeciv)"
"$(port icu)/build.sh"
OSSYS_PORT_THREADS=1 "$(port zlib)/build.sh"
OSSYS_PORT_THREADS=1 "$(port xz)/build.sh"
OSSYS_PORT_THREADS=1 "$(port libcxx)/build.sh"

version=3.2.7 sha=2720076d50f29db42cdc5e510e7c098f7793f7c0ac410fdf390a52bc57507917
url="https://files.freeciv.org/stable/freeciv-$version.tar.xz"
appdir='/apps/Games/!Freeciv' stage="$out/apps/Games/!Freeciv" build="$ports/freeciv-build"
jobs="${FREECIV_JOBS:-4}"
patches=("$here"/patches/*.patch)
m_up_to_date freeciv icu "${patches[@]}" && [ -f "$stage/bin/freeciv-server" ] && exit 0

src="$(fetch "$url" "$sha")"
m_patch "$src" "${patches[@]}"

# tolua, for the build machine.
mkdir -p "$build"
tolua="$src/dependencies/tolua-5.2"
quietly "$build/tolua.log" gcc -O1 -w -I"$tolua/include" -I"$src/dependencies/lua-5.4/src" -o "$build/tolua" \
  "$tolua"/src/bin/{tolua,toluabind}.c "$tolua"/src/lib/tolua_{event,is,map,push,to}.c \
  $(ls "$src"/dependencies/lua-5.4/src/l*.c | grep -v '/luac\?\.c$') -lm

# The cross build. (The stack: 8 MiB, as a program has elsewhere.)
export OSSYS_CC_STACK=8388608
sed -e "s|^\[binaries\]|&\ntolua = '$build/tolua'|" \
  -e "s|^\[properties\]|&\ncross_inc_path = '$dev/include'|" "$cross" > "$build/cross.ini"
cat >> "$build/cross.ini" <<EOT

[built-in options]
c_args = ['-ossys-sjlj', '-w', '-I$dev/include']
c_link_args = ['-ossys-sjlj', '-Wl,--strip-all', '-L$dev/lib']
EOT
[ -f "$build/meson/build.ninja" ] && again=--reconfigure || again=
OSSYS_CC_NOPOLL=1 quietly "$build/setup.log" env -u CC -u AR -u RANLIB -u STRIP -u PKG_CONFIG "$meson" setup $again "$build/meson" "$src" \
  --cross-file "$build/cross.ini" --prefix="$appdir" --bindir=bin --datadir=share --buildtype=release -Doptimization=2 \
  -Ddefault_library=static -Dwrap_mode=nofallback -Dserver=enabled -Dclients=[] -Dfcmp=[] -Dtools=[] -Daudio=none \
  -Dmetaserver=false -Dfcdb=false -Dnls=false -Dmwand=false -Dreadline=false -Dsyslua=false
quietly "$build/build.log" nice ninja -C "$build/meson" -j"$jobs"

rm -rf "$build/root" "$stage" && mkdir -p "$stage/share" "$stage/doc/ossys/patches" "$stage/doc/libraries"
quietly "$build/install.log" "$meson" install -C "$build/meson" --no-rebuild --destdir "$build/root"
install -D -m 755 "$build/root$appdir/bin/freeciv-server" "$stage/bin/freeciv-server"
cp -r "$build/root$appdir/share/freeciv" "$stage/share/freeciv"
# (The ruleset editor's own files, and a ruleset to begin a new one from, of no use in a game.)
rm -rf "$stage/share/freeciv/ruledit" "$stage/share/freeciv/stub"
chmod -R u=rwX,go=rX "$stage/share"

doc="$stage/doc" lib="$stage/doc/libraries"
install -m 644 -t "$doc" "$src"/{COPYING,NEWS-3.2} "$src"/doc/{README,HOWTOPLAY,README.AI,README.rulesets}
install -m 644 "$here/build.sh" "$doc/ossys/build.sh"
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
sed -n '/^\* Copyright (C)/,/^\*\*\*/p' "$src/dependencies/lua-5.4/src/lua.h" > "$lib/lua.COPYRIGHT"
[ -s "$lib/lua.COPYRIGHT" ]
install -m 644 "$tolua/README" "$lib/tolua.README"
cat > "$doc/SOURCE" <<EOT
Freeciv $version, as built for OSSys: the server, $appdir/bin/freeciv-server, and what it plays by
($appdir/share/freeciv: the rulesets and the nations, as the release has them, less the ruleset
editor's files and the empty ruleset "stub").

Freeciv is free software under the GNU General Public License, version 2 or (at your option) any later version
(COPYING, here), the rulesets with it. Libraries in the release, built with it: Lua 5.4 (MIT: libraries/lua.COPYRIGHT),
tolua 5.2 (its own terms: libraries/tolua.README) and cvercmp (GPL-2.0-or-later). OSSys's changes are under the GPL,
version 2 or later.

  The release:  $url
                SHA-256 $sha

OSSys's changes are the patches in ossys/patches (patch -p1 in the release's directory applies them), each with its
reason at its head. ossys/build.sh (OSSys's components/ossys-games/ports/freeciv/build.sh, copied here) applies them and
gives the configuration: Freeciv's own Meson build, as a cross build, the server alone.

Compiled for WebAssembly by OSSys's ossys-cc (clang and wasm-ld of wasi-sdk 34.0, with threads; -ossys-sjlj, so setjmp
and longjmp are WebAssembly exceptions; then a Binaryen pass that checks for signals in its loops), and statically
linked with, each built by its recipe in OSSys's toolchains/ports:
  ICU $icu_version, its common library (the Unicode Licence v3, with the notices of what ICU carries: libraries/icu.LICENSE);
  zlib $zlib_version (Zlib: libraries/zlib.LICENSE);
  liblzma of XZ Utils $xz_version (0BSD: libraries/liblzma.COPYING.0BSD);
  libc++, libc++abi and libunwind of LLVM $llvm_version (Apache-2.0 WITH LLVM-exception);
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT), and OSSys's
    setjmp runtime (BSD-3-Clause);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception).
EOT
mark_built freeciv
echo "port: freeciv $version (the server) -> $stage: program $(( $(stat -c %s "$stage/bin/freeciv-server") / 1024 )) KiB, data $(du -sk --apparent-size "$stage/share" | cut -f1) KiB in $(find "$stage/share" -type f | wc -l) files"
