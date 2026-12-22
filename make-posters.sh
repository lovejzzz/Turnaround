#!/bin/bash
# The first picture of each banner film, shown until the film runs.
set -eu
mkdir -p "$1"
for n in 2 3 4 6 7 8 13 14 15 17 21 22; do
 /opt/homebrew/bin/ffmpeg -nostdin -v error -y -i "loops/$n.mp4" -frames:v 1 -update 1 "$1/$((n-1)).png"
done
