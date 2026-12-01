#!/bin/zsh
# usage: shoot.sh <app> <outdir> <name> <theme> <WxH> <settle> -- <extra launch args...>
# Launches a fresh in-memory copy, captures its own main window only (screencapture -l), quits it.
APP=$1; OUT=$2; NAME=$3; THEME=$4; SIZE=$5; SETTLE=$6; shift 6; [ "$1" = "--" ] && shift
TOOLS=${0:A:h}
mkdir -p "$OUT"
BIN="$APP/Contents/MacOS/AsToldMac"
# Never capture while the owner's own As Told is running (it shares the bundle id).
if pgrep -f "MacOS/AsToldMac" | grep -v -F "$(pgrep -f "$BIN")" >/dev/null 2>&1 && pgrep -fl "MacOS/AsToldMac" | grep -v -F "$BIN" | grep -q .; then
  echo "STOP: another As Told instance is running"; exit 2
fi
open -n "$APP" --args -inMemoryStore -ApplePersistenceIgnoreState YES -appTheme $THEME \
  -pinnedNow 2026-11-18T09:41:00 -AppleLocale en_US -profileName "Avery" -macVoiceSimulatedMic \
  -windowSize $SIZE "$@"
sleep 1
PID=$(pgrep -nf "$BIN")
sleep $SETTLE
WIN=$("$TOOLS/winid" $PID 0)
if [ -z "$WIN" ]; then echo "FAIL $NAME (no window)"; kill $PID 2>/dev/null; exit 1; fi
screencapture -l ${WIN%% *} -o -x "$OUT/$NAME.png"
echo "OK $NAME $WIN"
kill $PID 2>/dev/null; while kill -0 $PID 2>/dev/null; do sleep 0.2; done
