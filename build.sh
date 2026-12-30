#!/bin/bash
# Builds "Family Recorder.app" and puts it in /Applications. Signed with this Mac's Apple Development certificate, so
# macOS remembers the microphone permission between builds. FAMILY_SITE, or a file site.txt, says where recordings are sent;
# without either they stay on the Mac.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release --product FamilyRecorder
APP="build/Family Recorder.app"
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/FamilyRecorder" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
SITE="${FAMILY_SITE:-$(cat site.txt 2>/dev/null || true)}"
[ -z "$SITE" ] || plutil -insert FamilySite -string "$SITE" "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/voices.py "$APP/Contents/Resources/"
ID="${SIGN_ID:-$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')}"
codesign --force --sign "${ID:--}" --timestamp=none "$APP"
[ "${1:-}" = "--no-install" ] && exit
if pgrep -xq FamilyRecorder; then echo "Family Recorder is open. Quit it first (it saves what it is recording)."; exit 1; fi
rm -rf "/Applications/Family Recorder.app" && cp -R "$APP" /Applications/
echo "Installed."
