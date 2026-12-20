# Dropbite

**A hungry little buddy for your Mac.** Dropbite puts a small character on your screen.
Drag a file, a link, a picture or some text to it and it opens its mouth, eats it, and
keeps it sorted. It also collects your recent screenshots and everything you copy, in
one searchable panel that opens beside it.

![A file being dragged to the buddy, which has its mouth open](docs/assets/stage-feed-light.png)

![The five characters](docs/assets/buddies-light.png)

Dropbite is free, MIT-licensed and fully local. It has no account, no license keys,
no telemetry and no network calls.

![The screenshot inbox, grouped by day](docs/assets/panel-screenshots-light.png)

| Clipboard history | Search inside screenshots |
| --- | --- |
| ![Clipboard tab](docs/assets/panel-clipboard-dark.png) | ![Search results](docs/assets/panel-search-light.png) |

| Pinned items | Preferences |
| --- | --- |
| ![Pinned tab](docs/assets/panel-pinned-dark.png) | ![Preferences](docs/assets/preferences.png) |

**Website:** <https://arslanym.github.io/ledge/> (the source is [docs/index.html](docs/index.html),
served by GitHub Pages from `/docs`). **Narrated tour:** [light](docs/assets/dropbite-demo-light.mp4)
and [dark](docs/assets/dropbite-demo-dark.mp4), under a minute, with captions.

<sub>The images and the video show the app's real views with sample data on a drawn
desktop, and the voice is the macOS `say` command. All of it is made by
`./Scripts/make-demo-video.sh` (see [CONTRIBUTING.md](CONTRIBUTING.md#screenshots-and-the-demo-video)).
They are not recordings of anyone's screen.</sub>

## Features

- **The buddy.** A character that stays on top of your windows, on every desktop. The
  moment you start dragging anything, anywhere, it notices: its eyes follow what you
  carry and its mouth opens wider as you come closer. Drop, and it chews and smiles.
  Click it to open the panel, drag it to move it, right-click it for the menu.
- **Five characters.** Rex the dinosaur, Ember the dragon, Pip the frog, Finn the shark
  and Mochi the cat, in three sizes. The panel takes its accent color from the one you pick.
- **Sorted for you.** What you feed the buddy is sorted into Links, Files, Images, Notes
  and Screenshots. Links to the same site stay together and share a color; a dropped
  list of addresses becomes one link each.
- **Screenshot inbox.** New screenshots and screen recordings appear in the panel as
  soon as macOS saves them, grouped into Today, Yesterday, Earlier this week and Earlier.
  Dropbite only indexes the files: it never moves, renames or deletes them.
- **Search inside screenshots.** Every screenshot is read on-device with Apple's Vision
  framework, so you can find one by a word that appears in it.
- **Clipboard history.** Text, rich text (as plain text), links, images and files, up
  to 500 items by default, with duplicates merged.
- **Passwords stay out.** Anything a password manager marks as concealed or transient
  is never read. You can also pause capture or ignore specific apps.
- **Pinned items.** Drag files, folders, images, text or links onto the buddy, the
  panel or the menu bar icon. Pinned items never expire. Files are stored as links; "Keep a Copy"
  stores the file itself for things that might move.
- **Drag out like Finder.** Drag one or several items into any app. Dragging copies and
  never moves the original.
- **Keyboard first.** One hotkey opens the panel; type to search, arrows to move,
  Return to copy, ⌘Return to paste straight into the app you were using.
- **Cleans up after itself.** Clipboard entries expire after 7 days and screenshot
  entries after 30 (both configurable). The screenshot files are left alone.
- **Quiet.** No Dock icon, about 0% CPU when idle (the buddy only blinks every few
  seconds), and no background work beyond a clipboard check that slows down when you
  are away.

### Keyboard shortcuts

| Key | Action |
| --- | --- |
| ⌥Space | Open or close Dropbite (configurable) |
| Type | Search everything |
| ← ↑ → ↓ | Move the selection (⇧ extends it) |
| Return | Copy the selection and close |
| ⌘Return | Paste the selection into the frontmost app |
| ⌘C | Copy the selection and keep the panel open |
| Space | Quick Look (while the search field is empty) |
| ⌘P | Pin or unpin |
| ⌫ | Remove an unpinned item (⌘⌫ while searching) |
| ⌘-click, ⇧-click, ⌘A | Select several items |
| Tab, ⌘1 ⌘2 ⌘3 | Switch between Screenshots, Clipboard and Pinned |
| ⌘, | Preferences |
| Escape | Close |

## How Dropbite differs from drag-only shelf apps

Shelf apps give you a temporary spot to park files during a drag. That is useful, but
you have to remember to put things there. Dropbite starts from the opposite end:

| | Drag-only shelf | Dropbite |
| --- | --- | --- |
| How items arrive | You drag each one in | Drag onto the buddy, which is always there; screenshots and copies arrive by themselves |
| Sorting | One pile | Links, files, images and notes in their own groups |
| Screenshots | Not handled | Inbox with day groups; originals stay in place |
| Finding things | Scan the shelf by eye | Full-text search, including the text inside screenshots |
| Clipboard | Not handled | Searchable history that skips passwords |
| Lifetime | Until you clear the shelf | Unpinned items expire; pinned items stay |
| Control | Mouse | Keyboard first, mouse supported |
| Your files | Often moved onto the shelf | Never moved; links by default, optional copy |
| Cost and data | Often paid, sometimes with an account | Free, MIT, nothing leaves your Mac |

If all you want is a place to hold a file mid-drag, a shelf app is the simpler tool.
Dropbite is for getting back to something you saw, copied or captured a while ago.

## Install

**Requirements:** macOS 13 Ventura or later, Apple silicon or Intel.

**Download:** get `Dropbite.zip` from the
[latest release](https://github.com/ArslanYM/ledge/releases/latest), unzip it and move
`Dropbite.app` to Applications. The app is not notarized yet, so the first launch needs
the steps under [Opening an unsigned app](#opening-an-unsigned-app).

**Or build it yourself** (Xcode 16 or later, about a minute, no dependencies):

```bash
git clone https://github.com/ArslanYM/ledge.git
cd ledge
xcodebuild -project Dropbite.xcodeproj -scheme Dropbite -configuration Release -derivedDataPath build build
cp -R build/Build/Products/Release/Dropbite.app /Applications/
open /Applications/Dropbite.app
```

The Release build is a universal binary. On first launch the buddy appears in the
bottom right corner of your screen, a tray icon appears in the menu bar, and the panel
is shown once.

The repository is still called `ledge`, the project's first name.

### Opening an unsigned app

A build you make yourself opens normally. If you received `Dropbite.app` from someone
else (a zip, AirDrop, a download), macOS blocks it because it is not notarized:

1. Double-click Dropbite. macOS says it cannot be opened. Click **Done**.
2. Open **System Settings → Privacy & Security** and scroll down to the message about
   Dropbite.
3. Click **Open Anyway**, confirm with your password or Touch ID, then click **Open**.

You only need to do this once. From the terminal, the equivalent is
`xattr -dr com.apple.quarantine /Applications/Dropbite.app`.

### Permissions

| Permission | Why | Required |
| --- | --- | --- |
| Files and Folders → Desktop (or your screenshot folder) | To list new screenshots | Yes, for the inbox |
| Accessibility | ⌘Return sends ⌘V to the frontmost app | Only for ⌘Return |
| Notifications | Optional banner for new screenshots | No |

Dropbite does **not** need Screen Recording permission: it watches the folder, not the screen.

## Build, run and test

```bash
# Build
xcodebuild -project Dropbite.xcodeproj -scheme Dropbite -configuration Debug -derivedDataPath build build

# Run
open build/Build/Products/Debug/Dropbite.app

# Test
xcodebuild -project Dropbite.xcodeproj -scheme Dropbite -derivedDataPath build test
```

Or open `Dropbite.xcodeproj` in Xcode and press ⌘R (run) or ⌘U (test).

The manual checklist for things automated tests cannot reach (hotkey, drag and drop,
pasting, permissions) is in [docs/TESTING.md](docs/TESTING.md).

## Where your data lives

| What | Location |
| --- | --- |
| Database: metadata, OCR text, clipboard history | `~/Library/Application Support/Dropbite/dropbite.sqlite` |
| Clipboard images and kept copies, named by content hash | `~/Library/Application Support/Dropbite/blobs/` |
| Thumbnails, regenerated when needed | `~/Library/Caches/Dropbite/thumbnails/` |

See [PRIVACY.md](PRIVACY.md) for exactly what is and is not stored.

## Defaults and design decisions

These were chosen to keep Dropbite small and predictable. Most can be changed in Preferences.

**Behavior**

- The buddy is shown by default, as Rex the dinosaur, medium size, in the bottom right
  corner. It remembers where you drag it and moves back on screen if a display goes away.
- Drags are noticed through the system drag pasteboard's change count, which needs no
  permission. Dropbite reads what is being dragged only when it is dropped on the buddy.
- Hotkey: ⌥Space. Panel position: next to the buddy (at the cursor if the buddy is hidden).
- Clicking the menu bar icon opens the panel; right-click or ⌃-click opens the menu.
- Clicking outside the panel closes it. To drag something *in*, drag it onto the menu
  bar icon: the panel opens and stays open for the drop.
- Space opens Quick Look and ⌫ removes an item only while the search field is empty,
  because otherwise they are needed for typing. ⌘⌫ removes while searching.
- Search covers all three tabs at once and ranks by recency, newest first. Every word
  you type must match, and the last word may be a prefix.
- Clipboard: 500 items, 7-day expiry. Screenshots: 30-day expiry. Zero wake-ups while paused.
- Clipboard poll: every 0.5 s, slowing to 2 s after two minutes without activity.
- Clipboard images up to 20 MB are stored in full; larger ones as a reduced preview.
  Text longer than one million characters is skipped rather than truncated.
- When a copy contains both text and a picture of that text (spreadsheets do this),
  the text is stored.
- On first launch Dropbite indexes existing screenshots from the last 30 days. They are
  not counted as "new" in the badge.
- A screenshot you remove from the inbox stays removed, even though its file still exists.
- Dropped items are pinned. If you unpin one, it expires on the clipboard schedule.
- "Keep a Copy" is offered for single files and folders.
- Appearance: follows the system, with Light and Dark overrides.
- Look: a white (or near-black) panel with bordered cards, one amber accent for pins
  and new items, and spring animations for opening, selecting, pinning and switching
  tabs. With Reduce Motion on, the looping animations stop.

**Technical**

- Swift (Swift 5 language mode), SwiftUI views inside AppKit windows, no third-party dependencies.
- SQLite through the built-in C API, with an FTS5 index for search. All queries run on an actor.
- Global hotkey through Carbon's `RegisterEventHotKey`, which needs no permission.
- Folder watching with `DispatchSource`; the app does nothing until the folder changes.
- The panel is a non-activating `NSPanel`, so the app you were using stays frontmost.
- Quick Look is shown inside the panel (`QLPreviewView`), which works over full-screen apps.
- Not sandboxed: Dropbite reads your screenshot folder and sends ⌘V for ⌘Return.
  Signed ad hoc ("Sign to Run Locally"), no developer account needed.
- The Xcode project uses folder-synced groups (Xcode 16+): new files need no project edits.
- Strings go through `L("…")`; `Scripts/update-strings.sh` regenerates the English base file.

## Project structure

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
Scripts/      demo video, screenshot and app icon renderer; strings extractor
docs/         manual test checklist, screenshots
```

## Roadmap

- [ ] Signed and notarized releases, and a Homebrew cask
- [ ] More characters, and a way to add your own
- [ ] Drag things back out of the buddy without opening the panel
- [ ] Translations (the string table is ready; English is the base)
- [ ] An option to keep the panel open while working in other apps
- [ ] Paste as plain text, and paste several items in sequence
- [ ] Rich text and HTML kept alongside the plain text
- [ ] Rules for the inbox (for example, auto-pin screenshots that contain certain text)
- [ ] Optional encryption of the database at rest
- [ ] A resizable panel and a compact list layout for text-heavy history
- [ ] Shortcuts and AppleScript actions

Things Dropbite will not add: accounts, sync through a Dropbite server, analytics, or
anything else that sends your data off your Mac.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md).

## License

[MIT](LICENSE)
