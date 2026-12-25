# FileScope v1.0

Lists every file type on the PC, shows them in graphs, finds files with the same name in different folders and proves with a checksum which of them are real duplicates. Author: ZebnClaude

Written in PureBasic. A ready-made program is under [Releases](https://github.com/sZebuddi/FileScope/releases); to make it yourself see [Build](#build).

![FileScope](screenshot.png)

Needs 64-bit Windows, the WebView2 runtime and [Everything](https://www.voidtools.com) running. Keep `Everything64.dll` next to `FileScope.exe`.

## Use

1. Leave the search box empty for everything, or type a folder (`C:\Users`) or any Everything search (`D:\Music\ ext:mp3;flac`). Press **Scan**. C:\Windows is left out unless you switch it on or type it as the place to look.
2. Click a file type to see its same-named files. Click a name to see where each file is.
3. **Check duplicates** compares the contents. With a type chosen it checks only that type. **Stop** keeps what is done; press Check again to go on.
4. **Export CSV** writes the files and a second list with the numbers for each type.

## What the results mean

- Same letter under *Contents* = the same contents.
- *Wasted* = the space of all copies but one. Hard links are one file with several names, so they waste nothing.
- Sizes are compared first, then the first and last 64 KB of files over 256 KB, then a SHA-256 checksum of the whole file.
- *Unsure* / *Not readable*: the file, or one of the same size, could not be opened. OneDrive online-only files are not downloaded.
- Only files with the **same name** are compared. A copy under another name is not found.
- FileScope never deletes anything. Identical files are not always safe to remove: programs often need their own copy.

## Build

Open `FileScope.pb`, 64-bit PureBasic 6.50 or later, with *Create threadsafe executable* on. To run it from the IDE keep the debugger on; without it the program looks for `Everything64.dll` only in its own folder.

| File | What |
|---|---|
| `FileScope.zcgui` | the window's design, for ZC Studio Designer |
| `FileScope.pb`, `.xml`, `.html` | made by the designer; `FileScope.pb` has a few lines added (the three XIncludeFile, App_Start, App_Event, App_Timer, App_End) |
| `FileScope_App.pbi` | what the window shows and does |
| `FileScope_Engine.pbi` | finds and compares the files, usable without the window |
| `FileScope.js` | additions to the page |
| `Everything.pbi`, `Everything64.dll` | the interface to Everything |

## Licence

FileScope: MIT, see `LICENSE`. `Everything64.dll` is by voidtools, see `LICENSE-voidtools.txt`.
