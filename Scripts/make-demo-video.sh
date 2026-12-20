#!/bin/bash
# Renders the demo video and screenshots used by the website and the README.
#
# The buddy and the panel in the frames are the app's real SwiftUI views, driven by a
# scripted session in DropbiteTests/PanelSnapshotTests.swift with sample data. The desktop
# around them is drawn by the test. Nothing is recorded from your screen, and your own
# clipboard and screenshots are not involved.
#
# The voice is the macOS `say` command, so the narration is made on this Mac as well.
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

  # Speak each caption with the built-in macOS voice and place it at its cue time.
  inputs=(); filter=""; index=0
  while IFS=$'\t' read -r time text; do
    [ -n "$text" ] || continue
    say -v Samantha -r 172 -o "$frames/cue-$index.aiff" "${text//Dropbite/Drop bite}"
    inputs+=(-i "$frames/cue-$index.aiff")
    delay=$(awk -v t="$time" 'BEGIN { printf "%d", t * 1000 + 250 }')
    filter+="[$((index + 1)):a]adelay=${delay}:all=1[a$index];"
    index=$((index + 1))
  done < "$frames/cues.txt"
  mix=""; for ((i = 0; i < index; i++)); do mix+="[a$i]"; done
  filter+="${mix}amix=inputs=${index}:normalize=0,volume=1.25[voice]"

  ffmpeg -loglevel error -y -f concat -safe 0 -i "$frames/frames.txt" "${inputs[@]}" \
    -filter_complex "[0:v]fps=30,scale=1520:-2:flags=lanczos,format=yuv420p[video];$filter" \
    -map "[video]" -map "[voice]" -c:v libx264 -preset slow -crf 21 -c:a aac -b:a 112k \
    -movflags +faststart "docs/assets/dropbite-demo-$theme.mp4"
  # The poster is the moment just before the file is eaten.
  ffmpeg -loglevel error -y -ss "$(awk -F'\t' 'NR == 4 { print $1 - 0.3 }' "$frames/cues.txt")" \
    -i "docs/assets/dropbite-demo-$theme.mp4" -frames:v 1 -q:v 3 "docs/assets/dropbite-demo-$theme-poster.jpg"
done
cp "$work"/panel-*.png "$work"/buddies-*.png "$work"/preferences.png docs/assets/
for file in "$work"/stage-*.png; do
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
echo "Wrote the demo videos, screenshots and app icon"
