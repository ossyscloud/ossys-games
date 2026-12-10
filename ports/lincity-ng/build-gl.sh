#!/usr/bin/env bash
# LinCity-NG linked against SDL with its OpenGL ES 2 renderer (toolchains/ports/sdl2/build-gles-render.sh), for
# measuring against the software renderer: .cache/ports/lincity-gl/lincity-ng. Not in `pnpm ports`, nothing in the
# image; the shipped program (build.sh) is unchanged. The game draws through SDL's 2D renderer, so the one program
# draws either way: SDL_RENDER_DRIVER=opengles2 (the default with this SDL) or SDL_RENDER_DRIVER=software. Its data is
# the shipped application's (/apps/Games/!LinCity/data, compiled in).
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
"$(port lincity-ng)/build.sh"
"$(port sdl2)/build-gles-render.sh"
export OSSYS_CC_THREADS=1 OSSYS_CXX_EXCEPTIONS=1
CXX="$repo/toolchains/musl/ossys-c++"
dev="$ports/dev-threads" sjlj="$ports/dev-threads-sjlj" gl="$ports/sdl2-gles-render"
build="$ports/lincity-ng-2.14.2/ossys-build" out="$ports/lincity-gl"
mkdir -p "$out"
objects=$(sed -n 's/^all: //p' "$build/lincity.mk")
# (The same link as build.sh's, with this SDL first and the ES libraries after it. SDL refers to EGL weakly, so that a
# program without GL still links, and a weak reference takes nothing from an archive: -u makes the link take it.)
# shellcheck disable=SC2086
quietly "$out/link.log" nice "$CXX" -pthread -fexceptions -ossys-sjlj -std=c++17 -O2 -w -DNDEBUG -Wl,--strip-all -o "$out/lincity-ng" \
  $objects "$build/libxml++.a" -L"$gl/lib" -L"$sjlj/lib" -L"$dev/lib" \
  -lSDL2_mixer -lvorbisfile -lvorbis -logg -lSDL2_image -lSDL2_ttf -lfreetype -lpng16 -lz -lxml2 -lSDL2 -Wl,-u,eglGetDisplay -lGLESv2 -lEGL -lm
echo "port: lincity-gl -> $out/lincity-ng, $(( $(stat -c %s "$out/lincity-ng") / 1024 )) KiB"
