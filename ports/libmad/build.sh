#!/usr/bin/env bash
# libmad 0.15.1b, the MPEG audio decoder (layers I, II and III: MP3) by Underbit Technologies, as a static library for
# ScummVM, which plays a game's MP3 sound and music with it and nothing else. Unpatched. Licence: GPL-2.0-or-later
# (COPYING, COPYRIGHT), which is why its recipe is in this component and not in the base (ADR 0072).
#
# Threads only, as ScummVM is: built with ossys-cc -pthread into .cache/ports/dev-threads. Its configure of 2004 is not
# run (it knows no wasm32, and asks the compiler for options clang does not have): the eleven C files are compiled
# here with what its config.h would say for this target, the fixed-point arithmetic being its portable 64-bit form
# (FPM_64BIT: a product in a long long, which WebAssembly has), and mad.h is put together from the release's own
# headers as its Makefile does. Nothing of it goes in the image but in ScummVM. No recipe list names it: ScummVM's
# recipe runs it.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
export OSSYS_CC_THREADS=1
dev="$ports/dev-threads" version=0.15.1b
up_to_date libmad "$repo/.cache/sysroot-threads/.built-from" && [ -f "$dev/lib/libmad.a" ] && exit 0

src="$(fetch "https://downloads.sourceforge.net/mad/libmad-$version.tar.gz" bbfac3ed6bfbc2823d3775ebb931087371e142bb0e9bb1bee51a76a6e0078690)"
cd "$src"
defs=(-DFPM_64BIT -DSIZEOF_INT=4 -DSIZEOF_LONG=4 -DSIZEOF_LONG_LONG=8 -DHAVE_ASSERT_H -DHAVE_LIMITS_H -DHAVE_ERRNO_H -DHAVE_UNISTD_H -DHAVE_FCNTL_H -DHAVE_SYS_TYPES_H -DNDEBUG)
objs=()
for f in version fixed bit timer stream frame synth decoder layer12 layer3 huffman; do
  "$CC" -pthread -O2 -w "${defs[@]}" -I. -c "$f.c" -o "$f.o"
  objs+=("$f.o")
done
rm -f libmad.a && "$AR" rcs libmad.a "${objs[@]}"
# mad.h, as the release's Makefile.am makes it: its COPYRIGHT as a comment, what the build chose, then the headers.
{
  sed -e '1s|.*|/*|' -e '1b' -e '$s|.*| */|' -e '$b' -e 's/^.*/ *&/' COPYRIGHT; echo
  echo "# ifdef __cplusplus"; echo 'extern "C" {'; echo "# endif"; echo
  echo "# define FPM_64BIT"; echo
  echo "# define SIZEOF_INT 4"; echo "# define SIZEOF_LONG 4"; echo "# define SIZEOF_LONG_LONG 8"; echo
  for header in version.h fixed.h bit.h timer.h stream.h frame.h synth.h decoder.h; do echo; sed -n -f mad.h.sed "$header"; done; echo
  echo "# ifdef __cplusplus"; echo '}'; echo "# endif"
} > mad.h
install -D -m 644 libmad.a "$dev/lib/libmad.a"
install -D -m 644 mad.h "$dev/include/mad.h"
mark_built libmad
echo "port: libmad $version (threads) -> $(( $(stat -c %s "$dev/lib/libmad.a") / 1024 )) KiB"
