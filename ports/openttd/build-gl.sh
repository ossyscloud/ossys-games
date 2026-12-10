#!/usr/bin/env bash
# OpenTTD with its OpenGL video driver (sdl-opengl), for measuring against the shipped one (build.sh, software
# drawing through SDL): .cache/ports/openttd-gl-build/openttd. Not in `pnpm ports`, nothing in the image; the shipped
# program is unchanged. Run it with `-v sdl-opengl` (the data comes from /apps/Games/!OpenTTD, its GLOBAL_DIR).
#
# OpenTTD's driver wants desktop OpenGL 3.x (it takes GLSL 1.50 shaders at 3.0 and up with glBindFragDataLocation)
# and loads every function through SDL_GL_GetProcAddress. OSSys has OpenGL ES 3.0 (toolchains/ports/gles), so:
#   - the source is a copy (openttd-gl-src), in which the driver asks SDL for an ES 3.0 context instead of a core
#     profile and loads its functions through ossysgl_GetProcAddress (toolchains/ports/libgl, in the base), which translates what
#     differs (shaders to GLSL ES 3.00, 1D textures, BGRA uploads, pixel-unpack buffers in the program's memory);
#   - CMake is given libgl's <GL/gl.h> as OpenGL (on Unix OpenTTD links no GL library itself: SDL loads it), and the
#     program is linked with libossysgl.a and the ES libraries.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
"$(port openttd)/build.sh"
"$(port libgl)/build.sh"

export OSSYS_CC_THREADS=1 OSSYS_CXX_EXCEPTIONS=1
dev="$ports/dev-threads" libgl="$ports/libgl"
jobs="${OPENTTD_JOBS:-4}"
src="$ports/openttd-gl-src" build="$ports/openttd-gl-build" tools="$ports/openttd-tools"

rm -rf "$src" && cp -a "$ports/openttd-15.3" "$src"
v="$src/src/video/sdl2_opengl_v.cpp"
sed -i 's|^#include "opengl.h"$|&\n#include <GL/ossysgl.h>|; s|SDL_GL_GetProcAddress(proc)|ossysgl_GetProcAddress(proc)|' "$v"
sed -i 's|^\tSDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK, SDL_GL_CONTEXT_PROFILE_CORE);$|\tSDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK, SDL_GL_CONTEXT_PROFILE_ES);\n\tSDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, 3);\n\tSDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, 0);|' "$v"
grep -q 'ossysgl_GetProcAddress(proc)' "$v" && grep -q 'SDL_GL_CONTEXT_PROFILE_ES' "$v" || { echo "port: openttd-gl: sdl2_opengl_v.cpp has changed" >&2; exit 1; }

mkdir -p "$build"
sed "s|^set(CMAKE_FIND_ROOT_PATH .*|set(CMAKE_FIND_ROOT_PATH \"$dev;$libgl\")|" "$ports/openttd-build/ossys.cmake" > "$build/ossys.cmake"
no=()
for pkg in LZO CURL unofficial-breakpad Allegro Fontconfig Harfbuzz ICU OpusFile Doxygen Grfcodec SSE; do
  no+=(-DCMAKE_DISABLE_FIND_PACKAGE_"$pkg"=ON)
done
rm -f "$build/CMakeCache.txt"
quietly "$build/configure.log" cmake -S "$src" -B "$build" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$build/ossys.cmake" -DCMAKE_BUILD_TYPE=Release -DCMAKE_SKIP_RPATH=ON -DHOST_BINARY_DIR="$tools" \
  -DCMAKE_CXX_FLAGS="-pthread -fexceptions -include cstdlib -w -I$libgl/include -I$dev/include" -DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG" \
  -DCMAKE_EXE_LINKER_FLAGS="-pthread -fexceptions -Wl,--strip-all" \
  -DCMAKE_CXX_STANDARD_LIBRARIES="$libgl/lib/libossysgl.a -lGLESv2 -lEGL -lpng16 -lz -lm" \
  -DOpenGL_GL_PREFERENCE=LEGACY -DOPENGL_INCLUDE_DIR="$libgl/include" -DOPENGL_gl_LIBRARY="$libgl/lib/libossysgl.a" \
  -DOPENGL_opengl_LIBRARY="$libgl/lib/libossysgl.a" \
  -DFluidsynth_INCLUDE_DIR="$dev/include" -DFluidsynth_LIBRARY="$dev/lib/libfluidsynth.a" -DGLOBAL_DIR="/apps/Games/!OpenTTD" \
  -DPERSONAL_DIR=".openttd" -DOPTION_INSTALL_FHS=OFF "${no[@]}"
grep -q 'video/sdl2_opengl_v.cpp' "$build/build.ninja" || { echo "port: openttd-gl: CMake did not take OpenGL (see $build/configure.log)" >&2; exit 1; }
rm -f "$build/openttd"
quietly "$build/build.log" nice ninja -C "$build" -j"$jobs" openttd
echo "port: openttd-gl -> $build/openttd, $(( $(stat -c %s "$build/openttd") / 1024 )) KiB"
