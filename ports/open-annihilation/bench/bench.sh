#!/bin/sh
# How fast Open Annihilation is on this computer: a staged battle of about 550 units, 20 seconds of it measured, once
# by each of the renderers named (off is Software, basic Hardware 2D), in a window of 1024 by 768. It needs the game
# data in ~/OpenAnnihilation, and leaves the player's own settings and saved games alone. Keep the window in sight and
# the computer otherwise quiet; it takes about a minute for each.
#
#   sh '/apps/Games/!OpenAnnihilation/bench/bench.sh' [off] [basic]
#
# Another view file and its map: BENCH=<file.bench> MAP=<the map's name> before it.
here="$(cd "$(dirname "$0")" && pwd)"
scratch="$(mktemp -d /tmp/oa-bench.XXXXXX)"
trap 'rm -rf "$scratch"' EXIT
sed "s|\"Lava Highground\"|\"${MAP:-Lava Highground}\"|" "$here/preferences.conf" > "$scratch/preferences.conf"
[ $# -gt 0 ] || set -- off basic
for renderer in "$@"; do
  echo "== $renderer"
  SDL_VIDEO_HIGHDPI_DISABLED=1 "$here/../open-annihilation" --game-dir "$HOME/OpenAnnihilation" --user-folder "$scratch/player" \
    --preferences-file "$scratch/preferences.conf" --log-dir "$scratch/$renderer" --skip-intro --mute --resolution 1024x768 \
    "--hardware-acceleration=$renderer" --bench "${BENCH:-$here/battle.bench}" > "$scratch/$renderer.out" 2>&1 &
  game=$! most=0
  while kill -0 $game 2>/dev/null; do
    now="$(sed -n 's/^VmRSS:[^0-9]*\([0-9]*\).*/\1/p' /proc/$game/status 2>/dev/null)"
    [ "${now:-0}" -gt "$most" ] && most="$now"
    sleep 1
  done
  wait $game
  echo "ended with status $?, memory at most $((most / 1024)) MiB"
  cat "$scratch/$renderer.out" "$scratch/$renderer"/* 2>/dev/null \
    | sed -n -E 's/^.*(graphics: .*|bench: (RESULT|COUNTS|MEASURE (frame|sim|draw|present|tick)).*)$/\1/p; /refused|FAILED|cannot|missing/p' | awk '!seen[$0]++' | cut -c1-200
done
