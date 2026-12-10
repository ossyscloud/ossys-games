#!/usr/bin/env bash
# Widelands 1.3.1, the real-time strategy and economy game, as the application /apps/Games/!Widelands:
# the program and its data are staged under .cache/ports/out/apps/Games/!Widelands, which `pnpm image`
# packs beside components/ossys-games/apps/Games/!Widelands (its !Boot, !Run and sprite).
#
# Licence: GPL-2.0-or-later (COPYING), its data under the licences named in its CREDITS; the fonts it
# carries (data/i18n/fonts) under theirs, beside them. A separate program with its own data, built here
# from its own sources with the changes below, the licences in its doc directory with a note of the
# source, this recipe and its files, and the changes as a patch; nothing of it is linked into or copied
# into OSSys's own code. OSSys's small files linked into it are our own:
# glcompat/ (below) and openurl.c (below), GPL-2.0-or-later, and toolchains/ports/common/logto.c (BSD-3-Clause; OSSYS_LOG_TO, so that !Run is
# of the plain form).
# packfs/pack_filesystem.{h,cc}, which read its packed data (below), are written for Widelands and added
# to its sources, so they are part of it: GPL-2.0-or-later.
#
# What it needs: SDL2, SDL2_image, SDL2_mixer, SDL2_ttf, libpng and zlib (the ports, threads only:
# toolchains/ports/sdl2-libs), ICU (toolchains/ports/icu: Widelands uses UnicodeString and character
# properties), Asio 1.28.0 (header only, the version Widelands' own utils/download_asio.sh fetches;
# Boost Software Licence, nothing of it shipped but compiled code), the C++ runtime with threads and
# exceptions, and OpenGL. Its bundled minizip, Lua (eris), libmd and tinygettext are built with it;
# translations are its .po files, read by tinygettext at run time (no gettext).
#
# OpenGL: Widelands asks for OpenGL 2.1 and loads it by GLEW (or glbinding, optionally); it has no
# OpenGL ES build. Its use of GL is ES 2's in all but a few calls, and its shaders are GLSL 1.20 that
# is GLSL ES 1.00 but for the #version line. So there is no loader: glcompat/GL/glew.h stands for
# GLEW's header (OpenGL ES 3's header plus what is missing) and glcompat.c for its library, over
# OSSys's OpenGL ES (libGLESv2 and libEGL, on WebGL 2: toolchains/ports/gles). CMake is given it as
# GLEW and the ES library as OpenGL.
#
# The build is Widelands' CMake and ninja (the build machine's), as a cross build with a toolchain
# file naming ossys-cc and ossys-c++, as OpenTTD's. Release, at -O2 (Widelands' -O3 makes a larger
# program). No tests, website tools or codecheck.
#
# setjmp and longjmp: built with -ossys-sjlj (WebAssembly's exceptions, no Asyncify), as LinCity-NG is.
# Widelands does real work inside catch blocks (emergency_save's message boxes, a Lua binding's
# report_error, menus' error boxes), and with Asyncify a setjmp or longjmp there ends the program with
# status 134 (Asyncify's limit): opening a font (FreeType's cmap validation), a Lua pcall
# or error (eris), writing a PNG (libpng). It never forks: SDL_OpenURL, the one fork in the link, is
# openurl.c's (xdg-open by posix_spawnp), put into a copy of libSDL2.a in place of SDL's. libpng and
# FreeType are the threaded sjlj flavours (toolchains/ports/sjlj-libs, before the ordinary libraries);
# eris is told setjmp and longjmp for its LUA_USE_POSIX _setjmp and _longjmp, which the option does not
# lower.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
here="$(port widelands)"
# (WIDELANDS_NO_DEPS=1 leaves the libraries as they are, while another build is changing them.)
if [ -z "${WIDELANDS_NO_DEPS:-}" ]; then
  "$(port sdl2-libs)/build.sh"
  OSSYS_PORT_THREADS=1 "$(port libcxx)/build.sh"
  "$(port gles)/build.sh"
  "$(port icu)/build.sh"
  "$(port sjlj-libs)/build.sh"
fi

export OSSYS_CC_THREADS=1 OSSYS_CXX_EXCEPTIONS=1
dev="$ports/dev-threads" sjlj="$ports/dev-threads-sjlj" version=1.3.1
stage="$out/apps/Games/!Widelands"
jobs="${WIDELANDS_JOBS:-4}"
# OpenGL ES: the GL port's libraries (WIDELANDS_GL_PREFIX names another prefix that has them).
gl="${WIDELANDS_GL_PREFIX:-$dev}"
gl_libs=("$gl/lib/libGLESv2.a" "$gl/lib/libEGL.a")
up_to_date widelands "$repo/.cache/sysroot-threads/.built-from" "$here"/glcompat/GL/glew.h "$here"/glcompat/glcompat.c "$(port common)/logto.c" \
  "$here"/packfs/pack_filesystem.{h,cc} "$here"/packfs/hooks.py "$here"/pack.py "$here"/openurl.c \
  "$repo/toolchains/musl/dl/sjlj.c" "$repo/toolchains/musl/dl/sjlj-cleanups.ts" "$sjlj"/lib/lib{png16,freetype}.a \
  "$dev"/lib/lib{SDL2,SDL2_image,SDL2_mixer,SDL2_ttf,png16,z,icuuc,icudata}.a $(ls "${gl_libs[@]}" 2>/dev/null) \
  && [ -f "$stage/widelands" ] && exit 0
command -v cmake >/dev/null && command -v ninja >/dev/null || { echo "port: widelands: needs cmake and ninja (scripts/setup-dev.sh installs them)" >&2; exit 1; }
[ -f "$gl/include/GLES3/gl3.h" ] || { echo "port: widelands: needs OpenGL ES 3's headers in $gl/include (toolchains/ports/gles)" >&2; exit 1; }

# --- The sources. ---
src="$ports/widelands-$version"
url="https://github.com/widelands/widelands/archive/refs/tags/v$version.tar.gz" sha=e6f3e8f4fcafd367962dbacde80e26fc63afad38cfe26fadba9c92d4a01bd687
file="$ports/widelands-$version.tar.gz"
if [ -z "${WIDELANDS_KEEP_SOURCE:-}" ] || [ ! -f "$src/CMakeLists.txt" ]; then
  [ -f "$file" ] || curl -fsSL -o "$file" "$url"
  echo "$sha  $file" | sha256sum -c - >/dev/null
  rm -rf "$src" && mkdir -p "$src"
  tar -xzf "$file" -C "$src" --strip-components=1
  # -O2, not -O3 (a smaller program; the game's speed is in drawing, which is GL's).
  sed -i 's|^    set(WL_OPTIMIZE_FLAGS "-O3")$|    set(WL_OPTIMIZE_FLAGS "-O2")|' "$src/CMakeLists.txt"
  grep -q 'set(WL_OPTIMIZE_FLAGS "-O2")$' "$src/CMakeLists.txt" || { echo "port: widelands: CMakeLists.txt has changed" >&2; exit 1; }
  # The context asked of SDL is OpenGL ES 3.0, not OpenGL 2.1 (the only kind OSSys has: SDL refuses desktop GL).
  sed -i 's|^\tSDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, 2);$|\tSDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK, SDL_GL_CONTEXT_PROFILE_ES);\n\tSDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, 3);|; s|^\tSDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, 1);$|\tSDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, 0);|' \
    "$src/src/graphic/gl/initialize.cc"
  grep -q 'SDL_GL_CONTEXT_PROFILE_ES);$' "$src/src/graphic/gl/initialize.cc" || { echo "port: widelands: graphic/gl/initialize.cc has changed" >&2; exit 1; }
  # Its home and settings directories (~/.local/share/widelands, ~/.config/widelands) are made with the
  # directories above them: Widelands makes only the last part, and /home starts empty on OSSys.
  sed -i '1i #include <filesystem>' "$src/src/wlapplication.cc" "$src/src/wlapplication_options.cc"
  sed -i 's|^\t\t\thome->ensure_directory_exists(".");$|\t\t\t{ std::error_code made; std::filesystem::create_directories(homedir_, made); }\n&|' "$src/src/wlapplication.cc"
  sed -i 's|^\tconfig_dir->ensure_directory_exists(".");$|\t{ std::error_code made; std::filesystem::create_directories(userconfigdir, made); }\n&|' "$src/src/wlapplication_options.cc"
  [ "$(grep -c 'create_directories' "$src/src/wlapplication.cc" "$src/src/wlapplication_options.cc" | grep -c ':1$')" = 2 ] || { echo "port: widelands: wlapplication*.cc have changed" >&2; exit 1; }
  # Lua's errors (eris, LUA_USE_POSIX) by setjmp and longjmp, which -ossys-sjlj lowers, not _setjmp and _longjmp
  # (its comments still name those: the check looks for calls).
  sed -i 's|^#define LUAI_THROW(L,c)\t\t_longjmp((c)->b, 1)$|#define LUAI_THROW(L,c)\t\tlongjmp((c)->b, 1)|; s|^#define LUAI_TRY(L,c,a)\t\tif (_setjmp((c)->b) == 0) { a }$|#define LUAI_TRY(L,c,a)\t\tif (setjmp((c)->b) == 0) { a }|' \
    "$src/src/third_party/eris/ldo.c"
  ! grep -q '_setjmp(\|_longjmp(' "$src/src/third_party/eris/ldo.c" || { echo "port: widelands: third_party/eris/ldo.c has changed" >&2; exit 1; }
  # The data packed (pack.py, below) and read by packfs/pack_filesystem.cc, added to its sources here.
  python3 -I "$here/packfs/hooks.py" "$src"
fi
asio="$ports/asio-1.28.0"
if [ ! -f "$asio/include/asio.hpp" ]; then
  afile="$ports/asio-1.28.0.tar.bz2"
  [ -f "$afile" ] || curl -fsSL -o "$afile" "https://downloads.sourceforge.net/project/asio/asio/1.28.0%20%28Stable%29/asio-1.28.0.tar.bz2"
  echo "d0ddc2361abd2f4c823e970aaf8e28b4b31ab21b1a68af16b114fc093661e232  $afile" | sha256sum -c - >/dev/null
  # (No bzip2 program is assumed: Python's tarfile unpacks it, 'data' filter.)
  rm -rf "$asio" && mkdir -p "$asio"
  python3 -I -c "
import sys, tarfile
t = tarfile.open(sys.argv[1])
ms = [m for m in t.getmembers() if '/' in m.name]
for m in ms: m.name = m.name.split('/', 1)[1]
t.extractall(sys.argv[2], members=ms, filter='data')" "$afile" "$asio"
fi

build="$ports/widelands-build"
mkdir -p "$build/glcompat"
# --- GLEW's stand-in, and the log's. ---
"$CC" -pthread -O2 -Wall -Werror -I"$gl/include" -c "$here/glcompat/glcompat.c" -o "$build/glcompat/glcompat.o"
rm -f "$build/glcompat/libGLEW.a" && "$AR" rcs "$build/glcompat/libGLEW.a" "$build/glcompat/glcompat.o"
"$CC" -pthread -O2 -Wall -Werror -c "$(port common)/logto.c" -o "$build/logto.o"
# SDL with openurl.c's SDL_SYS_OpenURL in place of its own (SDL_sysurl.o, which forks): a copy of libSDL2.a, as CMake
# names SDL's library before any other given it, so an object of ours after it would come too late.
"$CC" -pthread -ossys-sjlj -O2 -Wall -Werror -I"$dev/include/SDL2" -c "$here/openurl.c" -o "$build/openurl.o"
mkdir -p "$build/sdl" && rm -f "$build/sdl/libSDL2.a" && cp "$dev/lib/libSDL2.a" "$build/sdl/libSDL2.a"
"$AR" d "$build/sdl/libSDL2.a" SDL_sysurl.o && "$AR" rs "$build/sdl/libSDL2.a" "$build/openurl.o"
# (Widelands links libatomic when the compiler is clang on Linux; WebAssembly's atomics need none: an empty one.)
mkdir -p "$build/compat/lib" && rm -f "$build/compat/lib/libatomic.a" && "$AR" rcs "$build/compat/lib/libatomic.a"

# --- The game, by CMake and ninja. ---
# (Every C++ file is given <cstdlib>, <iterator> and <exception>, which other standard headers bring in with
# libstdc++ but not with libc++; and Asio's headers, which Widelands looks for but does not add.
# Asio reads <linux/version.h> to choose epoll and eventfd, which OSSys's C library has not got: it is
# given one, and told to use neither (OSSys refuses epoll), so its reactor is select's.)
mkdir -p "$build/compat/linux"
[ -f "$build/compat/linux/version.h" ] || printf '#define LINUX_VERSION_CODE 0x60000\n#define KERNEL_VERSION(a, b, c) (((a) << 16) + ((b) << 8) + (c))\n' > "$build/compat/linux/version.h"
cat > "$build/ossys.cmake" <<EOF
# Written by components/ossys-games/ports/widelands/build.sh: OSSys as CMake's target.
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR wasm32)
set(CMAKE_C_COMPILER "$CC")
set(CMAKE_CXX_COMPILER "$repo/toolchains/musl/ossys-c++")
set(CMAKE_AR "$AR")
set(CMAKE_RANLIB "$RANLIB")
set(CMAKE_FIND_ROOT_PATH "$dev;$gl;$build/glcompat;$asio")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF
# The libraries SDL's satellites and the GL port need, after every target's own (static libraries,
# so in order): logto.o is linked whole (its constructor), SDL is the copy above, libGLEW.a before the ES libraries.
extra="$build/logto.o -lSDL2_ttf -lSDL2_mixer -lSDL2_image -lfreetype -lvorbisfile -lvorbis -logg -lpng16 -lz $build/sdl/libSDL2.a $build/glcompat/libGLEW.a ${gl_libs[*]} -licuuc -licudata -lm"
if [ ! -f "$build/build.ninja" ] || [ "$here/build.sh" -nt "$build/build.ninja" ]; then
  rm -f "$build/CMakeCache.txt"
  quietly "$build/configure.log" cmake -S "$src" -B "$build" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$build/ossys.cmake" -DCMAKE_BUILD_TYPE=Release -DCMAKE_SKIP_RPATH=ON \
    -DCCACHE_PROGRAM=CCACHE_PROGRAM-NOTFOUND -DPython3_EXECUTABLE="$(command -v python3)" \
    -DCMAKE_C_FLAGS="-pthread -ossys-sjlj -w" -DCMAKE_CXX_FLAGS="-pthread -fexceptions -ossys-sjlj -include cstdlib -include iterator -include exception -isystem $asio/include -isystem $build/compat -DASIO_DISABLE_EPOLL -DASIO_DISABLE_EVENTFD -w" \
    -DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG" -DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG" \
    -DCMAKE_EXE_LINKER_FLAGS="-pthread -fexceptions -ossys-sjlj -Wl,--strip-all -L$sjlj/lib -L$dev/lib -L$build/compat/lib" -DCMAKE_CXX_STANDARD_LIBRARIES="$extra" \
    -DOPTION_BUILD_TESTS=OFF -DOPTION_BUILD_WEBSITE_TOOLS=OFF -DOPTION_BUILD_CODECHECK=OFF -DOPTION_ASAN=OFF -DUSE_XDG=ON \
    -DWL_VERSION="$version" -DWL_INSTALL_BASEDIR=. -DWL_INSTALL_DATADIR=./data -Dasio_location="$asio/include" \
    -DOpenGL_GL_PREFERENCE=LEGACY -DOPENGL_INCLUDE_DIR="$gl/include" -DOPENGL_gl_LIBRARY="${gl_libs[0]}" \
    -DGLEW_INCLUDE_DIR="$here/glcompat" -DGLEW_USE_STATIC_LIBS=ON -DGLEW_STATIC_LIBRARY_RELEASE="$build/glcompat/libGLEW.a" \
    -DICU_ROOT="$dev" -DZLIB_ROOT="$dev" -DPNG_PNG_INCLUDE_DIR="$sjlj/include" -DPNG_LIBRARY="$sjlj/lib/libpng16.a" \
    -DSDL2_INCLUDE_DIR="$dev/include/SDL2" -DSDL2_LIBRARY="$build/sdl/libSDL2.a"
fi
# (Linked afresh each time: ninja does not know the libraries given by -l.)
rm -f "$build/src/widelands"
if [ ! -f "${gl_libs[0]}" ]; then
  # Without the GL port's libraries, everything but the program: the link is what is left.
  nice ninja -C "$build" -j"$jobs" -k 0 widelands_ball_of_mud > "$build/build.log" 2>&1 || { tail -40 "$build/build.log" >&2; echo "port: widelands: failed; full log in $build/build.log" >&2; exit 1; }
  echo "port: widelands: compiled; the link waits for OpenGL ES (${gl_libs[0]})" >&2
  exit 1
fi
quietly "$build/build.log" nice ninja -C "$build" -j"$jobs" widelands

# --- Stage the program and its data as the image has them. ---
rm -rf "$stage" && mkdir -p "$stage/doc"
install -m 755 "$build/src/widelands" "$stage/widelands"
mkdir -p "$stage/data"
# The data (614 MB in 22,423 files) packed into a few zip files and their index in data/.packs, so that
# the image's manifest, which every boot reads, has tens of entries for it, not thousands: pack.py says
# how. The music and any file over 4 MiB stay files (hard links to the unpacked source where they can).
python3 -I "$here/pack.py" "$src/data" "$stage/data" ai campaigns i18n images maps music scripting shaders sound templates tribes txts world
cp "$src/data/datadirversion" "$stage/data/" 2>/dev/null || true
install -m 644 "$build/VERSION" "$stage/VERSION" 2>/dev/null || echo "$version" > "$stage/VERSION"
install -m 644 -t "$stage/doc" "$src/COPYING" "$src/CREDITS" "$src/ChangeLog" "$src/README.md"
# A note of the source (the GPL asks it of whoever distributes the game): the release, what OSSys changed and what is
# linked in, with this recipe and its files copied beside it, the changes against the release as a patch (patch -p1
# in its directory), the libraries' licences in libraries/, and the data's own licence files (the fonts' and the
# music's are packed with the data, so they are here as plain files too).
doc="$stage/doc"
mkdir -p "$doc/ossys/packfs" "$doc/ossys/glcompat/GL" "$doc/libraries" "$doc/data"
install -m 644 -t "$doc/ossys" "$here/build.sh" "$here/pack.py" "$here/openurl.c"
install -m 644 -t "$doc/ossys/packfs" "$here"/packfs/{pack_filesystem.h,pack_filesystem.cc,hooks.py}
install -m 644 "$here/glcompat/glcompat.c" "$doc/ossys/glcompat/"
install -m 644 "$here/glcompat/GL/glew.h" "$doc/ossys/glcompat/GL/"
orig="$(mktemp)"
for f in CMakeLists.txt src/graphic/gl/initialize.cc src/wlapplication.cc src/wlapplication_options.cc src/third_party/eris/ldo.c \
  src/io/filesystem/CMakeLists.txt src/io/filesystem/layered_filesystem.cc src/base/i18n.cc src/ui_fsmenu/options.cc; do
  tar -xzOf "$file" "widelands-$version/$f" > "$orig"
  diff -u --label "a/$f" --label "b/$f" "$orig" "$src/$f" || [ $? = 1 ]
done > "$doc/ossys/changes.diff"
for f in src/io/filesystem/pack_filesystem.h src/io/filesystem/pack_filesystem.cc; do
  diff -u --label /dev/null --label "b/$f" /dev/null "$src/$f" || [ $? = 1 ]
done >> "$doc/ossys/changes.diff"
rm -f "$orig"
[ "$(grep -c '^+++ ' "$doc/ossys/changes.diff")" = 11 ]
for d in Culmus DejaVu MicroHei Nakula Widelands amiri; do
  mkdir -p "$doc/data/fonts/$d"
  (cd "$src/data/i18n/fonts/$d" && install -m 644 -t "$doc/data/fonts/$d" $(ls | grep -E '^(LICEN|COPYING|OFL\.txt|README|FONTLOG)'))
done
install -m 644 "$src/data/music/LICENSE.txt" "$doc/data/music.LICENSE.txt"
install -m 644 "$src/data/images/wui/menus/CREDITS.txt" "$doc/data/images-wui-menus.CREDITS.txt"
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot-threads/.built-from")"
lib="$doc/libraries"
tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$lib/musl.COPYRIGHT"
# (The versions linked are read from the libraries' headers and pkg-config files; their sources are unpacked beside
# this one.)
pc_version() { sed -n 's/^Version: *//p' "$dev/lib/pkgconfig/$1.pc"; }
version_of() { sed -n "s/^#define $2 *\"\(.*\)\".*/\1/p" "$1"; }
sdl_version="$(pc_version sdl2)" image_version="$(pc_version SDL2_image)" ttf_version="$(pc_version SDL2_ttf)"
mixer_version="$(pc_version SDL2_mixer)" vorbis_version="$(pc_version vorbis)" ogg_version="$(pc_version ogg)"
ft_version="$(sed -n 's/^#define FREETYPE_\(MAJOR\|MINOR\|PATCH\) *\([0-9]*\).*/\2/p' "$sjlj/include/freetype2/freetype/freetype.h" | paste -sd.)"
png_version="$(version_of "$sjlj/include/png.h" PNG_LIBPNG_VER_STRING)"
zlib_version="$(version_of "$dev/include/zlib.h" ZLIB_VERSION)"
icu_version="$(version_of "$dev/include/unicode/uvernum.h" U_ICU_VERSION)"
llvm_version="$(sed -n 's/^version=//p' "$(port libcxx)/build.sh")"
install -m 644 "$ports/SDL2-$sdl_version/LICENSE.txt" "$lib/SDL2.LICENSE.txt"
install -m 644 "$ports/SDL2_image-$image_version/LICENSE.txt" "$lib/SDL2_image.LICENSE.txt"
install -m 644 "$ports/SDL2_ttf-$ttf_version/LICENSE.txt" "$lib/SDL2_ttf.LICENSE.txt"
install -m 644 "$ports/SDL2_mixer-$mixer_version/LICENSE.txt" "$lib/SDL2_mixer.LICENSE.txt"
install -m 644 "$ports/libvorbis-$vorbis_version/COPYING" "$lib/libvorbis.COPYING"
install -m 644 "$ports/libogg-$ogg_version/COPYING" "$lib/libogg.COPYING"
install -m 644 "$ports/libpng-$png_version/LICENSE" "$lib/libpng.LICENSE"
install -m 644 "$ports/zlib-$zlib_version/LICENSE" "$lib/zlib.LICENSE"
install -m 644 "$ports/icu4c-$icu_version-sources/LICENSE" "$lib/icu.LICENSE"
install -m 644 "$asio/LICENSE_1_0.txt" "$lib/asio.LICENSE_1_0.txt"
cat > "$doc/SOURCE" <<EOT
Widelands $version, as built for OSSys: the program /apps/Games/!Widelands/widelands and its data (data/: the
release's data directories, unchanged, packed by ossys/pack.py into a few zip files, data/.packs, with an index; the
music and any file over 4 MiB stay plain files).

Widelands is free software under the GNU General Public License, version 2 or (at your option) any later version
(COPYING, here; the sources say which version; data/txts/LICENSE.lua is the game's own page on it). Its data is
under the same licence unless its folder says otherwise (README.md, here): some music is under Creative Commons
Attribution-ShareAlike 3.0 (data/music.LICENSE.txt, here), and data/images-wui-menus.CREDITS.txt, here, credits the
Lua logo. Its fonts are under their own licences, which are here under data/fonts/: Culmus's Taamey Frank (GNU GPL
version 2, with a font exception), DejaVu (the Bitstream Vera licence, DejaVu's changes in the public domain),
WenQuanYi Micro Hei (Apache-2.0 or GNU GPL version 3), Nakula (GNU GPL version 2), Widelands' own font and Amiri
(SIL Open Font License 1.1). CREDITS, here, names the projects it draws on. Libraries in the release, built with it:
eris (Lua; MIT), minizip and tinygettext (the zlib licence) and libmd (BSD and ISC licences, parts in the public
domain), each with its licence in src/third_party. OSSys's changes and additions to Widelands are under the GPL,
version 2 or later.

  The release:  $url
                SHA-256 $sha
                (GitHub's archive of the repository's tag)

OSSys changed nine of the release's files and added two; ossys/changes.diff holds every change (patch -p1 in the
release's directory applies it), and ossys/build.sh (OSSys's components/ossys-games/ports/widelands/build.sh, copied here) and
ossys/packfs/hooks.py make them, with the reasons:
- CMakeLists.txt: -O2 in place of -O3, for a smaller program.
- src/graphic/gl/initialize.cc: the context asked of SDL is OpenGL ES 3.0, not OpenGL 2.1, the only kind OSSys has.
- src/wlapplication.cc and src/wlapplication_options.cc: the home and settings directories are made with the
  directories above them (/home starts empty on OSSys).
- src/third_party/eris/ldo.c: Lua's errors use setjmp and longjmp rather than _setjmp and _longjmp, which OSSys's
  compiler lowers to WebAssembly exceptions.
- src/io/filesystem/pack_filesystem.h and pack_filesystem.cc (new, ossys/packfs): a read-only filesystem over the
  packed data, added to src/io/filesystem/CMakeLists.txt, and used by src/wlapplication.cc (a layer over the data
  directory when the packs are there), src/io/filesystem/layered_filesystem.cc (a map's directory may come from a
  layer that cannot be written), src/base/i18n.cc (tinygettext reads the translations through the game's
  filesystem) and src/ui_fsmenu/options.cc (the list of languages likewise).
Files of OSSys's own are built into the program with it, under GPL-2.0-or-later but for the last, which is BSD-3-Clause: ossys/openurl.c (SDL_OpenURL's
system half, starting xdg-open by posix_spawnp rather than fork: it replaces SDL_sysurl.o in a copy of SDL's
library made for this program), ossys/glcompat (a stand-in for GLEW over OpenGL ES), and OSSys's log redirection
(OSSys's toolchains/ports/common/logto.c). ossys/build.sh gives the configuration: Widelands' CMake and ninja, as a
cross build with a toolchain file it writes, without tests or website tools.

Built with it, from its release (unchanged): Asio 1.28.0, header only (the Boost Software Licence 1.0:
libraries/asio.LICENSE_1_0.txt).
    https://downloads.sourceforge.net/project/asio/asio/1.28.0%20%28Stable%29/asio-1.28.0.tar.bz2
    SHA-256 d0ddc2361abd2f4c823e970aaf8e28b4b31ab21b1a68af16b114fc093661e232

Compiled for WebAssembly by OSSys's ossys-cc and ossys-c++ (clang and wasm-ld of wasi-sdk 34.0, with threads and C++
exceptions; -ossys-sjlj, so setjmp and longjmp are WebAssembly exceptions; then a Binaryen pass that checks for
signals in its loops), and statically linked with, each built by its recipe in OSSys's toolchains/ports:
  SDL $sdl_version with OSSys's video driver (the zlib licence: libraries/SDL2.LICENSE.txt), its SDL_sysurl.o
    replaced as above;
  SDL_image $image_version, with stb_image (public domain) for PNG and JPEG (the zlib licence:
    libraries/SDL2_image.LICENSE.txt);
  SDL_ttf $ttf_version (the zlib licence: libraries/SDL2_ttf.LICENSE.txt);
  SDL_mixer $mixer_version with its own dr_flac and minimp3 (the zlib licence: libraries/SDL2_mixer.LICENSE.txt;
    dr_flac public domain or MIT-0, minimp3 public domain, as their files say);
  libvorbis $vorbis_version and libogg $ogg_version (BSD-3-Clause: libraries/libvorbis.COPYING, libraries/libogg.COPYING);
  FreeType $ft_version, built with -ossys-sjlj (the FreeType licence OR GNU GPL version 2 or later: used here under the
    GPL);
  libpng $png_version, built with -ossys-sjlj (the libpng licence: libraries/libpng.LICENSE);
  zlib $zlib_version (Zlib: libraries/zlib.LICENSE);
  ICU $icu_version, its common library and a filtered build of its data (the Unicode Licence v3, with the notices of
    what ICU carries: libraries/icu.LICENSE);
  OSSys's OpenGL ES 3.0 and EGL 1.5 libraries over WebGL 2 (BSD-3-Clause), with Khronos's headers (MIT and
    Apache-2.0);
  libc++, libc++abi and libunwind of LLVM $llvm_version (Apache-2.0 WITH LLVM-exception);
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT), and OSSys's
    setjmp runtime (BSD-3-Clause);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception).
EOT
install -D -m 644 "$src/data/images/logos/wl-ico-128.png" "$stage/!Sprites/!widelands.png"
mark_built widelands
echo "port: widelands $version -> $stage: program $(( $(stat -c %s "$stage/widelands") / 1024 )) KiB, data $(du -sk "$stage/data" | cut -f1) KiB in $(find "$stage/data" -type f | wc -l) files, $(find "$stage" -type f | wc -l) in all"
