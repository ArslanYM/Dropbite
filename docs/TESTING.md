# Manual test checklist

The automated suite (`xcodebuild test`) covers the database, expiry, filename
matching, concealed-type filtering, search ranking, keyboard mapping, and the
screenshot → OCR → search pipeline. This checklist covers what needs a person:
the hotkey, real drag and drop, pasting into other apps, and permissions.

Build and launch first:

```bash
xcodebuild -project Dropbite.xcodeproj -scheme Dropbite -configuration Release -derivedDataPath build build
open build/Build/Products/Release/Dropbite.app
```

## The buddy

- [ ] **Appears.** After launch a small dinosaur sits in the bottom right corner, above
      other windows. It blinks every few seconds.
- [ ] **Notices a drag.** Start dragging a file in Finder, anywhere on screen. The
      buddy's mouth opens a little and its eyes follow the pointer. Moving a window or
      selecting text does not make it react.
- [ ] **Eats.** Carry the file onto the buddy: the mouth opens wide. Drop: it chews,
      smiles, shows "+1". Click the buddy: the panel opens beside it and the file is
      under **Files** in the Pinned tab. The original file has not moved.
- [ ] **Links are sorted.** Drag a link from a browser's address bar onto the buddy,
      then a second one from the same site and one from another site. Under **Links**
      the two from the same site sit together with the same colored initial.
- [ ] **Moves and remembers.** Drag the buddy to another corner. Quit and relaunch:
      it is where you left it. Drag it half off the screen: it comes back on.
- [ ] **Menu.** Right-click the buddy: the menu appears. Pick another character and a
      different size in Preferences → Buddy. Turn off *Show Buddy on Screen*; turn it
      back on from the menu bar icon's menu.
- [ ] **Full screen and Spaces.** The buddy stays visible over a full-screen app and
      on every Space.

## The six core checks

- [ ] **1. Screenshot appears in the inbox.** Press ⇧⌘3. Wait for the floating
      thumbnail to disappear (macOS saves the file only then). The menu bar icon shows
      a badge "1". Press ⌥Space: the screenshot is first under **Today**, marked with
      a dot. The badge clears. The file is still on your Desktop, untouched.
- [ ] **2. Search finds text inside a screenshot.** Take a screenshot of a window with
      readable text. Open Dropbite and type a word from it. The screenshot appears under
      **Results** (OCR takes a second or two after the screenshot is saved).
- [ ] **3. Copy, open the panel, paste.** Copy some text in any app. Press ⌥Space, go
      to **Clipboard** (⌘2): the text is first. Copy something else, reopen, select the
      older entry and press Return. Paste (⌘V) in a document: the older text appears.
      Then try ⌘Return: it pastes directly (see "Permissions" below for the first use).
- [ ] **4. Passwords are not stored.** Copy a password from a password manager
      (1Password, Bitwarden, KeePassXC, Apple Passwords). Open the **Clipboard** tab:
      there is no new entry. Searching for the password finds nothing.
      To test without a password manager, run this and check that `secret-check` is absent:
      ```bash
      swift -e 'import AppKit; let p = NSPasteboard.general; p.clearContents(); p.setString("secret-check", forType: .string); p.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")); sleep(2)'
      ```
- [ ] **5. Drag a file in, drag it out.** Start dragging a file in Finder, move it onto
      the Dropbite menu bar icon (the panel opens), and drop it on the panel or the icon.
      It appears under **Pinned**. Then drag it from the panel to a Finder window or
      the Desktop: a copy is created, and the original is still in its place.
- [ ] **6. Everything persists.** Quit Dropbite from the menu bar menu, launch it again,
      and open the panel. Screenshots, clipboard history and pinned items are all there,
      and searching still finds screenshot text.

## Panel and keyboard

- [ ] ⌥Space opens the panel on the screen with the cursor; pressing it again closes it.
- [ ] Clicking the menu bar icon opens the panel. Right-click (or ⌃-click) shows the menu.
- [ ] Dropbite has no Dock icon and does not appear in the ⌘Tab switcher.
- [ ] Typing goes straight into the search field. Arrow keys move the selection.
- [ ] Space opens Quick Look while the search field is empty; Space or Escape closes it.
- [ ] ⌘P pins and unpins. ⌫ removes an unpinned item, and refuses pinned ones.
- [ ] ⌘-click and ⇧-click select several items; dragging one drags them all.
- [ ] Tab, ⇧Tab and ⌘1/⌘2/⌘3 switch tabs. Escape closes the panel.
- [ ] Clicking outside the panel closes it.

## Screenshots

- [ ] Screen recordings (⇧⌘5 → Record) appear with a video badge.
- [ ] Delete a screenshot file in Finder: its entry is dimmed and says the original is
      missing. ⌫ removes the entry.
- [ ] Remove an entry whose file still exists, quit and relaunch: it does not come back.
- [ ] Preferences → Screenshots → Choose… a different folder: new screenshots saved
      there are picked up.
- [ ] Deny folder access (System Settings → Privacy & Security → Files and Folders →
      Dropbite → turn off Desktop), relaunch: Preferences → Screenshots shows a warning
      with **Choose a Different Folder…**.

## Clipboard

- [ ] Copying the same text twice keeps one entry and moves it to the top.
- [ ] Copy an image (for example from Preview): it appears with a thumbnail and pastes as an image.
- [ ] Copy files in Finder: one entry; pasting it in Finder copies the files.
- [ ] Menu → **Pause Clipboard Capture**: the icon dims and copies are not recorded.
- [ ] Add an app to **Ignore apps**; copies made while it is frontmost are not recorded.

## Pinned items

- [ ] Drop a folder, an image, selected text and a link from a browser: each is pinned.
- [ ] Right-click a pinned file → **Keep a Copy**. Move the original elsewhere: the item
      still previews and drags out under its original name.
- [ ] Without "Keep a Copy", moving the original marks the item as missing.

## Cleanup

- [ ] Menu → **Clear Unpinned…** removes history and inbox entries; pinned items stay
      and no screenshot file is deleted.
- [ ] Set "Keep at most" to 100 items: older unpinned clipboard entries are trimmed.

## Environment

- [ ] Light and dark appearance (Preferences → General → Appearance).
- [ ] Second display: the panel opens on the display with the cursor.
- [ ] Full-screen app: the panel appears over it.
- [ ] VoiceOver (⌘F5): items announce kind, title, time and pinned state.
- [ ] Activity Monitor: Dropbite idles at about 0% CPU.
- [ ] Launch at login: enable it, log out and in, Dropbite is in the menu bar.

## Permissions

- **Desktop folder:** macOS asks the first time Dropbite lists your screenshot folder. Allow it.
- **Accessibility:** the first ⌘Return shows a system prompt. Until you allow Dropbite in
  System Settings → Privacy & Security → Accessibility, ⌘Return copies the item so you
  can paste it by hand. A locally built (ad-hoc signed) app gets a new signature with
  every build, so you may need to remove and re-add Dropbite in that list after rebuilding.
