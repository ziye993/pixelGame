#!/bin/sh
# ./run.sh <kind> "<preview spec>" [sheet name]  -> builds into records/monsters/build and renders a sheet
HERE=$(cd "$(dirname "$0")" && pwd)
OUT="$HERE/../../records/monsters/build"
mkdir -p "$OUT"
B=/d/APP/blender/blender.exe
$B -b --factory-startup --python-exit-code 1 -P "$HERE/build.py" -- "$1" "$(cygpath -w "$OUT")" 2>&1 | grep -E "BUILD_OK|Error|rror|Traceback|line [0-9]" 
NAME=$(ls -t "$OUT"/*.blend | head -1)
if [ -n "$2" ]; then
  $B -b "$NAME" --python-exit-code 1 -P "$HERE/preview.py" -- "$(cygpath -w "$OUT/${3:-$1_sheet}.png")" "$2" 2>&1 | grep -E "PREVIEW_OK|Error|rror|Traceback"
fi
