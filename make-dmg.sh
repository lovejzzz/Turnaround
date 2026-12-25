#!/bin/bash
# Makes work/Turnaround-<version>.dmg: the app with its tools inside, so the other Mac needs nothing else.
#   ./make-dmg.sh "Developer ID Application: …"     (without a name: signed for this Mac only)
# work/tools holds what is packed; it is put together by hand and is not in the repository:
#   bin/ffmpeg, bin/ffprobe   built for macOS 14 with static lame, opus, ogg, vorbis and dav1d, not the ones from Homebrew
#   bin/deno                  from github.com/denoland/deno
#   python/                   from github.com/astral-sh/python-build-standalone (3.13), with requirements.txt in site-packages
set -euo pipefail
cd "$(dirname "$0")"
who=${1:--}; stamp=--timestamp; [ "$who" != - ] || stamp=--timestamp=none
for t in bin/ffmpeg bin/ffprobe bin/deno python/bin/python3.13; do [ -x "work/tools/$t" ] || { echo "work/tools/$t is missing"; exit 1; }; done
bash build.sh
v=$(plutil -extract CFBundleShortVersionString raw work/Turnaround.app/Contents/Info.plist)
rm -rf work/dmg; mkdir -p work/dmg
app=work/dmg/Turnaround.app; tools=$app/Contents/Resources/tools
ditto work/Turnaround.app "$app"; ditto work/tools "$tools"
# compiled now and never checked again: Python must not write into a signed app
lib=$tools/python/lib/python3.13
find "$tools" -name __pycache__ -type d -prune -exec rm -rf {} +
"$tools/python/bin/python3.13" -I -m compileall -q -j 0 --invalidation-mode unchecked-hash -s "$PWD/$lib" -p python "$lib" >/dev/null || true
xattr -cr "$app"
cat > work/jit.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>com.apple.security.cs.allow-jit</key><true/><key>com.apple.security.cs.allow-unsigned-executable-memory</key><true/></dict></plist>
P
find "$tools" -type f \( -name '*.so' -o -name '*.dylib' -o -perm +111 \) -print0 | while IFS= read -r -d '' f; do
 if file -b "$f" | grep -q Mach-O; then printf '%s\0' "$f"; fi
done > work/code.list
xargs -0 codesign -f -s "$who" --options runtime $stamp < work/code.list 2>/dev/null
codesign -f -s "$who" --options runtime $stamp --entitlements work/jit.plist "$tools/bin/deno" "$tools/python/bin/python3.13" 2>/dev/null
codesign -f -s "$who" --options runtime $stamp "$app"
codesign --verify --deep --strict "$app"
ln -s /Applications work/dmg/Applications
rm -f "work/Turnaround-$v.dmg"
hdiutil create -quiet -volname Turnaround -srcfolder work/dmg -fs HFS+ -format ULFO "work/Turnaround-$v.dmg"
[ "$who" = - ] || codesign -s "$who" --timestamp "work/Turnaround-$v.dmg"
rm -rf work/dmg work/jit.plist work/code.list
ls -lh "work/Turnaround-$v.dmg"
