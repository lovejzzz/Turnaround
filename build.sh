#!/bin/bash
# Builds work/Turnaround.app. install.sh calls this.
set -eu
cd "$(dirname "$0")"
v=$(grep -o "ShortVersionString='[0-9.]*" build.sh | cut -d\' -f2)
grep -qF "version:\"$v\"" About.swift || { echo "About.swift has no notes for $v"; exit 1; }
d=work/Turnaround.app/Contents
mkdir -p "$d/MacOS" "$d/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 main.swift Player.swift Cinema.swift Library.swift Hardware.swift Remote.swift Flight.swift Film.swift Parts.swift Places.swift Carrier.swift Crate.swift Cabinet.swift Grain.swift Media.swift Playlists.swift Edit.swift EditTape.swift Ask.swift Rack.swift Keys.swift Screws.swift Choose.swift About.swift Update.swift SlowHD/*.swift -o "$d/MacOS/Turnaround"
mkdir -p "$d/Resources/marks"; cp marks/*.png "$d/Resources/marks/"
mkdir -p "$d/Resources/scenes" "$d/Resources/loops"
for n in 2 3 4 6 7 8 13 14 15 17 21 22; do
 cp "scenes/$((n-1)).png" "$d/Resources/scenes/"
 cp "loops/$n.mp4" "$d/Resources/loops/"
done
for n in 0 4 8 9 10 11; do rm -f "$d/Resources/scenes/$n.png"; done
bash make-posters.sh "$d/Resources/posters"
rm -rf "$d/Resources/dials"; mkdir -p "$d/Resources/dials"; cp dials/*.png dials/*.jpg "$d/Resources/dials/"; rm -f "$d/Resources/dials/"Rack*.png "$d/Resources/dials/"Plate*.jpg # the pictures of the old style window and panels
rm -rf "$d/Resources/media"; cp -R media "$d/Resources/media"; rm -f "$d/Resources/media/"r*.pack # the cases of the old style window
rm -rf "$d/Resources/cabinet"; cp -R cabinet "$d/Resources/cabinet"
rm -rf "$d/Resources/boards"; cp -R boards "$d/Resources/boards"
cp fresh.py quick.py library.py listing.py runner.py engine.py youtube.py Keyhole.icns "$d/Resources/"
python3 - <<'PY'
import plistlib
plistlib.dump(dict(CFBundleName='Turnaround',CFBundleIdentifier='local.tianxing.spotdlmac',CFBundleExecutable='Turnaround',CFBundleIconFile='Keyhole',CFBundlePackageType='APPL',CFBundleDocumentTypes=[dict(CFBundleTypeName='Audio',CFBundleTypeRole='Viewer',LSHandlerRank='Alternate',LSItemContentTypes=['public.audio','org.xiph.ogg-audio','org.xiph.flac']),dict(CFBundleTypeName='Video',CFBundleTypeRole='Viewer',LSHandlerRank='Alternate',LSItemContentTypes=['public.movie','org.matroska.mkv','org.webmproject.webm'])],CFBundleVersion='79',CFBundleShortVersionString='1.76',LSMinimumSystemVersion='14.0',CFBundleDevelopmentRegion='en',NSHighResolutionCapable=True),open('work/Turnaround.app/Contents/Info.plist','wb'))
PY
codesign -fs - work/Turnaround.app
