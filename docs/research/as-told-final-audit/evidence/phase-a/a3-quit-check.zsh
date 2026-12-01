#!/bin/zsh
# usage: quit-check2.zsh <app> <words> [extra args...]   — prints one result line
A=$1; W=$2; shift 2
N="q$RANDOM$RANDOM"
open -n -a "$A" --args -testStoreName "$N" -macDebugTypeThenQuit "$W" "$@" -inMemoryStore
quit=no
for i in $(seq 1 40); do sleep 0.5; [ "$(pgrep -f "$A/Contents/MacOS/AsToldMac" | wc -l | tr -d ' ')" = 0 ] && { quit=yes; break; }; done
[ $quit = no ] && pkill -f "$A/Contents/MacOS/AsToldMac"
D="$HOME/Library/Containers/com.astold.app/Data/tmp/as-told-ui-stores/$N"
saved=$(sqlite3 "file:$D/library.store?mode=ro" "select count(*) from ZNOTE where ZBODY = '$W';" 2>/dev/null)
drafts=$(grep -l -- "$W" "$D/Unsaved Writing/"*.json 2>/dev/null | wc -l | tr -d ' ')
echo "quit=$quit savedInNote=${saved:-0} recoveryDrafts=$drafts"
