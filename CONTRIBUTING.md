# Contributing to Dropbite

Thanks for helping. Dropbite is small on purpose: one panel, three kinds of items,
no network. Changes that keep it that way are the easiest to merge.

## Getting set up

You need macOS 13 or later and Xcode 16 or later (the project uses folder-synced groups).

```bash
git clone https://github.com/ArslanYM/Dropbite.git
cd dropbite
xcodebuild -project Dropbite.xcodeproj -scheme Dropbite -configuration Debug -derivedDataPath build build
xcodebuild -project Dropbite.xcodeproj -scheme Dropbite -derivedDataPath build test
open build/Build/Products/Debug/Dropbite.app
```

Or open `Dropbite.xcodeproj` in Xcode and press ⌘R. There are no dependencies to fetch.

### Developing without touching your own history

Set `DROPBITE_HOME` to keep the database, blobs and caches in a throwaway folder, and
pass defaults on the command line to point Dropbite at a test screenshot folder:

```bash
DROPBITE_HOME=/tmp/dropbite-dev build/Build/Products/Debug/Dropbite.app/Contents/MacOS/Dropbite \
  -screenshotFolderOverride /tmp/dropbite-dev/shots -clipboardCapturePaused YES
```

## Where things live

| Folder | Contents |
| --- | --- |
| `Dropbite/App/` | Entry point, app delegate, menu bar item, hotkey, settings |
| `Dropbite/Panel/` | The `NSPanel`, key map, selection, grid navigation, drag and drop |
| `Dropbite/Views/` | SwiftUI views for the panel and Preferences |
| `Dropbite/Services/` | `ScreenshotWatcher`, `ClipboardWatcher`, `OCRService`, `ThumbnailService`, `BlobStore`, `DropbiteCore` |
| `Dropbite/Storage/` | SQLite wrapper, schema and queries |
| `Dropbite/Models/` | Item types, day grouping, expiry policy, localization helper |
| `DropbiteTests/` | Unit and end-to-end tests |

New files are picked up automatically; you do not need to edit the project file.

## Ground rules

- **No network code.** No analytics, update checks or remote resources. This is the
  project's main promise; see [PRIVACY.md](PRIVACY.md).
- **No heavy dependencies.** Dropbite uses only Apple frameworks and the system SQLite.
- **Never modify the user's files.** Screenshots are indexed, not moved, renamed or deleted.
- **Stay off the main thread** for file access, OCR, thumbnails and database queries.
  Database work goes through the `ItemStore` actor.
- **No new timers.** The only periodic work is the clipboard poll. Piggyback on it
  (see `ClipboardWatcher.onHousekeeping`) or react to events.
- **Localize every user-facing string** with `L("English text")`, then run
  `./Scripts/update-strings.sh` to refresh `en.lproj/Localizable.strings`.
- **Label controls for VoiceOver** and check new UI in both light and dark mode.
- **Add tests** for logic changes. Put rules in pure types (like `PanelKeyMap` or
  `ScreenshotMatcher`) so they can be tested without UI.

## Adding a character

Characters are drawn in code, in `Dropbite/Views/BuddyArt.swift`. Add a case to `BuddyKind`
(`Dropbite/Models/Buddy.swift`) with a name and species, and give it a palette: body, shade,
belly, one extra color, an outline (a dark tone of the body, not black) and an iris.

Every character is seen from the side, facing left, and shares one skeleton: an upper
and a lower jaw that turn around a hinge. Describe yours in `BuddyRig.of`: the hinge, the
outline of each jaw as a list of points (a smooth curve is drawn through them), how far
each jaw turns, where the eye is, and the teeth. Then add your case to the switches for
what is around the jaws: `behind` (tail, wings, far legs), `bodyParts`, `headBack` (horns,
far ear), `headMarkings`, `headFront` and `front` (arms, fins). Draw with the `piece`
helper, which adds the outline and the shaded side. The eyes, blink, chewing and turning
around are shared, so a new character gets them for free. Keep the design your own: no
characters from games, films or other apps.

Run `./Scripts/make-demo-video.sh` and look at `docs/assets/buddies-light.png` to check
it in every mood, and at the small one on the right to check it still reads at menu size.

## Schema changes

Append a new migration to `Schema.migrations`. Never edit an existing one: users
already have databases created by it.

## Screenshots and the demo video

The images and videos in `docs/assets/` (used by the README and the website in
`docs/index.html`) are rendered from the real views with sample data:

```bash
./Scripts/make-demo-video.sh   # needs ffmpeg; takes a few minutes
```

The script also redraws the app icon. The video has captions and no sound. The scripted session, with its captions, is `testRecordDemoFrames` in
`DropbiteTests/PanelSnapshotTests.swift`.

## Pull requests

1. Open an issue first for anything larger than a bug fix, so we can agree on the approach.
2. Keep each pull request to one change.
3. Run the tests and go through the relevant parts of [docs/TESTING.md](docs/TESTING.md).
4. Describe what changed and how you checked it.

By contributing you agree that your work is released under the [MIT License](LICENSE)
and that you will follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Releasing

The website's download button fetches `Dropbite.dmg` from the latest release, so every
release needs that file under exactly that name:

```bash
./Scripts/make-dmg.sh
gh release upload <tag> build/Dropbite.dmg --clobber
```
