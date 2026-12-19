#!/usr/bin/env bash
# Runs one test command with safety limits, because long full-GPU loads have
# crashed the test PC before. Used by run-hardware-test.sh.
#
#   bash tools/hardware_test/safe_run.sh <command...>
#
# Limits (change by setting these before the command, e.g. TEMP_PAUSE=80):
#   TEMP_PAUSE=85   GPU hotter than this (deg C): the test pauses between turns
#   TEMP_RESUME=72  ...and carries on once it has cooled to this
#   TEMP_STOP=95    GPU this hot: the test is stopped straight away
#   MAX_MINUTES=10  hard time limit for the whole run
#   CPU_CORES=4     how many processor cores the test may use
#   POWER_CAP_WATTS (optional) lower the graphics card's power limit for the
#                   run and restore it afterwards. Needs your password (sudo).
# Stop any time with Ctrl+C, or by creating a file called STOP in this folder.

cd "$(dirname "$0")/../.."
TEMP_PAUSE=${TEMP_PAUSE:-85}
TEMP_RESUME=${TEMP_RESUME:-72}
TEMP_STOP=${TEMP_STOP:-95}
MAX_MINUTES=${MAX_MINUTES:-10}
CPU_CORES=${CPU_CORES:-4}
rm -f STOP PAUSE

# Find the AMD graphics card's sensors (readable without a password).
HWMON=""
for h in /sys/class/drm/card*/device/hwmon/hwmon*; do
  [ -f "$h/temp1_input" ] && grep -q amdgpu "$h/name" 2>/dev/null && HWMON="$h" && break
done
gpu_temp() {  # hottest of edge / junction / memory, in whole degrees
  local max=0 t
  for f in "$HWMON"/temp*_input; do
    [ -f "$f" ] || continue
    t=$(( $(cat "$f") / 1000 )); [ "$t" -gt "$max" ] && max=$t
  done
  echo "$max"
}
gpu_watts() {
  local f="$HWMON/power1_average"; [ -f "$f" ] || f="$HWMON/power1_input"
  [ -f "$f" ] && echo $(( $(cat "$f") / 1000000 )) || echo "?"
}

OLD_CAP=""
if [ -n "${POWER_CAP_WATTS:-}" ] && [ -n "$HWMON" ] && [ -f "$HWMON/power1_cap" ]; then
  OLD_CAP=$(cat "$HWMON/power1_cap")
  echo "SAFETY: lowering GPU power limit to ${POWER_CAP_WATTS} W (asks for your password)"
  echo $(( POWER_CAP_WATTS * 1000000 )) | sudo tee "$HWMON/power1_cap" >/dev/null || OLD_CAP=""
fi

cleanup() {
  [ -n "$OLD_CAP" ] && echo "$OLD_CAP" | sudo tee "$HWMON/power1_cap" >/dev/null && echo "SAFETY: GPU power limit restored"
  rm -f PAUSE
}
trap cleanup EXIT

LAST_CORE=$(( CPU_CORES - 1 ))
PIN=""; command -v taskset >/dev/null && PIN="taskset -c 0-$LAST_CORE"
nice -n 10 $PIN "$@" &
PID=$!
trap 'echo; echo "SAFETY: stopping (Ctrl+C)..."; touch STOP; sleep 8; kill $PID 2>/dev/null' INT

START=$(date +%s)
while kill -0 $PID 2>/dev/null; do
  sleep 3
  if [ -n "$HWMON" ]; then
    T=$(gpu_temp)
    if [ "$T" -ge "$TEMP_STOP" ]; then
      echo "SAFETY: GPU at ${T}C, stopping now"; touch STOP; sleep 5; kill $PID 2>/dev/null; break
    elif [ "$T" -ge "$TEMP_PAUSE" ] && [ ! -f PAUSE ]; then
      echo "SAFETY: GPU at ${T}C ($(gpu_watts) W), pausing to cool down"; touch PAUSE
    elif [ "$T" -le "$TEMP_RESUME" ] && [ -f PAUSE ]; then
      echo "SAFETY: GPU cooled to ${T}C, carrying on"; rm -f PAUSE
    fi
  fi
  if [ $(( ($(date +%s) - START) / 60 )) -ge "$MAX_MINUTES" ]; then
    echo "SAFETY: ${MAX_MINUTES}-minute limit reached, stopping"; touch STOP; sleep 15; kill $PID 2>/dev/null; break
  fi
done
wait $PID 2>/dev/null
