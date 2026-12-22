#!/bin/sh
# Renders every layout the loops test dumped:  sh tools/shots.sh DIR
DIR=${1:-/tmp/shots}
HERE=$(dirname "$0")
for f in $(cat "$DIR/list.txt"); do
    case $f in
        *mini*) python3 "$HERE/render.py" "$DIR/$f.txt" "$DIR/$f.jpg" "$HERE/../Media" 92 106 ;;
        *) python3 "$HERE/render.py" "$DIR/$f.txt" "$DIR/$f.jpg" "$HERE/../Media" 440 660 ;;
    esac
done
