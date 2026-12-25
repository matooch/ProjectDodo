#!/bin/bash
# Island Plus on this computer: builds the port and the mod from this checkout, and starts the game. Linux.
#   tools/island_plus.sh build      the program, the game's code when it needs it, and the mod, into the game folder
#   tools/island_plus.sh play       starts it; without Island Plus while there is no island yet, for its first day
#   tools/island_plus.sh shortcut   an entry in the applications menu that does `play`
# Where the game is, in private/island_plus.conf (never committed), or as variables:
#   OUT=<game folder>               one that acnh_prepare made before (prepare/README.md)
#   SPEEDFIX=<120 fps .pchtxt>      optional: the game's code is built with it, for video.frame_rate = 120
#   NOTE=<text>                     optional: added to the warning when the graphics card's memory is full
# Saves and settings (user/, config.ini) stay as they are; a config.ini without a list of mods gets this one.
set -euo pipefail
REPO=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd); cd "$REPO"
for name in OUT SPEEDFIX NOTE; do [ -n "${!name:-}" ] && declare "given_$name=${!name}"; done
[ -f private/island_plus.conf ] && . private/island_plus.conf
OUT=${given_OUT:-${OUT:-}}; SPEEDFIX=${given_SPEEDFIX:-${SPEEDFIX:-}}; NOTE=${given_NOTE:-${NOTE:-}}
B=$REPO/private/build-player JOBS=${JOBS:-$(($(nproc) / 2))}
fail() { echo "island_plus: $*" >&2; exit 1; }
[ -n "$OUT" ] || fail "say where the game folder is: OUT=<folder> in private/island_plus.conf"
[ -f "$OUT/game.ini" ] || fail "$OUT is no prepared game folder (prepare/README.md)"
playing() { [ -f "$OUT/user/save.lock" ] && command -v fuser >/dev/null && fuser -s "$OUT/user/save.lock" 2>/dev/null; }

build() {
  playing && fail "the game is running: end it first"
  [ -f private/third_party/imgui/imgui.cpp ] && [ -d private/third_party/Vulkan-Headers ] && [ -x private/tools/zig/zig ] \
    && [ -x private/tools/shaders/spirv_harness ] || fail "the build's tools are missing in private/ (prepare/README.md)"
  echo "1/3 the program"
  mkdir -p private/logs
  CC=clang CXX=clang++ cmake -S . -B "$B" -DNX_GAME=acnh -DNX_GEN_DIR="$B/no-gen" -DCMAKE_BUILD_TYPE=Release \
    -DNX_GAME_FROM_FOLDER=ON -DNX_VULKAN_INCLUDE="$REPO/private/third_party/Vulkan-Headers/include" > private/logs/island_plus_build.log 2>&1 \
    || { tail -20 private/logs/island_plus_build.log; fail "cmake failed: private/logs/island_plus_build.log"; }
  nice cmake --build "$B" -j "$JOBS" --target acnh acnh_prepare >> private/logs/island_plus_build.log 2>&1 \
    || { tail -20 private/logs/island_plus_build.log; fail "the build failed: private/logs/island_plus_build.log"; }
  echo "2/3 the game's code (kept when it is up to date)"
  [ -z "$SPEEDFIX" ] || [ -f "$SPEEDFIX" ] || fail "no such file: $SPEEDFIX"
  ${SPEEDFIX:+env NX_PREPARE_SPEEDFIX="$SPEEDFIX"} nice "$B/acnh_prepare" --out "$OUT" --platforms linux-x64 \
    --zig "$REPO/private/tools/zig/zig" --shader-tool "$REPO/private/tools/shaders/spirv_harness" --cache "$REPO/private/zig-cache" \
    --jobs "$JOBS" > private/logs/island_plus_prepare.log 2>&1 \
    || { tail -20 private/logs/island_plus_prepare.log; fail "the preparation failed: private/logs/island_plus_prepare.log"; }
  echo "3/3 the mod"
  mkdir -p "$OUT/mods/island_plus"
  rsync -a --delete mods/island_plus/ "$OUT/mods/island_plus/"
  install -D -m 755 "$B/acnh" "$OUT/bin/acnh.new" && mv "$OUT/bin/acnh.new" "$OUT/bin/acnh"
  grep -qs '^game\.mods' "$OUT/config.ini" || echo 'game.mods = island_plus' >> "$OUT/config.ini"
  echo "Built $(git log -1 --format='%h %s')$([ -z "$(git status --porcelain -- runtime mods modkit)" ] || echo ', with changes that are not committed')"
  echo "Start it with: tools/island_plus.sh play"
}

play() {
  [ -x "$OUT/bin/acnh" ] || fail "not built yet: tools/island_plus.sh build"
  playing && fail "the game is running already"
  local free=; [ "${NX_GPU:-}" = integrated ] || free=$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>/dev/null | head -1 || true)
  if [[ $free =~ ^[0-9]+$ ]] && [ "$free" -lt 4000 ]; then
    local text="The graphics card has only $free MB free, which is too little. $NOTE"
    command -v notify-send >/dev/null && notify-send -u critical "Animal Crossing" "$text" || true
    fail "$text"
  fi
  export NX_DATA_ROOT=$OUT
  if [ ! -f "$OUT/user/device_save/main.dat" ]; then  # no island yet: its first day is played without the mod (its README)
    local mods
    setting() { sed -n "s/^$1[[:space:]]*=[[:space:]]*//p" "$OUT/config.ini" 2>/dev/null | tail -1; }
    mods=$(setting 'game\.mods' | tr ',' '\n' | tr -d ' ' | grep -vx island_plus | paste -sd, - || true)
    case $(setting 'video\.frame_rate') in 60) mods+=${mods:+,}speedfix60;; 120) mods+=${mods:+,}speedfix120;; esac
    export NX_MODS=$mods
    local text="New island: Island Plus waits. After your first night, save and end, then start the game again."
    echo "$text"; command -v notify-send >/dev/null && notify-send "Animal Crossing" "$text" || true
  fi
  cd "$OUT" && exec "$OUT/bin/acnh"
}

shortcut() {
  local dir=${XDG_DATA_HOME:-$HOME/.local/share}/applications; mkdir -p "$dir"
  cat > "$dir/island-plus.desktop" <<D
[Desktop Entry]
Type=Application
Name=Animal Crossing (Island Plus)
Exec="$REPO/tools/island_plus.sh" play
Icon=$REPO/assets/logo.svg
Categories=Game;
Terminal=false
D
  echo "In the applications menu: Animal Crossing (Island Plus)"
}

case ${1:-} in build|play|shortcut) "$1";; *) sed -n '2,11s/^# \{0,1\}//p' "$0"; exit 2;; esac
