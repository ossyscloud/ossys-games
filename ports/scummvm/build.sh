#!/usr/bin/env bash
# ScummVM 2026.4.0, the program that runs the classic adventure games (and a good many others) from their own data
# files, as the application /apps/Games/!ScummVM: the program and its own data (themes, translations, the engines'
# support files) are staged under .cache/ports/out/apps/Games/!ScummVM, which `pnpm image` packs beside
# components/ossys-games/apps/Games/!ScummVM (its !Boot, !Run and sprite).
#
# Licence: GPL-3.0-or-later (COPYING), with parts under other licences that COPYRIGHT and LICENSES/ name (LGPL,
# BSD, MIT, Apache, ISC, MPL, BSL, the SIL Open Font License and others). It is a separate program, built here from
# its own sources and shipped with its licences (the release's COPYING and LICENSES/, which its "make install" puts
# in doc/) and a note of the source in doc/ (with this recipe); nothing of it is linked into or copied into OSSys's
# own code.
#
# No game data: a game is the player's own, added in ScummVM's launcher (Add Game...) from a directory of theirs
# under /home. Nothing of any game is in the image, and this recipe fetches none. What is shipped in data/ is
# ScummVM's own: its themes and translations and the support files its engines need beside a game's data
# (dists/engine-data), all part of its source release.
#
# How it is built: the release's own configure and Makefile as a cross build, with ossys-c++, on its SDL 2 backend
# with its POSIX parts (files, settings and saved games by XDG's directories under $HOME). Threads (SDL's sound
# and timers have threads of their own, so the main loop simply blocks: none of what its Emscripten target does
# with Asyncify is needed) and -ossys-sjlj (the Lua of several engines, Glk's interpreters and the JPEG reader
# leave by longjmp), so no Asyncify. The engines are linked in statically (its plugins would be libraries, which
# OSSys builds with Asyncify only): by default every engine the release counts as stable but those that need a
# library OSSys has no port of (the owner's decision of 27 Dec 2026; the last line this recipe prints says how many
# and how large), and with SCUMMVM_ENGINES=classic the set named below, 16 engines with all their parts (a program
# of 24.1 MiB, 6.6 MiB as served); and TestBed, its own test engine, which shows in the launcher only for a
# directory made for it.
#
# Linked: SDL 2 (OSSys's video driver; sound through SDL on /dev/dsp), zlib, libpng and FreeType (the -ossys-sjlj
# flavours), libogg and libvorbis, libFLAC (the base's recipe flac) and libmad (this component's recipe libmad: MP3,
# for the games and audio tracks compressed with ScummVM's tools), the IJG's libjpeg (built here, threaded, from the release the base's libjpeg
# recipe names), OSSys's OpenGL ES (ScummVM's OpenGL ES 2 mode, for the games in three dimensions and its OpenGL
# graphics mode; its default mode is SDL's software surface), and ossys-lgpl's FluidSynth (a General MIDI device
# beside ScummVM's own AdLib, MT-32 and other emulators; ScummVM's own soundfont, data/Roland_SC-55.sf2, is what it
# plays with unless Options names another; !Run makes AdLib the music device the first time). Left out, there being
# no port: Theora, libvpx, libmpeg2, FAAD, A52, GIF, libopenmpt, FriBidi; and the network (libcurl,
# SDL_net, ENet: no cloud storage, downloads, multiplayer or update check), text to speech, the system's file
# dialogs, the event recorder, Discord and the ImGui debugger.
#
# Two edits are made to the release, in place (under its licence, GPL-3.0-or-later): configure takes any wasm32
# host for Emscripten, which is narrowed to wasm32-*-emscripten; and the POSIX backend's "display the log file"
# starts a viewer by fork, which a program without Asyncify cannot do: it says it cannot (returns false) instead.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
here="$(port scummvm)"
"$(port sdl2-libs)/build.sh"
"$(port sjlj-libs)/build.sh"
"$(port gles)/build.sh"
"$(port fluidsynth)/build.sh"
"$(port flac)/build.sh"
"$(port libmad)/build.sh"
OSSYS_PORT_THREADS=1 "$(port libcxx)/build.sh"

export OSSYS_CC_THREADS=1 OSSYS_CC_STACK=8388608
dev="$ports/dev-threads" sjlj="$ports/dev-threads-sjlj" version=2026.4.0
stage="$out/apps/Games/!ScummVM" appdir='/apps/Games/!ScummVM'
jobs="${SCUMMVM_JOBS:-8}"
build="$ports/scummvm-build"
# Which engines: SCUMMVM_ENGINES is "all" (the default: every stable engine that builds), "classic" (the engines of
# the best-known adventures, below: a program a third of the size), or a list of ScummVM's engine names with commas.
# TestBed is always added. Less than all, the launcher detects games for the built engines only.
engines="${SCUMMVM_ENGINES:-all}"
classic=scumm,scumm-7-8,he,agi,sci,sci32,kyra,lol,eob,sword1,sword2,queen,sky,lure,agos,agos2,gob,saga,ihnm,tinsel,toon,mohawk,myst,mystme,riven,drascula
case "$engines" in
  all) engine_args=(--enable-engine=testbed) ;;
  classic) engine_args=(--disable-all-engines --disable-detection-full --enable-engine="$classic,testbed") ;;
  *) engine_args=(--disable-all-engines --disable-detection-full --enable-engine="$engines,testbed") ;;
esac
up_to_date scummvm <(echo "$engines") "$repo/.cache/sysroot-threads/.built-from" "$(port sdl2)/build.sh" "$(port sjlj-libs)/build.sh" "$(port libvorbis)/build.sh" "$(port gles)/build.sh" \
  "$(port fluidsynth)/build.sh" "$(port flac)/build.sh" "$(port libmad)/build.sh" "$(port libmad)"/patches/*.patch "$(port common)/logto.c" "$(port widelands)/openurl.c" "$repo/toolchains/musl/dl/sjlj.c" "$repo/toolchains/musl/dl/sjlj-cleanups.ts" \
  "$dev"/lib/lib{SDL2,vorbisfile,vorbis,ogg,FLAC,mad,z,fluidsynth,GLESv2,EGL}.a "$sjlj"/lib/lib{png16,freetype}.a \
  && [ -f "$stage/scummvm" ] && exit 0

# --- The source: GitHub's archive of the release's tag in ScummVM's own repository. ---
url="https://github.com/scummvm/scummvm/archive/refs/tags/v$version.tar.gz" sha=e9615bad3794121be740aef7270fe3bec75e9b372fbaadaf8a07bb8fe2aa016a
file="$ports/scummvm-$version.tar.gz"
[ -f "$file" ] || curl -fsSL -o "$file" "$url"
echo "$sha  $file" | sha256sum -c - >/dev/null
src="$ports/scummvm-$version-src"
rm -rf "$src" && mkdir -p "$src" && tar -xzf "$file" -C "$src" --strip-components=1
# configure: only Emscripten's own host is Emscripten.
sed -i 's|^wasm32-\*)$|wasm32-*-emscripten)|' "$src/configure"
grep -q '^wasm32-\*-emscripten)$' "$src/configure" || { echo "port: scummvm: configure's list of hosts has changed" >&2; exit 1; }
# The log file's viewer: no fork.
sed -i 's|^\tpid_t pid = fork();$|\tpid_t pid = -1; // OSSys: no fork (the program has no Asyncify)|' "$src/backends/platform/sdl/posix/posix.cpp"
grep -q 'pid_t pid = -1; // OSSys' "$src/backends/platform/sdl/posix/posix.cpp" || { echo "port: scummvm: posix.cpp's displayLogFile has changed" >&2; exit 1; }

rm -rf "$build" && mkdir -p "$build/bin"

# --- libjpeg, threaded, for this program alone (the base's is unthreaded): the same release as toolchains/ports/libjpeg. ---
jpeg_file="$(fetch_file https://www.ijg.org/files/jpegsrc.v10.tar.gz 8b9eaa13242690ebd03e1728ab1edf97a81a78ed6e83624d493655f31ac95ab5)"
mkdir -p "$build/jpeg-src" && tar -xf "$jpeg_file" -C "$build/jpeg-src" --strip-components=1
(cd "$build/jpeg-src" && quietly configure.log ./configure "${host_args[@]}" --prefix="$build/jpeg" --enable-static --disable-shared CFLAGS="-O2 -pthread" \
  && quietly build.log nice make -j4 libjpeg.la)
install -D -m 644 "$build/jpeg-src/.libs/libjpeg.a" "$build/jpeg/lib/libjpeg.a"
install -D -m 644 -t "$build/jpeg/include" "$build/jpeg-src"/{jpeglib.h,jconfig.h,jmorecfg.h,jerror.h}

# --- Configure. ---
# (configure asks freetype-config where FreeType is: one that names the -ossys-sjlj flavour, with libpng and zlib.)
cat > "$build/bin/freetype-config" <<EOF
#!/bin/sh
for a in "\$@"; do
  case "\$a" in
    --cflags) echo "-I$sjlj/include/freetype2" ;;
    --libs) echo "-L$sjlj/lib -L$dev/lib -lfreetype -lpng16 -lz" ;;
    --version) echo 26.4.20 ;;
  esac
done
EOF
chmod 755 "$build/bin/freetype-config"
# (OSSys's logto.c, so that !Run is of the plain form: what the program prints goes where OSSYS_LOG_TO says.)
"$CC" -pthread -O2 -Wall -Werror -c "$(port common)/logto.c" -o "$build/logto.o"
# (SDL_OpenURL's system half without fork, as Widelands has it: named before SDL's library, so that SDL's own, which
# forks, is not taken from it.)
"$CC" -pthread -ossys-sjlj -O2 -Wall -Werror -I"$dev/include/SDL2" -c "$(port widelands)/openurl.c" -o "$build/openurl.o"
cd "$build"
CXX="$repo/toolchains/musl/ossys-c++" RANLIB="$RANLIB" STRIP=true \
CXXFLAGS="-pthread -ossys-sjlj -w" \
LDFLAGS="-pthread -ossys-sjlj -fexceptions -Wl,--strip-all -L$sjlj/lib -L$dev/lib $build/logto.o $build/openurl.o -Wl,-u,eglGetDisplay -lGLESv2 -lEGL" \
quietly "$build/configure.log" "$src/configure" --host=wasm32-unknown-linux-musl --backend=sdl --enable-static --enable-release --disable-debug \
  "${engine_args[@]}" --opengl-mode=gles2 \
  --with-sdl-prefix="$dev" --with-zlib-prefix="$dev" --with-png-prefix="$sjlj" --with-ogg-prefix="$dev" --with-vorbis-prefix="$dev" --with-flac-prefix="$dev" --with-mad-prefix="$dev" \
  --with-freetype2-prefix="$build" --with-jpeg-prefix="$build/jpeg" --with-fluidsynth-prefix="$dev" \
  --disable-seq-midi --disable-timidity --disable-sndio --disable-alsa --disable-libcurl --disable-sdlnet --disable-enet --disable-cloud \
  --disable-eventrecorder --disable-updates --disable-tts --disable-system-dialogs --disable-discord --disable-taskbar --disable-imgui \
  --prefix="$appdir" --datadir="$appdir/data" --docdir="$appdir/doc"
sed -n '/^Checking for Ogg/,$p' "$build/configure.log" > "$build/configure.summary"
grep -q '^Checking for FLAC.*yes' "$build/configure.summary" && grep -q '^Checking for MAD... yes' "$build/configure.summary" || { echo "port: scummvm: configure did not find libFLAC and libmad" >&2; exit 1; }

# --- Build, then install into a directory of the build's, and stage from there. ---
quietly "$build/build.log" nice make -j"$jobs"
rm -rf "$build/inst"
quietly "$build/install.log" make install DESTDIR="$build/inst"
inst="$build/inst$appdir"
rm -rf "$stage" && mkdir -p "$stage/doc/ossys" "$stage/doc/libraries"
install -m 755 "$inst/bin/scummvm" "$stage/scummvm"
cp -r "$inst/data" "$stage/data"
cp -r "$inst/doc/." "$stage/doc/"
install -m 644 "$here/build.sh" "$(port widelands)/openurl.c" "$stage/doc/ossys/"
install -m 644 "$build/configure.summary" "$stage/doc/ossys/configure.summary"
install -D -m 644 -t "$stage/doc/ossys/libmad" "$(port libmad)/build.sh" "$(port libmad)"/patches/*.patch
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot-threads/.built-from")"
lib="$stage/doc/libraries"
tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$lib/musl.COPYRIGHT"
pc_version() { sed -n 's/^Version: *//p' "$dev/lib/pkgconfig/$1.pc"; }
version_of() { sed -n "s/^#define $2 *\"\(.*\)\".*/\1/p" "$1"; }
sdl_version="$(pc_version sdl2)" vorbis_version="$(pc_version vorbis)" ogg_version="$(pc_version ogg)" fluid_version="$(pc_version fluidsynth)" flac_version="$(pc_version flac)" mad_version=0.15.1b
ft_version="$(sed -n 's/^#define FREETYPE_\(MAJOR\|MINOR\|PATCH\) *\([0-9]*\).*/\2/p' "$sjlj/include/freetype2/freetype/freetype.h" | paste -sd.)"
png_version="$(version_of "$sjlj/include/png.h" PNG_LIBPNG_VER_STRING)"
zlib_version="$(version_of "$dev/include/zlib.h" ZLIB_VERSION)"
install -m 644 "$ports/SDL2-$sdl_version/LICENSE.txt" "$lib/SDL2.LICENSE.txt"
install -m 644 "$ports/libvorbis-$vorbis_version/COPYING" "$lib/libvorbis.COPYING"
install -m 644 "$ports/libogg-$ogg_version/COPYING" "$lib/libogg.COPYING"
install -m 644 "$ports/flac-$flac_version/COPYING.Xiph" "$lib/libFLAC.COPYING.Xiph"
install -m 644 "$ports/libmad-$mad_version/COPYING" "$lib/libmad.COPYING"
install -m 644 "$ports/libmad-$mad_version/COPYRIGHT" "$lib/libmad.COPYRIGHT"
install -m 644 "$ports/libpng-$png_version/LICENSE" "$lib/libpng.LICENSE"
install -m 644 "$ports/zlib-$zlib_version/LICENSE" "$lib/zlib.LICENSE"
install -m 644 "$ports/freetype-$ft_version/docs/FTL.TXT" "$lib/freetype.FTL.TXT"
install -m 644 "$build/jpeg-src/README" "$lib/libjpeg.README"
tar -xzOf "$ports/fluidsynth-$fluid_version.tar.gz" "fluidsynth-$fluid_version/LICENSE" > "$lib/fluidsynth.LICENSE"
cat > "$stage/doc/SOURCE" <<EOT
ScummVM $version, as built for OSSys: the program /apps/Games/!ScummVM/scummvm and its own data (data/: the themes,
translations and engines' support files of the release, as its "make install" puts them). No game is shipped: a
game's data is the player's own.

ScummVM is free software under the GNU General Public License, version 3 or (at your option) any later version
(COPYING, here; COPYRIGHT and AUTHORS name its authors). Parts of it are under other licences, each compatible with
that one: their texts are the COPYING.* files here, the release's LICENSES/ (the LGPL, for the MT-32 emulator among others;
BSD, MIT, ISC, Apache 2.0, MPL 2.0, BSL 1.0, Lua's, TinyGL's, GLAD's, the SIL Open Font License for fonts, and
Catharon's), and the sources' headers say which file is under which. The soundfont data/Roland_SC-55.sf2 is under
the GPL, version 3 or later (COPYRIGHT.Roland_SC-55).

  The release:  $url
                SHA-256 $sha
                (GitHub's archive of the tag v$version in ScummVM's own repository)

What OSSys changed (each change under ScummVM's licence; the lines are in ossys/build.sh, here):
  - configure: the host pattern that selects its Emscripten target, wasm32-*, is narrowed to wasm32-*-emscripten.
  - backends/platform/sdl/posix/posix.cpp: displayLogFile does not fork a viewer (pid_t pid = -1, so it returns
    false): this program has no Asyncify and cannot fork.
No other file of the release is changed. ossys/build.sh (OSSys's components/ossys-games/ports/scummvm/build.sh,
copied here) builds it with the release's own configure and Makefile, on the SDL 2 backend; ossys/configure.summary
is what configure found, with the engines built ("$engines": the recipe says which that is) and those left out.
Not built: the network (cloud storage, downloads, multiplayer, the update check), text to speech, the system's
file dialogs, the event recorder, the debugger's windows, and the decoders for which OSSys has no library (Theora,
VPX, MPEG-2, AAC, A52, GIF, libopenmpt) with the engines that need them.

Compiled for WebAssembly by OSSys's ossys-c++ (clang and wasm-ld of wasi-sdk, with threads; -ossys-sjlj, so setjmp
and longjmp are WebAssembly exceptions; then a Binaryen pass that checks for signals in its loops), and statically
linked with, each built by its recipe in OSSys's toolchains/ports unless said:
  SDL $sdl_version with OSSys's video driver (the zlib licence: libraries/SDL2.LICENSE.txt), its SDL_sysurl.o
    (which forks) replaced by ossys/openurl.c (OSSys's, GPL-2.0-or-later: xdg-open by posix_spawnp);
  FreeType $ft_version, built with -ossys-sjlj (the FreeType licence OR GNU GPL version 2 or later: used here under the
    FreeType licence, libraries/freetype.FTL.TXT);
  libpng $png_version, built with -ossys-sjlj (the libpng licence: libraries/libpng.LICENSE);
  zlib $zlib_version (Zlib: libraries/zlib.LICENSE);
  libvorbis $vorbis_version and libogg $ogg_version (BSD-3-Clause: libraries/libvorbis.COPYING, libraries/libogg.COPYING);
  libFLAC $flac_version, the FLAC decoder (BSD-3-Clause, Xiph.Org's: libraries/libFLAC.COPYING.Xiph);
  libmad $mad_version, the MPEG audio decoder, for MP3, built by OSSys's components/ossys-games/ports/libmad (GNU GPL
    version 2 or later: libraries/libmad.COPYING, libraries/libmad.COPYRIGHT),
    https://downloads.sourceforge.net/mad/libmad-$mad_version.tar.gz, SHA-256 bbfac3ed6bfbc2823d3775ebb931087371e142bb0e9bb1bee51a76a6e0078690,
    with two fixes for streams that are not well formed, from Debian's package of it (under the library's licence):
    ossys/libmad/0001-main-data-size.patch and ossys/libmad/0002-length-check.patch, each saying what it changes
    (layer3.c; and bit.c, frame.c, layer12.c, layer3.c), applied by ossys/libmad/build.sh;
  the Independent JPEG Group's libjpeg, release 10, built by this recipe with threads (the IJG licence:
    libraries/libjpeg.README; this software is based in part on the work of the Independent JPEG Group),
    https://www.ijg.org/files/jpegsrc.v10.tar.gz, SHA-256 8b9eaa13242690ebd03e1728ab1edf97a81a78ed6e83624d493655f31ac95ab5;
  FluidSynth $fluid_version, from OSSys's ossys-lgpl component (GNU LGPL 2.1 or later: libraries/fluidsynth.LICENSE);
  OSSys's OpenGL ES 3.0 and EGL 1.5 libraries over WebGL 2 (BSD-3-Clause), with Khronos's headers (MIT and Apache-2.0);
  libc++ and libc++abi, from LLVM (Apache-2.0 WITH LLVM-exception);
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception);
  and OSSys's logto.c (BSD-3-Clause), which sends what the program prints to the system log.
EOT
mark_built scummvm
echo "port: scummvm $version ($engines: $(sed -n '/^Engines (builtin):/,/^$/p' "$build/configure.summary" | grep -v TestBed | grep -c '^    [^ ]') engines and TestBed) -> $stage: program $(( $(stat -c %s "$stage/scummvm") / 1024 )) KiB, data $(du -sk "$stage/data" | cut -f1) KiB"
