#!/bin/zsh
# usage: run-set.sh <app> <outdir>
APP=$1; OUT=$2; T=${0:A:h}
S() { [ -n "$ONLY" ] && ! grep -qx "$1" "$ONLY" && return 0; "$T/shoot.sh" "$APP" "$OUT" "$@" || echo "FAILED $1"; }
for th in light dark; do
 for sz in 1180x788 640x452; do w=${sz%%x*}
  S $th-empty-library-$w $th $sz 4 --
  S $th-folder-$w $th $sz 4 -- -seedLibrary -openFolder Learning
  S $th-editor-short-title-$w $th $sz 4 -- -seedLibrary -openNote "Yellowstone notes"
  S $th-editor-long-title-$w $th $sz 4 -- -seedLibrary -seedLongTitle -openNote "Notes from the long winter drive through the park, written at the overlook before the light went"
  S $th-toolbar-heading-$w $th $sz 5 -- -seedLibrary -openNote "Yellowstone notes" -editorCaret "Why winter"
  S $th-toolbar-bullet-$w $th $sz 5 -- -seedLibrary -openNote "Yellowstone notes" -editorCaret "warm layers"
  S $th-calendar-$w $th $sz 4 -- -seedLibrary -openPlace calendar
  S $th-at015-calendar-$w $th $sz 4 -- -seedLibrary -seedCompactLayout -openPlace calendar -pinnedNow 2026-11-15T12:00:00
  S $th-search-$w $th $sz 4 -- -seedLibrary -openSearch trip
  S $th-search-empty-$w $th $sz 4 -- -seedLibrary -openSearch zzzz
  S $th-settings-$w $th $sz 4 -- -seedLibrary -openPlace settings
  S $th-voice-quick-$w $th $sz 5 -- -seedLibrary -macVoiceAutoStart quick
  S $th-voice-in-note-$w $th $sz 5 -- -seedLibrary -openNote "Quick thoughts" -macVoiceAutoStart note
 done
 S $th-voice-paused-1180 $th 1180x788 7 -- -seedLibrary -macVoiceAutoStart quick -macVoiceAutoPause
 S $th-voice-failure-1180 $th 1180x788 8 -- -seedLibrary -macVoiceAutoStart quick -macVoiceFailure retryable -macVoiceAutoDone
 S $th-empty-folder-1180 $th 1180x788 4 -- -seedLibrary -seedProjects -openFolder Ideas
done
