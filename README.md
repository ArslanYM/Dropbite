<div align="center">

<img src="docs/assets/icon.png" width="128" alt="Dropbite icon: Rex the dinosaur with his mouth open">

# Dropbite

**A hungry little buddy for your Mac.**

Drag a file, a link, a picture or some text to it. It opens its mouth, eats it,<br>
and keeps it sorted next to your screenshots and everything you copy.

[Website](https://arslanym.github.io/Dropbite/) &nbsp;·&nbsp;
[Download for Mac](https://github.com/ArslanYM/Dropbite/releases/latest/download/Dropbite.dmg) &nbsp;·&nbsp;
[Privacy](PRIVACY.md) &nbsp;·&nbsp;
[Contributing](CONTRIBUTING.md)

<img src="docs/assets/dropbite-demo.gif" width="760" alt="A file is dragged across the desktop to the buddy, which opens its mouth and eats it">

Free and open source (MIT). No account, no telemetry, no network calls.<br>
macOS 13 or later, Apple silicon and Intel.

</div>

## Pick your buddy

<div align="center">
<table>
  <tr>
    <td align="center"><img src="docs/assets/buddy-dino-open.png" width="112" alt="Rex"><br><b>Rex</b><br><sub>dinosaur</sub></td>
    <td align="center"><img src="docs/assets/buddy-dragon-open.png" width="112" alt="Ember"><br><b>Ember</b><br><sub>dragon</sub></td>
    <td align="center"><img src="docs/assets/buddy-frog-open.png" width="112" alt="Pip"><br><b>Pip</b><br><sub>frog</sub></td>
    <td align="center"><img src="docs/assets/buddy-shark-open.png" width="112" alt="Finn"><br><b>Finn</b><br><sub>shark</sub></td>
    <td align="center"><img src="docs/assets/buddy-cat-open.png" width="112" alt="Mochi"><br><b>Mochi</b><br><sub>cat</sub></td>
    <td align="center"><img src="docs/assets/buddy-monster-open.png" width="112" alt="Gulp"><br><b>Gulp</b><br><sub>monster</sub></td>
  </tr>
</table>
</div>

The buddy sits on top of your windows, on every desktop. Start dragging anything,
anywhere, and it notices: it turns to face what you carry and its jaws open wider as
you come closer. Drop, and it chews and smiles. Click it to open the panel, drag it to
move it, right-click it for the menu. It comes in three sizes, and the panel takes its
accent color from the character you pick.

## What it does

| | |
| --- | --- |
| **Eats what you drop** | Files, folders, images, text and links. What you feed it is pinned and never expires. |
| **Sorts it for you** | Links, Files, Images, Notes and Screenshots each get their own group. Links to the same site stay together. |
| **Collects screenshots** | New screenshots and recordings show up as soon as macOS saves them, grouped by day. The files are never moved or deleted. |
| **Reads your screenshots** | Text in every screenshot is recognized on your Mac, so you can find one by a word that appears in it. |
| **Remembers what you copy** | Text, links, images and files, 500 items by default, duplicates merged. |
| **Keeps passwords out** | Anything a password manager marks as concealed is never read. You can pause capture or ignore apps. |
| **Gives things back** | Press Return to copy, ⌘Return to paste into the app you were using, or drag items out like in Finder. |
| **Cleans up** | Clipboard entries expire after 7 days and screenshot entries after 30. Both are configurable. |
| **Stays quiet** | No Dock icon and about 0% CPU when idle. |

## Screenshots

| Screenshot inbox | Search inside screenshots |
| --- | --- |
| ![Screenshots grouped by day](docs/assets/panel-screenshots-light.png) | ![Search results for a word inside a screenshot](docs/assets/panel-search-light.png) |

| What you fed it, sorted | Clipboard history |
| --- | --- |
| ![Pinned items grouped into links, files and notes](docs/assets/panel-pinned-dark.png) | ![Clipboard history](docs/assets/panel-clipboard-dark.png) |

<sub>The images and the [video](https://arslanym.github.io/Dropbite/) show the app's
real views with sample data on a drawn desktop. They are made by
`./Scripts/make-demo-video.sh` and are not recordings of anyone's screen.</sub>

## Install

**Download.** Get [Dropbite.dmg](https://github.com/ArslanYM/Dropbite/releases/latest/download/Dropbite.dmg), open it and drag Dropbite to Applications.

The app is not notarized yet, so macOS blocks the first launch. To allow it once:

1. Double-click Dropbite. macOS says it cannot be opened. Click **Done**.
2. Open **System Settings → Privacy & Security** and scroll to the message about Dropbite.
3. Click **Open Anyway** and confirm.

Or run `xattr -dr com.apple.quarantine /Applications/Dropbite.app` in Terminal.

**Or build it yourself.** You need Xcode 16 or later. There are no dependencies.

```bash
git clone https://github.com/ArslanYM/Dropbite.git
cd dropbite
xcodebuild -project Dropbite.xcodeproj -scheme Dropbite -configuration Release -derivedDataPath build build
cp -R build/Build/Products/Release/Dropbite.app /Applications/
open /Applications/Dropbite.app
```

On first launch the buddy appears in the bottom right corner of your screen and a tray
icon appears in the menu bar.

### Permissions

| Permission | Why | Needed |
| --- | --- | --- |
| Files and Folders → Desktop (or your screenshot folder) | To list new screenshots | For the inbox |
| Accessibility | ⌘Return sends ⌘V to the frontmost app | Only for ⌘Return |
| Notifications | A banner for new screenshots | Optional |

Dropbite does not need Screen Recording permission. It watches the folder, not the screen.

## Keyboard shortcuts

| Key | Action |
| --- | --- |
| ⌥Space | Open or close the panel (configurable) |
| Type | Search everything |
| ← ↑ → ↓ | Move the selection (⇧ extends it) |
| Return | Copy the selection and close |
| ⌘Return | Paste the selection into the frontmost app |
| ⌘C | Copy and keep the panel open |
| Space | Quick Look (while the search field is empty) |
| ⌘P | Pin or unpin |
| ⌫ | Remove an unpinned item (⌘⌫ while searching) |
| ⌘-click, ⇧-click, ⌘A | Select several items |
| Tab, ⌘1 ⌘2 ⌘3 | Switch between Screenshots, Clipboard and Pinned |
| ⌘, | Preferences |
| Escape | Close |

## Privacy

Everything stays on your Mac. Dropbite makes no network calls at all.

| What | Where |
| --- | --- |
| Database: metadata, recognized text, clipboard history | `~/Library/Application Support/Dropbite/dropbite.sqlite` |
| Clipboard images and kept copies | `~/Library/Application Support/Dropbite/blobs/` |
| Thumbnails, regenerated when needed | `~/Library/Caches/Dropbite/thumbnails/` |

[PRIVACY.md](PRIVACY.md) lists exactly what is and is not stored.

## Development

```bash
# Build and run
xcodebuild -project Dropbite.xcodeproj -scheme Dropbite -configuration Debug -derivedDataPath build build
open build/Build/Products/Debug/Dropbite.app

# Test
xcodebuild -project Dropbite.xcodeproj -scheme Dropbite -derivedDataPath build test
```

Or open `Dropbite.xcodeproj` in Xcode and press ⌘R or ⌘U. The checklist for what
automated tests cannot reach (hotkey, drag and drop, pasting, permissions) is in
[docs/TESTING.md](docs/TESTING.md). To add a character, see
[CONTRIBUTING.md](CONTRIBUTING.md#adding-a-character).

<details>
<summary><b>Project structure</b></summary>

```
Dropbite/
  App/        entry point, app delegate, menu bar item, the buddy's window, hotkey, settings
  Panel/      NSPanel, key map, selection, grid navigation, drag and drop
  Views/      SwiftUI views for the buddy, the panel and Preferences
  Services/   ScreenshotWatcher, ClipboardWatcher, OCRService, ThumbnailService, BlobStore, DropbiteCore
  Storage/    SQLite wrapper, schema, queries
  Models/     item types, characters, day and kind grouping, expiry policy
  Resources/  asset catalog, en.lproj/Localizable.strings
DropbiteTests/   unit and end-to-end tests
Config/       Info.plist additions
Scripts/      demo video, screenshot and app icon renderer; installer disk image; strings extractor
docs/         website, manual test checklist, screenshots
```

</details>

<details>
<summary><b>Defaults and design decisions</b></summary>

Most of these can be changed in Preferences.

**Behavior**

- The buddy is shown by default, as Rex, medium size, in the bottom right corner. It
  remembers where you drag it and moves back on screen if a display goes away.
- Drags are noticed through the system drag pasteboard's change count, which needs no
  permission. Dropbite reads what is being dragged only when it is dropped on the buddy.
- Hotkey: ⌥Space. The panel opens next to the buddy, or at the cursor if the buddy is hidden.
- Clicking the menu bar icon opens the panel; right-click or ⌃-click opens the menu.
- Clicking outside the panel closes it. You can also drop onto the menu bar icon: the
  panel opens and stays open for the drop.
- Space opens Quick Look and ⌫ removes an item only while the search field is empty,
  because otherwise they are needed for typing. ⌘⌫ removes while searching.
- Search covers all three tabs at once, newest first. Every word you type must match,
  and the last word may be a prefix.
- A dropped list of addresses becomes one link each.
- Clipboard: 500 items, 7-day expiry. Screenshots: 30-day expiry.
- Clipboard check: every 0.5 s, slowing to 2 s after two minutes without activity, and
  stopped while paused.
- Clipboard images up to 20 MB are stored in full; larger ones as a reduced preview.
  Text longer than one million characters is skipped rather than cut.
- When a copy contains both text and a picture of that text (spreadsheets do this),
  the text is stored.
- On first launch Dropbite indexes screenshots from the last 30 days. They are not
  counted as new in the badge.
- A screenshot you remove from the inbox stays removed, even though its file still exists.
- Dropped items are pinned. If you unpin one, it expires on the clipboard schedule.
- Files are stored as links. "Keep a Copy" stores the file itself, for single files and folders.
- Appearance follows the system, with Light and Dark overrides. With Reduce Motion on,
  the looping animations stop.

**Technical**

- Swift (Swift 5 language mode), SwiftUI views inside AppKit windows, no third-party dependencies.
- The characters are drawn in code from vector shapes, so they are sharp at every size.
- SQLite through the built-in C API, with an FTS5 index for search. All queries run on an actor.
- Text recognition with Apple's Vision framework, on-device.
- Global hotkey through Carbon's `RegisterEventHotKey`, which needs no permission.
- Folder watching with `DispatchSource`; nothing runs until the folder changes.
- The buddy and the panel are non-activating `NSPanel`s, so the app you were using stays frontmost.
- Not sandboxed: Dropbite reads your screenshot folder and sends ⌘V for ⌘Return.
  Signed ad hoc, no developer account needed.
- The Xcode project uses folder-synced groups (Xcode 16+): new files need no project edits.
- Strings go through `L("…")`; `Scripts/update-strings.sh` regenerates the English base file.

</details>

<details>
<summary><b>How it differs from drag-only shelf apps</b></summary>

| | Drag-only shelf | Dropbite |
| --- | --- | --- |
| How items arrive | You drag each one in | Drag onto the buddy; screenshots and copies arrive by themselves |
| Sorting | One pile | Links, files, images and notes in their own groups |
| Screenshots | Not handled | Inbox with day groups; originals stay in place |
| Finding things | Scan the shelf by eye | Full-text search, including the text inside screenshots |
| Clipboard | Not handled | Searchable history that skips passwords |
| Lifetime | Until you clear the shelf | Unpinned items expire; pinned items stay |
| Your files | Often moved onto the shelf | Never moved; links by default, optional copy |

If all you want is a place to hold a file mid-drag, a shelf app is the simpler tool.
Dropbite is for getting back to something you saw, copied or captured a while ago.

</details>

## Roadmap

- [ ] Signed and notarized releases, and a Homebrew cask
- [ ] More characters, and a way to add your own
- [ ] Drag things back out of the buddy without opening the panel
- [ ] Translations (the string table is ready; English is the base)
- [ ] Paste as plain text, and paste several items in sequence
- [ ] Rules for the inbox, such as auto-pinning screenshots that contain certain text
- [ ] Optional encryption of the database at rest
- [ ] Shortcuts and AppleScript actions

Dropbite will not add accounts, sync through a server, analytics, or anything else
that sends your data off your Mac.

## License

[MIT](LICENSE). See also the [Code of Conduct](CODE_OF_CONDUCT.md).
