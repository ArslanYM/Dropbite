# Privacy

Dropbite makes **no network requests**. It has no account, no telemetry, no analytics,
no crash reporting, no update check and no license key. Everything it stores stays
on your Mac.

## What is stored

| Data | What exactly | Where |
| --- | --- | --- |
| Screenshots | The file path, date, size and the text recognized in the image (on-device OCR with Apple's Vision framework). The image file itself is **not** copied. | `dropbite.sqlite` |
| Clipboard history | Copied text, links and file paths; the name of the app that was frontmost; copied images as PNG. | `dropbite.sqlite`, images in `blobs/` |
| Pinned items | A link (path) to each dropped file, or the dropped text. A file is copied only when you choose **Keep a Copy**. | `dropbite.sqlite`, copies in `blobs/` |
| Thumbnails | Small previews, regenerated when needed. | Caches |
| Preferences | Your settings, including the list of ignored apps. | macOS defaults (`io.github.arslanym.dropbite`) |

Locations:

- `~/Library/Application Support/Dropbite/dropbite.sqlite`: the database
- `~/Library/Application Support/Dropbite/blobs/`: clipboard images and kept copies, named by content hash
- `~/Library/Caches/Dropbite/`: thumbnails and temporary exports

Preferences → Privacy has a button that opens the data folder in Finder.

## What is never stored

- Anything marked `org.nspasteboard.ConcealedType` or `org.nspasteboard.TransientType`.
  Password managers use these markers, so passwords they copy are not read at all.
- Anything copied while an app on your **Ignore apps** list is frontmost.
- Anything copied while clipboard capture is paused.
- Clipboard text longer than one million characters.

A password you copy by hand from an app that does not set those markers looks like
ordinary text to every clipboard tool. Add such apps to **Ignore apps**.

## What Dropbite never does to your files

Dropbite only indexes your screenshots. It does not move, rename or delete them.
When an inbox entry expires, only the entry is removed; the file stays.

## The buddy and drags

To open the buddy's mouth when you start dragging, Dropbite watches for mouse drags and
checks whether the system's drag pasteboard changed. It does not read what you are
dragging, and it does not record where your pointer goes. The dragged content is read
only if you drop it on the buddy, the panel or the menu bar icon. Hide the buddy and
this watching stops.

## Permissions

- **Files and Folders (Desktop or your screenshot folder):** to list new screenshots.
  Screen Recording permission is not used.
- **Accessibility (optional):** only for ⌘Return, which sends ⌘V to the frontmost app.
- **Notifications (optional):** only if you turn on notifications for new screenshots.

## Removing your data

Quit Dropbite, then delete `~/Library/Application Support/Dropbite` and
`~/Library/Caches/Dropbite`. To also remove preferences, run
`defaults delete io.github.arslanym.dropbite`.

## Checking this yourself

Dropbite is open source and links no networking code of its own: search the sources for
`URLSession`, `NWConnection` or `http` requests and you will find none. The app is not
sandboxed, so you can also confirm with a firewall such as Little Snitch or LuLu that it
makes no connections.
