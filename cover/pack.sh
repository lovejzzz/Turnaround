#!/bin/bash
# cover/pack.sh Turnaround.app out.dmg: a disk image with the app, the picture behind it and the icon of the disk
set -euo pipefail
c=$(cd "$(dirname "$0")" && pwd); app=$1; out=$2; w=$(mktemp -d); s=$w/s; m=$w/m; mkdir -p "$s/.background" "$m"
ditto "$app" "$s/Turnaround.app"; ln -s /Applications "$s/Applications"
cp "$c/cover.tiff" "$s/.background/"; cp "$c/DS_Store" "$s/.DS_Store"; cp "$c/../Keyhole.icns" "$s/.VolumeIcon.icns"
hdiutil create -quiet -volname Turnaround -srcfolder "$s" -fs HFS+ -format UDRW "$w/rw.dmg"
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$m" "$w/rw.dmg"
xattr -wx com.apple.FinderInfo 0000000000000000040000000000000000000000000000000000000000000000 "$m" # the disk has an icon of its own
rm -rf "$m/.fseventsd"; hdiutil detach -quiet "$m"
rm -f "$out"; hdiutil convert -quiet "$w/rw.dmg" -format ULFO -o "$out"; rm -rf "$w"
