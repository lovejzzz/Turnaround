#!/bin/bash
# Lays the window of the disk image out in Finder and saves it as cover/DS_Store. Only needed when the layout changes.
set -euo pipefail
cd "$(dirname "$0")/.."
[ ! -e /Volumes/Turnaround ] || { echo "Eject Turnaround first"; exit 1; }
w=$(mktemp -d); b="/Volumes/Turnaround Build"
# the layout notes where the image lies: a volume of its own keeps private paths out of it
hdiutil create -quiet -volname "Turnaround Build" -fs HFS+ -size 60m "$w/build.dmg"; hdiutil attach -quiet -nobrowse "$w/build.dmg"
s=$w/s; mkdir -p "$s/.background" "$s/Turnaround.app/Contents"; cp cover/cover.tiff "$s/.background/"; ln -s /Applications "$s/Applications"
hdiutil create -quiet -volname Turnaround -srcfolder "$s" -fs HFS+ -format UDRW -size 30m "$b/Turnaround.dmg"; hdiutil attach -quiet -noautoopen "$b/Turnaround.dmg"
osascript <<'A'
tell application "Finder"
 set d to disk "Turnaround"
 open d
 delay 1
 set w to container window of d
 set current view of w to icon view
 set toolbar visible of w to false
 set statusbar visible of w to false
 try
  set pathbar visible of w to false
 end try
 set bounds of w to {240, 160, 960, 648}
 set o to icon view options of w
 set arrangement of o to not arranged
 set icon size of o to 112
 set text size of o to 13
 set background picture of o to file ".background:cover.tiff" of d
 set position of item "Turnaround.app" of d to {180, 342}
 set position of item "Applications" of d to {540, 342}
 update d without registering applications
 delay 2
 close w
end tell
A
sync; sleep 1; cp /Volumes/Turnaround/.DS_Store cover/DS_Store
hdiutil detach -quiet /Volumes/Turnaround; hdiutil detach -quiet "$b"; rm -rf "$w"
