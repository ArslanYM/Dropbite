#!/bin/bash
# Renders the demo video and screenshots used by the website and the README.
#
# The buddy and the panel in the frames are the app's real SwiftUI views, driven by a
# scripted session in DropbiteTests/PanelSnapshotTests.swift with sample data. The desktop
# around them is drawn by the test. Nothing is recorded from your screen, and your own
# clipboard and screenshots are not involved.
#
# Requires ffmpeg (brew install ffmpeg). Run from anywhere:
#   ./Scripts/make-demo-video.sh
set -euo pipefail
cd "$(dirname "$0")/.."

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

TEST_RUNNER_DROPBITE_SNAPSHOT_DIR="$work" xcodebuild test \
  -project Dropbite.xcodeproj -scheme Dropbite -derivedDataPath build \
  -only-testing:DropbiteTests/PanelSnapshotTests | grep -E "Test Case|\*\* TEST" || true

mkdir -p docs/assets
for theme in light dark; do
  frames="$work/frames-$theme"

  # No sound: the captions in the frames say what is happening.
  ffmpeg -loglevel error -y -f concat -safe 0 -i "$frames/frames.txt" \
    -vf "fps=30,scale=1520:-2:flags=lanczos,format=yuv420p" \
    -c:v libx264 -preset slow -crf 21 -an -movflags +faststart "docs/assets/dropbite-demo-$theme.mp4"
  # The poster is the moment just before the file is eaten.
  ffmpeg -loglevel error -y -ss "$(awk -F'\t' 'NR == 3 { print $1 - 2.6 }' "$frames/cues.txt")" \
    -i "docs/assets/dropbite-demo-$theme.mp4" -frames:v 1 -q:v 3 "docs/assets/dropbite-demo-$theme-poster.jpg"
done
# Only what the website and the README show.
cp "$work"/panel-*.png "$work"/buddies-light.png docs/assets/
rm -f docs/assets/panel-search-dark.png
for file in "$work"/stage-feed-*.png; do
  sips -Z 1600 "$file" --out "docs/assets/$(basename "$file")" >/dev/null
done
# The single characters are shown small on the website, so half size is plenty.
for file in "$work"/buddy-*.png; do
  sips -Z 240 "$file" --out "docs/assets/$(basename "$file")" >/dev/null
done

# The app icon is the buddy too.
icons=Dropbite/Resources/Assets.xcassets/AppIcon.appiconset
for size in 16 32 64 128 256 512 1024; do
  sips -Z "$size" "$work/app-icon.png" --out "$icons/icon_$size.png" >/dev/null
done
sips -Z 256 "$work/app-icon.png" --out docs/assets/icon.png >/dev/null

# A short loop for the README, which cannot play video: the file being dragged and eaten.
start="$(awk -F'\t' 'NR == 2 { print $1 }' "$work/frames-light/cues.txt")"
end="$(awk -F'\t' 'NR == 4 { print $1 }' "$work/frames-light/cues.txt")"
ffmpeg -loglevel error -y -ss "$start" -to "$end" -i docs/assets/dropbite-demo-light.mp4 \
  -vf "fps=12,scale=760:-2:flags=lanczos,split[a][b];[a]palettegen=max_colors=128[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" \
  docs/assets/dropbite-demo.gif
echo "Wrote the demo videos, screenshots and app icon"
