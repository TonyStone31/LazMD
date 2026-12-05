# LazMD

### A small Markdown reader and editor for Linux, Windows and macOS.

Open a folder and LazMD shows every document in it: a tree on the left, the
page on the right, and a mark on the ones that are new or changed since you
last read them. Open a document in the editor and you type into the rendered
page, with the Markdown source beside it if you like.

![LazMD reading a folder of documents, then editing one](images/lazmd.gif)

## Editor

Open a `.md` file in the editor and it shows rendered - headings, lists,
tables, images, code - and you edit it right there, the way you would in a
word processor. One document per window, in three modes from the **Mode**
menu:

- **Rendered** (Ctrl+1) — type into the page itself. Ctrl+B, Ctrl+I and
  Ctrl+Shift+X for bold, italic and strikethrough, Ctrl+E for inline code,
  Ctrl+K for a link, with toolbar buttons for those and for headings, lists,
  quotes, code blocks, tables and images. Task checkboxes toggle with a
  click. Ctrl+click follows a link: web links open in the browser, links to
  other Markdown files open in LazMD. Right-click, **Go to source**, shows
  the same spot in Raw. Code blocks are colored by their language, and a
  `diff` block shows what was added and what was taken out.
- **Raw** (Ctrl+2) — the Markdown source, with syntax coloring.
- **Side by side** (Ctrl+3) — both at once, each following the other's
  edits.

![LazMD side by side on Linux](images/lazmd-linux.png)

![The same on macOS, in dark mode](images/lazmd-macos.png)

LazMD keeps the file the way you wrote it. Opening, reading and saving
change nothing. An edit in Rendered rewrites only the paragraph, list or
table it touched. The rest of the file keeps its exact bytes - your choice
of `*` or `_`, reference links, comments, line endings and all.

**Image** inserts a picture: pick a file, see a preview, give it a
description, and either keep it where it is or copy it into a folder next
to the document, such as `images`. Paths are written relative to the
document once it has been saved.

Ctrl+F finds text in either pane: matches as you type, Enter or F3 for
the next, Shift for the one before, Esc to close.

Ctrl+wheel, Ctrl+plus and Ctrl+minus zoom both panes together, and
Ctrl+0 puts them back to normal. The same is in the **Mode** menu. The
zoom, the mode, the window's place and size, and where the two panes of
Side by side divide are kept for the next start.

A table wider than the window scrolls sideways: the scroll bar at the
bottom, Shift+wheel, a sideways swipe, or just moving the caret along a row.

Drop a file on the window to open it. When another program changes the
open file in the editor, a bar above the text asks whether to reload it
or keep what is shown, and says so when there are unsaved edits. Nothing
modal opens. The reader asks the same way, so you can finish reading
before the new text replaces it.

Built with [LazInk](https://github.com/TonyStone31/LazInk) (rendering and
editing), [FileAss](https://github.com/TonyStone31/FileAss) (file
association), [FileEye](https://github.com/TonyStone31/FileEye) (file
change events) and [InfoBarToast](https://github.com/TonyStone31/InfoBarToast)
(the bar and the notices).

## Reader

![The reader: the folder's documents in a tree, new and changed ones marked, details of the picked one below](images/lazmd-reader.png)

Opening a file or a folder from the file manager or the command line
shows it read-only, with a tree of the folder's documents on the left:
Markdown files, and `.diff` and `.patch` files, which are shown colored
the way a `diff` block is. A file opens with its git project as the top of
the tree and the file selected. A folder opens with the document last read
there, else its README. **Up** (Alt+Up) widens the tree by one folder,
**Refresh** (F5) looks again and reloads the document shown, and
**File → Open Folder** (Ctrl+O) picks another folder.
Right-click a document for **Show in Folder**, which opens the file
manager with it picked out, or a folder for **Open Folder**.

While the tree is open, documents that are added or changed get a **new**
or **changed** mark, and each folder shows how many unread documents are
below it, the way a mail program does. Reading one clears it, and
**View → Mark All Read** clears them all. The window title shows the total.
The panel under the tree gives the picked document's size, lines and
words, and when it was modified and created. For a folder it gives the
number of documents and the latest change.

The box above the tree (Ctrl+L) narrows it to the file names that match.
With a `/` in it, the folder names count too: `lazmd/read` finds
`LazMD/README.md`. Folders such as `.git`, `lib`, `backup`, `build`,
`dist` and `node_modules` are left out, and so are folders with no
documents in them. The tree is filled in the background, so a big folder
does not hold up the window. It also follows the folder: documents made,
deleted or renamed by other programs appear and go within a second, and new
ones are shown in bold until you read them.

Enter on a document moves to the page, Escape goes back to the tree, and
F6 switches between them. **Open in Editor** (F4) opens the document in
the editor, or brings its editor forward when one is already open. When
the file is saved, the reader shows the new text. The window, the width of
the tree and the zoom are kept for the next time.

Copying from the page, in the reader or in Rendered, puts the selection's
Markdown on the clipboard with its HTML beside it. A GitHub or GitLab
comment box gets the Markdown, and a word processor or a mail gets the
formatting. Right-click, **Copy as plain text**, copies the words alone.

## Install

Download the file for your system from the
[latest release](https://github.com/TonyStone31/LazMD/releases/latest).
Each download is one or two megabytes: no installer, no dependencies to
fetch.

- **Linux** — `lazmd-linux-x86_64.zip`. Unzip and run `./lazmd`. Built on
  GTK3, which every current desktop has.
- **Windows** — `lazmd-windows-x86_64.zip`. Unzip and run `lazmd.exe`.
- **macOS** — `lazmd-macos.zip`. Unzip, drag `LazMD.app` to Applications.
  It is not signed, so macOS refuses it the first time. Open it once, then
  in System Settings, Privacy & Security, choose Open Anyway. On macOS 14
  and earlier, right-click it and choose Open instead.

## Use it for Markdown files

**File → Create System File Association for .md** registers LazMD with
the system for `.md` files and, on Linux, makes it the default program for
`text/markdown`. On Windows and macOS, pick LazMD once with Open With to
make it the default. **Remove System File Association for .md** undoes it.

**File → Add "Open LazMD Here" to the File Manager** puts **Open in LazMD**
in the right-click menu of a folder and **Open LazMD Here** in the menu of
the empty space inside one. On Linux it is written for each file manager
found: Nemo, Caja, Nautilus (under Scripts) and Dolphin. Thunar keeps its
actions in one file with the user's own, so it is left out. On Windows the
items go in Explorer's menu, for the current user, and on Windows 11 they are
under Show more options. **Remove "Open LazMD Here"** takes away only what
LazMD added. Both items are in the reader's File menu and in the editor's.
They are [FileAss](https://github.com/TonyStone31/FileAss) menu entries.

`--register` does both, and `--unregister` undoes both.
The same from a terminal:

```sh
./lazmd --register
./lazmd --unregister
```

Command line: `lazmd FILE` or `lazmd FOLDER` opens the reader, and
`lazmd --edit FILE` opens the editor. Each launch is its own window.

## Build

Free Pascal and Lazarus, with the [LazInk](https://github.com/TonyStone31/LazInk),
[FileAss](https://github.com/TonyStone31/FileAss),
[FileEye](https://github.com/TonyStone31/FileEye) and
[InfoBarToast](https://github.com/TonyStone31/InfoBarToast) repositories
checked out beside this one:

```sh
./build.sh            # Linux, zipped into dist/
./build.sh windows    # Windows, cross-built from Linux
./build-macos.sh app  # on a Mac: LazMD.app and its zip
```

or open `lazmd.lpi` in Lazarus. The scripts build without debug
information and with smart linking, which is what keeps the downloads
small. The release builds were made with Lazarus 4.8 / FPC 3.2.4 on the
Mac and Lazarus trunk on Linux, where Windows is cross-built. The source
builds on either.

## Tested on

Linux Mint with GTK3. Windows 10, in a virtual machine. macOS Sequoia 15 on
Intel, in a virtual machine, light and dark mode, where a Markdown file
handed to the bundle by Finder opens in it. Apple Silicon has not been
tried.

## License

[0BSD](LICENSE).
