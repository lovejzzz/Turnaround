#!/bin/bash
# ./notarize.sh Some.app|Some.dmg: Apple checks it, and the ticket is attached, so it opens on every Mac, also without internet.
# The Apple login is in the keychain, put there once:  xcrun notarytool store-credentials turnaround --team-id <team>
set -euo pipefail
f=$1; p=${NOTARY:-turnaround}; w=$(mktemp -d); trap 'rm -rf "$w"' EXIT; send=$f
case $f in *.app) send=$w/$(basename "$f" .app).zip; ditto -c -k --keepParent "$f" "$send";; esac
echo "Apple is checking $(basename "$f") …"
xcrun notarytool submit "$send" --keychain-profile "$p" --wait --timeout 1h --output-format json > "$w/answer" || true
state=$(plutil -extract status raw "$w/answer" 2>/dev/null || true)
if [ "$state" != Accepted ]; then
 echo "Not notarized: ${state:-no answer}"; cat "$w/answer"; echo
 id=$(plutil -extract id raw "$w/answer" 2>/dev/null) && xcrun notarytool log "$id" --keychain-profile "$p" || true
 exit 1
fi
xcrun stapler staple -q "$f"; xcrun stapler validate -q "$f"; echo "Notarized: $(basename "$f")"
