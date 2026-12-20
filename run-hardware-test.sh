#!/usr/bin/env bash
# Sharp Enough real-hardware test (Linux / SteamOS desktop mode).
#
#   bash run-hardware-test.sh all          FSR 1, then FSR 2, then FSR 3, with
#                                          cool-down breaks (about 25 minutes)
#   bash run-hardware-test.sh fsr1         just one upscaler (about 6 minutes)
#   bash run-hardware-test.sh fsr2
#   bash run-hardware-test.sh fsr3         needs a Godot build with FSR 3 (below)
#   bash run-hardware-test.sh fsr2 photos  just the comparison photos (1 minute)
#
# Options, typed in front of the command:
#   GODOT_FSR3=~/Downloads/godot-fsr3      where the FSR 3 Godot build is
#                                          (this folder is used by default)
#   AI_MODEL=~/Downloads/ai-dm-test-main/models/other.gguf
#                                          a different AI model for the AI phases
#   GODOT=/path/to/godot                   use this Godot for fsr1/fsr2 too
#
# The demo opens full screen and runs by itself. Stop any time with Esc in the
# demo, or Ctrl+C in this window. It also pauses or stops by itself if the
# graphics card gets too hot (see tools/hardware_test/safe_run.sh).
set -uo pipefail
cd "$(dirname "$0")"
HERE="$PWD"
GODOT_NAME=Godot_v4.8-stable_linux.x86_64
MODE="${1:-fsr1}"
EXTRA="${2:-}"

# A Godot path may be a folder (for example an unzipped custom build).
resolve_godot() {
  local g="$1"
  if [ -n "$g" ] && [ -d "$g" ]; then
    g="$(find "$g" -maxdepth 3 -type f -iname '*godot*' ! -iname '*.zip' ! -iname '*.txt' ! -iname '*.so' | head -n 1)"
    [ -n "$g" ] && chmod +x "$g"
  fi
  echo "$g"
}

# 1. Find official Godot 4.8 and the AI: reuse the AI test's copies.
STOCK="$(resolve_godot "${GODOT:-}")"; AI=""
# A clean, frozen copy of the AI test (sharp-enough-ai-baseline) wins, so
# before/after runs use exactly the same AI. AI_FOLDER=... overrides both.
for d in ${AI_FOLDER:+"$AI_FOLDER"} "$HOME"/Downloads/sharp-enough-ai-baseline "$HOME"/Downloads/ai-dm-test-main* "$HOME"/ai-dm-test-main* "$HERE"/../ai-dm-test-main*; do
  if [ -x "$d/tools_bin/$GODOT_NAME" ]; then
    [ -z "$STOCK" ] && STOCK="$d/tools_bin/$GODOT_NAME"
    [ -f "$d/models/dm-model.gguf" ] && [ -f "$d/addons/nobodywho/nobodywho.gdextension" ] && AI="$(cd "$d" && pwd)"
    break
  fi
done
if [ -z "$STOCK" ] && [ -x "tools_bin/$GODOT_NAME" ]; then STOCK="tools_bin/$GODOT_NAME"; fi
if [ -z "$STOCK" ]; then
  echo "Godot 4.8 not found next to the AI test, downloading it (about 60 MB)..."
  mkdir -p tools_bin
  curl -L -o tools_bin/godot.zip "https://github.com/godotengine/godot/releases/download/4.8-stable/$GODOT_NAME.zip" || { echo "Download failed. Put the ai-dm-test-main folder in Downloads and try again."; exit 1; }
  (cd tools_bin && { unzip -o -q godot.zip || bsdtar -xf godot.zip; } && rm godot.zip)
  chmod +x "tools_bin/$GODOT_NAME"; STOCK="tools_bin/$GODOT_NAME"
fi
FSR3_GODOT="$(resolve_godot "${GODOT_FSR3:-$HOME/Downloads/godot-fsr3}")"
# Old way of pointing at the FSR 3 build: GODOT=... with fsr3.
[ "$MODE" = "fsr3" ] && [ -n "${GODOT:-}" ] && FSR3_GODOT="$(resolve_godot "$GODOT")"

echo "Official Godot: $STOCK"
echo "FSR 3 Godot:    ${FSR3_GODOT:-not found (FSR 3 will be skipped)}"
if [ -n "$AI" ]; then echo "Real AI from:   $AI"; else echo "AI test folder not found: the real-AI phases will be skipped."; fi

# Waits until the graphics card has cooled (60C or below), at least 1 minute
# and at most 5, so every upscaler starts from the same temperature.
cool_down() {
  local h t i
  for h in /sys/class/drm/card*/device/hwmon/hwmon*; do
    [ -f "$h/temp1_input" ] && grep -q amdgpu "$h/name" 2>/dev/null && break
  done
  echo "Cooling down before the next run..."
  for i in $(seq 1 100); do
    sleep 3
    t=$(( $(cat "$h/temp1_input" 2>/dev/null || echo 0) / 1000 ))
    [ "$i" -ge 20 ] && [ "$t" -le 60 ] && break
  done
  echo "GPU at ${t}C, carrying on."
}

# 2. Run one upscaler. Results go to results-<upscaler>/.
run_one() {
  local up="$1" godot="$2" out="$HERE/results-$1"
  echo; echo "===== Testing $up ====="
  "$godot" --headless --path "$HERE" --import >/dev/null 2>&1 || true
  rm -rf "$out"; mkdir -p "$out"; touch "$out/.gdignore"
  local args=(--hardware-test="$out" --upscaler="$up")
  [ "$EXTRA" = "photos" ] && args+=(--photos-only)
  [ -n "${AI_MODEL:-}" ] && args+=(--ai-model="$(realpath "$AI_MODEL")")
  [ -n "$AI" ] && args+=(--ai-folder="$AI")
  bash tools/hardware_test/safe_run.sh "$godot" --path "$HERE" --fullscreen -- "${args[@]}" 2>&1 \
    | grep --line-buffered -vE '^(ALSA|WARNING: All audio|   at:|ERROR: Condition "status < 0"|scale [0-9]|Godot Engine|Vulkan|NARRATION|TURN|MODEL|AI turn|$)'
  conditions >> "$out/summary.txt" 2>/dev/null || true
  [ -f STOP ] && return 1
  return 0
}

# Test conditions, so runs on different days can be compared fairly.
conditions() {
  echo "Test conditions"
  local m="${AI_MODEL:-$AI/models/dm-model.gguf}" size=""
  [ -f "$m" ] && size=$(stat -c %s "$m")
  if [ "$size" = "2497281120" ]; then echo "  AI model: original Qwen3-4B Q4_K_M (size matches)"
  elif [ -n "$size" ]; then echo "  AI model: $(basename "$m"), $size bytes (NOT the original model)"
  else echo "  AI model: none"; fi
  echo "  AI folder: $(basename "${AI:-none}")"
  for h in /sys/class/drm/card*/device/hwmon/hwmon*; do
    [ -f "$h/power1_cap" ] || continue
    local cap=$(( $(cat "$h/power1_cap") / 1000000 )) def=""
    [ -f "$h/power1_cap_default" ] && def=$(( $(cat "$h/power1_cap_default") / 1000000 ))
    echo "  GPU power limit: ${cap} W (default ${def:-unknown} W)"
    if [ -n "$def" ] && [ "$cap" -lt "$def" ]; then
      echo "  NOTE: the power limit is lowered, so results are not comparable with full-power runs"
    fi
  done
}

echo; conditions; echo
if [ -n "$AI" ]; then
  for h in /sys/class/drm/card*/device/hwmon/hwmon*; do
    if [ -f "$h/power1_cap_default" ] && [ "$(cat "$h/power1_cap")" -lt "$(cat "$h/power1_cap_default")" ]; then
      echo "The graphics card's power limit is lower than normal (another test may have lowered it)."
      echo "Earlier Sharp Enough runs used the normal limit. Press Enter to carry on anyway, or Ctrl+C to stop."
      read -r _
    fi
  done
fi

RAN=()
case "$MODE" in
  all)
    run_one fsr1 "$STOCK" && RAN+=(fsr1)
    if [ ! -f STOP ]; then cool_down; run_one fsr2 "$STOCK" && RAN+=(fsr2); fi
    if [ ! -f STOP ] && [ -n "$FSR3_GODOT" ]; then cool_down; run_one fsr3 "$FSR3_GODOT" && RAN+=(fsr3); fi
    ;;
  fsr3)
    [ -z "$FSR3_GODOT" ] && { echo "No FSR 3 Godot found. Unzip it into ~/Downloads/godot-fsr3 and try again."; exit 1; }
    run_one fsr3 "$FSR3_GODOT"; RAN+=(fsr3) ;;
  *)
    run_one "$MODE" "$STOCK"; RAN+=("$MODE") ;;
esac

# 3. Pack the results into one zip.
ZIP="sharp-enough-results-$MODE.zip"
[ "$EXTRA" = "photos" ] && ZIP="sharp-enough-photos-$MODE.zip"
rm -f "$ZIP"
FOLDERS=()
for u in "${RAN[@]}"; do [ -f "results-$u/summary.txt" ] && FOLDERS+=("results-$u"); done
if [ ${#FOLDERS[@]} -gt 0 ]; then
  { zip -q -r "$ZIP" "${FOLDERS[@]}" 2>/dev/null || bsdtar -a -cf "$ZIP" "${FOLDERS[@]}"; }
  echo
  echo "==== RESULTS (copy these lines into the chat) ===="
  for r in "${FOLDERS[@]}"; do grep -E "Upscaler|AI model|^  " "$r/summary.txt"; echo; done
  echo "=================================================="
  echo "Full results: $HERE/$ZIP (upload it to the chat)"
else
  echo "The test didn't finish, so there are no results. Copy the lines above into the chat."
fi
