#!/bin/bash
# Builds the Release app and packs it into the installer disk image the website links to:
# a window with Dropbite.app and a shortcut to Applications, to drag one onto the other.
#
#   ./Scripts/make-dmg.sh            writes build/Dropbite.dmg
#
# To publish it, attach it to a release under the name Dropbite.dmg:
#   gh release upload v1.0.0 build/Dropbite.dmg --clobber
# The website's download button always fetches the latest release's Dropbite.dmg.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild -project Dropbite.xcodeproj -scheme Dropbite -configuration Release \
  -derivedDataPath build/release build | grep -E "error:|\*\* BUILD" || true

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
cp -R build/release/Build/Products/Release/Dropbite.app "$stage/"
ln -s /Applications "$stage/Applications"

rm -f build/Dropbite.dmg
hdiutil create -quiet -volname Dropbite -srcfolder "$stage" -fs HFS+ -format UDZO -ov build/Dropbite.dmg
echo "Wrote build/Dropbite.dmg"
