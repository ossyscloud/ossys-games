#!/usr/bin/env bash
# Freedoom 0.13.0 (January 2024), the free game data for Doom engines: Phase 1 (freedoom1.wad) and
# Phase 2 (freedoom2.wad), staged under .cache/ports/freedoom-data (not in the image's tree itself), which the
# chocolate-doom recipe copies into /apps/Games/!Doom.
#
# Licence: modified BSD (COPYING.txt, shipped with the WADs; CREDITS.txt and CREDITS-MUSIC.txt
# too: the music has its own credits). The WADs are data, read by the engine; nothing of them is
# linked into any program.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
stage="$ports/freedoom-data" version=0.13.0
up_to_date freedoom && [ -f "$stage/freedoom1.wad" ] && exit 0
file="$ports/freedoom-$version.zip"
[ -f "$file" ] || curl -fsSL -o "$file" "https://github.com/freedoom/freedoom/releases/download/v$version/freedoom-$version.zip"
echo "3f9b264f3e3ce503b4fb7f6bdcb1f419d93c7b546f4df3e874dd878db9688f59  $file" | sha256sum -c - >/dev/null
rm -rf "$stage" && mkdir -p "$stage/doc"
python3 -I -c "
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1]); to = sys.argv[2]
for name, dest in [('freedoom1.wad', ''), ('freedoom2.wad', ''), ('COPYING.txt', 'doc/Freedoom-'), ('CREDITS.txt', 'doc/Freedoom-'), ('CREDITS-MUSIC.txt', 'doc/Freedoom-')]:
    open(to + '/' + dest + name, 'wb').write(z.read('freedoom-' + sys.argv[3] + '/' + name))" "$file" "$stage" "$version"
mark_built freedoom
echo "port: freedoom $version -> $stage: $(( $(du -sk "$stage" | cut -f1) )) KiB"
