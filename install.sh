#!/bin/bash
# Builds Turnaround and puts it in Applications.
#   ./install.sh                  installs in /Applications
#   ./install.sh ~/Applications   installs in another folder
# Run it again after "git pull" to update.
set -euo pipefail
cd "$(dirname "$0")"
stop(){ printf '\n%s\n' "$1" >&2; exit 1; }

[ "$(uname -s)" = Darwin ] && [ "$(uname -m)" = arm64 ] || stop "Turnaround needs a Mac with Apple silicon (M1 or later)."
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || stop "Turnaround needs macOS 14 or later."
xcode-select -p >/dev/null 2>&1 && xcrun --find swiftc >/dev/null 2>&1 || stop "Apple's Command Line Tools are missing. Install them with:  xcode-select --install"
missing=""
for tool in ffmpeg ffprobe uv deno; do [ -x "/opt/homebrew/bin/$tool" ] || missing="$missing $tool"; done
[ -z "$missing" ] || stop "Missing:$missing. Install with Homebrew (https://brew.sh):  brew install ffmpeg uv deno"

apps=${1:-/Applications}; mkdir -p "$apps"; apps=$(cd "$apps" && pwd)
[ -w "$apps" ] || stop "You can't write to $apps. Try:  ./install.sh ~/Applications"
app="$apps/Turnaround.app"

echo "1/3  Setting up the download tools"
tools="$HOME/Library/Application Support/Turnaround/runtime"
[ -x "$tools/bin/python" ] || /opt/homebrew/bin/uv venv --quiet --python 3.13 "$tools"
/opt/homebrew/bin/uv pip install --quiet --python "$tools/bin/python" -r requirements.txt

echo "2/3  Building the app (this takes a minute or two)"
bash build.sh
codesign --verify --strict work/Turnaround.app

echo "3/3  Installing in $apps"
running(){ pgrep -f "^$app/Contents/MacOS/Turnaround" || true; }
pid=$(running)
if [ -n "$pid" ]; then
  if pgrep -P "$pid" >/dev/null; then stop "Turnaround is busy, perhaps with a download. Quit it and run this again."; fi
  kill -TERM "$pid"
  for _ in $(seq 50); do [ -n "$(running)" ] || break; sleep 0.1; done
  [ -z "$(running)" ] || stop "Turnaround is still open. Quit it and run this again."
fi
new="$apps/.Turnaround-new.app"
rm -rf "$new"; ditto work/Turnaround.app "$new"
rm -rf "$app"; mv "$new" "$app"
codesign --verify --strict "$app"
echo; echo "Done. Open Turnaround from $apps."
