#!/usr/bin/env bash
# Sharp Enough real-hardware test (Linux / SteamOS desktop mode).
#   bash run-hardware-test.sh          (FSR 1, the default)
#   bash run-hardware-test.sh fsr2     (FSR 2 instead)
#   GODOT=/path/to/godot-with-fsr3 bash run-hardware-test.sh fsr3
#                                      (FSR 3, needs a Godot build that has it)
#   bash run-hardware-test.sh fsr2 photos   (just the comparison photos, 1 minute)
#   AI_MODEL=~/Downloads/ai-dm-test-main/models/other.gguf bash run-hardware-test.sh
#                                      (a different AI model for the AI phases)
# Takes about 4 minutes. The demo opens full screen and runs by itself.
# Stop any time with Esc in the demo, or Ctrl+C in this window. It also stops or pauses by itself
# if the graphics card gets too hot (see tools/hardware_test/safe_run.sh).
set -uo pipefail
cd "$(dirname "$0")"
HERE="$PWD"
GODOT_NAME=Godot_v4.8-stable_linux.x86_64

# 1. Find Godot 4.8: reuse the one from the AI test if it's there.
GODOT="${GODOT:-}"; AI=""
# GODOT may also be a folder (for example an unzipped custom Godot build).
if [ -n "$GODOT" ] && [ -d "$GODOT" ]; then
  GODOT="$(find "$GODOT" -maxdepth 3 -type f -iname '*godot*' ! -iname '*.zip' ! -iname '*.txt' ! -iname '*.so' | head -n 1)"
  [ -n "$GODOT" ] && chmod +x "$GODOT"
fi
for d in "$HOME"/Downloads/ai-dm-test-main* "$HOME"/ai-dm-test-main* "$HERE"/../ai-dm-test-main*; do
  if [ -x "$d/tools_bin/$GODOT_NAME" ]; then
    [ -z "$GODOT" ] && GODOT="$d/tools_bin/$GODOT_NAME"
    [ -f "$d/models/dm-model.gguf" ] && [ -f "$d/addons/nobodywho/nobodywho.gdextension" ] && AI="$(cd "$d" && pwd)"
    break
  fi
done
if [ -z "$GODOT" ] && [ -x "tools_bin/$GODOT_NAME" ]; then GODOT="tools_bin/$GODOT_NAME"; fi
if [ -z "$GODOT" ]; then
  echo "Godot 4.8 not found next to the AI test, downloading it (about 60 MB)..."
  mkdir -p tools_bin
  curl -L -o tools_bin/godot.zip "https://github.com/godotengine/godot/releases/download/4.8-stable/$GODOT_NAME.zip" || { echo "Download failed. Put the ai-dm-test-main folder in Downloads and try again."; exit 1; }
  (cd tools_bin && { unzip -o -q godot.zip || bsdtar -xf godot.zip; } && rm godot.zip)
  chmod +x "tools_bin/$GODOT_NAME"; GODOT="tools_bin/$GODOT_NAME"
fi
echo "Using Godot: $GODOT"
if [ -n "$AI" ]; then echo "Using the real AI from: $AI"; else echo "AI test folder not found: the real-AI phases will be skipped."; fi

# 2. Prepare and run.
"$GODOT" --headless --path "$HERE" --import >/dev/null 2>&1 || true
rm -rf results
UPSCALER="${1:-fsr1}"
ARGS=(--hardware-test="$HERE/results" --upscaler="$UPSCALER")
[ "${2:-}" = "photos" ] && ARGS+=(--photos-only)
# AI_MODEL=/path/to/model.gguf picks a different AI model for the AI phases.
[ -n "${AI_MODEL:-}" ] && ARGS+=(--ai-model="$(realpath "$AI_MODEL")")
[ -n "$AI" ] && ARGS+=(--ai-folder="$AI")
bash tools/hardware_test/safe_run.sh "$GODOT" --path "$HERE" --fullscreen -- "${ARGS[@]}" 2>&1 \
  | grep --line-buffered -vE '^(ALSA|WARNING: All audio|   at:|ERROR: Condition "status < 0"|scale [0-9]|Godot Engine|Vulkan|NARRATION|TURN|MODEL|$)' 

# 3. Pack the results.
if [ -f results/summary.txt ]; then
  ZIP="sharp-enough-results-$UPSCALER.zip"
  rm -f "$ZIP"
  (cd results && { zip -q -r "../$ZIP" . 2>/dev/null || bsdtar -a -cf "../$ZIP" .; })
  echo
  echo "==== RESULTS (copy these lines into the chat) ===="
  cat results/summary.txt
  echo "=================================================="
  echo "Full results: $HERE/$ZIP (upload it to the chat if you can)"
else
  echo "The test didn't finish, so there are no results. Copy the lines above into the chat."
fi
