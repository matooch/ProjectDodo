#!/bin/bash
# Island Plus on this computer: builds the port and the mod from this checkout, and starts the game. Linux.
#   tools/island_plus.sh build      the program, the game's code when it needs it, and the mod, into the game folder
#   tools/island_plus.sh play       starts it; without Island Plus while there is no island yet, for its first day
#   tools/island_plus.sh shortcut   an entry in the applications menu that does `play`
#   tools/island_plus.sh install    build and shortcut
# With `two-places` after any of them (install two-places): the branch ip/two-places, a work in progress, as a game of its
# own beside the first: its own folder (<game folder>-two-places, or OUT_TWO_PLACES), menu entry and copy of the island,
# made when it has none. The newest commit of the branch is built; the first game is only read.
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
B=$REPO/private/build-player SRC=$REPO ENTRY=island-plus TITLE="Animal Crossing (Island Plus)" WHICH= JOBS=${JOBS:-$(($(nproc) / 2))}
fail() { echo "island_plus: $*" >&2; exit 1; }
[ -n "$OUT" ] || fail "say where the game folder is: OUT=<folder> in private/island_plus.conf"
[ -f "$OUT/game.ini" ] || fail "$OUT is no prepared game folder (prepare/README.md)"
# A setting's value in the game's config.ini: as "video.frame_rate = 120", or "frame_rate = 120" under [video] as the game saves it
setting() {
  awk -v want="$1" '/^[[:space:]]*\[/ { group = $0; gsub(/[][[:space:]]/, "", group); next }
    { at = index($0, "="); if (!at) next; key = substr($0, 1, at - 1); value = substr($0, at + 1); gsub(/[[:space:]]/, "", key)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", value); if (key == want || group "." key == want) found = value }
    END { print found }' "$OUT/config.ini" 2>/dev/null || true
}
playing() { local o=${1:-$OUT}; [ -f "$o/user/save.lock" ] && command -v fuser >/dev/null && fuser -s "$o/user/save.lock" 2>/dev/null; }

FIRST=$OUT
case ${2:-} in
  '') ;;
  two-places) WHICH=" two-places" OUT=${OUT_TWO_PLACES:-$FIRST-two-places} ENTRY=island-plus-two-places
    TITLE="Animal Crossing (Two Places, test)" B=$REPO/private/build-two-places SRC=$REPO/private/two-places-src
    [ "$(readlink -m "$OUT")" != "$(readlink -m "$FIRST")" ] || fail "the test needs a folder of its own";;
  *) fail "no such version: $2";;
esac

# The test's source and folder. What is there already stays: its saves are never written over.
two_places() {
  local commit part new=$OUT.new
  commit=$(git rev-parse -q --verify ip/two-places^0 || git rev-parse -q --verify origin/ip/two-places^0) || fail "there is no branch ip/two-places"
  if [ -e "$SRC/.git" ]; then git -C "$SRC" checkout -q --detach "$commit"
  else git worktree prune; git worktree add -q --detach "$SRC" "$commit"; fi
  [ -e "$SRC/private" ] || ln -s "$REPO/private" "$SRC/private"
  if [ ! -f "$OUT/game.ini" ]; then
    [ ! -e "$OUT" ] || fail "$OUT is there but is no game folder"
    echo "0/3 a game folder of its own: $OUT"
    rm -rf "$new"; mkdir -p "$new"
    for part in "$FIRST"/* "$FIRST"/.import; do
      case ${part##*/} in user|frames|nvn_trace.txt) ;; *) [ ! -e "$part" ] || cp -a --reflink=auto "$part" "$new/";; esac
    done
    mv "$new" "$OUT"
  fi
  if [ ! -f "$OUT/user/device_save/main.dat" ] && [ -f "$FIRST/user/device_save/main.dat" ]; then
    playing "$FIRST" && fail "end the first game, so that its island can be copied"
    [ ! -d "$OUT/user" ] || mv "$OUT/user" "$OUT/user.before-$(date +%Y%m%d-%H%M%S)"
    rm -rf "$OUT/user.new"; cp -a --reflink=auto "$FIRST/user" "$OUT/user.new"; mv "$OUT/user.new" "$OUT/user"
    [ ! -f "$FIRST/users.txt" ] || cp -a "$FIRST/users.txt" "$OUT/"
    echo "    with a copy of your island as it is now"
  fi
}

build() {
  playing && fail "the game is running: end it first"
  [ -f private/third_party/imgui/imgui.cpp ] && [ -d private/third_party/Vulkan-Headers ] && [ -x private/tools/zig/zig ] \
    && [ -x private/tools/shaders/spirv_harness ] || fail "the build's tools are missing in private/ (prepare/README.md)"
  [ -z "$WHICH" ] || two_places
  cd "$SRC"
  echo "1/3 the program"
  mkdir -p private/logs
  local luau=$REPO/private/build-player/_deps/luau-src; [ -n "$WHICH" ] && [ -d "$luau" ] || luau=
  CC=clang CXX=clang++ cmake -S . -B "$B" -DNX_GAME=acnh -DNX_GEN_DIR="$B/no-gen" -DCMAKE_BUILD_TYPE=Release \
    -DNX_GAME_FROM_FOLDER=ON -DNX_VULKAN_INCLUDE="$REPO/private/third_party/Vulkan-Headers/include" \
    ${luau:+-DFETCHCONTENT_SOURCE_DIR_LUAU="$luau"} > private/logs/island_plus_build.log 2>&1 \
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
  # Short Days was a part of Island Plus: it is on where that was, and stays off when somebody has turned it off since
  local mod new_days=
  [ ! -d mods/short_days ] || [ -d "$OUT/mods/short_days" ] || new_days=1
  for mod in island_plus short_days; do
    [ -d "mods/$mod" ] || continue
    mkdir -p "$OUT/mods/$mod"; rsync -a --delete "mods/$mod/" "$OUT/mods/$mod/"
  done
  install -D -m 755 "$B/acnh" "$OUT/bin/acnh.new" && mv "$OUT/bin/acnh.new" "$OUT/bin/acnh"
  [ -n "$(setting game.mods)" ] || echo 'game.mods = island_plus' >> "$OUT/config.ini"
  if [ -n "$new_days" ] && setting game.mods | tr ',' '\n' | tr -d ' ' | grep -qx island_plus; then
    sed -i -E '/^[[:space:]]*(game\.)?mods[[:space:]]*=/s/island_plus/&, short_days/' "$OUT/config.ini"
  fi
  echo "Built $(git log -1 --format='%h %s')$([ -z "$(git status --porcelain -- runtime mods modkit)" ] || echo ', with changes that are not committed')"
  cd "$REPO"
  echo "Start it with: tools/island_plus.sh play$WHICH"
}

play() {
  [ -x "$OUT/bin/acnh" ] || fail "not built yet: tools/island_plus.sh build$WHICH"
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
    mods=$(setting game.mods | tr ',' '\n' | tr -d ' ' | grep -vxE 'island_plus|short_days' | paste -sd, - || true)
    case $(setting video.frame_rate) in 60) mods+=${mods:+,}speedfix60;; 120) mods+=${mods:+,}speedfix120;; esac
    export NX_MODS=$mods
    local text="New island: Island Plus waits. After your first night, save and end, then start the game again."
    echo "$text"; command -v notify-send >/dev/null && notify-send "Animal Crossing" "$text" || true
  fi
  cd "$OUT" && exec "$OUT/bin/acnh"
}

shortcut() {
  local dir=${XDG_DATA_HOME:-$HOME/.local/share}/applications; mkdir -p "$dir"
  cat > "$dir/$ENTRY.desktop" <<D
[Desktop Entry]
Type=Application
Name=$TITLE
Exec="$REPO/tools/island_plus.sh" play$WHICH
Icon=$REPO/assets/logo.svg
Categories=Game;
Terminal=false
D
  echo "In the applications menu: $TITLE"
}

install_all() { build; shortcut; }

case ${1:-} in build|play|shortcut) "$1";; install) install_all;; *) sed -n '2,15s/^# \{0,1\}//p' "$0"; exit 2;; esac
