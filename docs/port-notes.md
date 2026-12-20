# Port notes: KiriKiri games on krkrsdl3

Behaviour seen with KiriKiri 2.x / KAG3 titles (TJS2 2.4.x, KAG3 3.30) that is
not obvious from the engine sources.

## Archives

- XP3 comes in two layouts. Version 1 stores the index offset directly after
  the magic. Version 2 stores a pointer to an extra header (`0x17` = 23 is the
  usual value), then a minor version `1`; that header holds flags, index size
  and index offset.
- Some repacks XOR every file with a single byte equal to
  `adler32(plaintext) & 0xFF`. The checksum is stored in the index's `adlr`
  chunk, so no key material is involved. Such releases usually ship an
  auto-loaded `.tpm` plugin that does this at runtime;
  `tools/xp3extract.py --decrypt adler` reproduces it offline.
- Media archives (`bgm`, `cv`, `se`, `evecg`, `syscg`) follow the same scheme
  when the release uses it.

## Loose trees and the working directory

`system/Initialize.tjs` registers the media folders as **relative** auto paths
(`Storages.addAutoPath(name + "/")`). Those resolve against the process working
directory. When a launcher starts the engine from another directory, as
many do, only the engine's own `data/` path works; images and audio in
`syscg/`, `cv/` and the rest become "not found".

Options and their outcome:

- Prepending `System.exePath` to the auto paths does not help: when the game
  folder is mounted somewhere else (in a container, or under Proton), that
  value is not the game folder.
- Running with the game folder as working directory would help, but the
  launcher owns that.
- Copying the media into `data/` works, because the engine always resolves that
  path. Where a patch archive overrides a base file, the patch copy wins.

Packed games (`data.xp3` intact) avoid the problem entirely; the flattened
layout is only needed for unpacked and translated trees.

## Engine quirks

- **Window menu.** KAG3 builds the `MenuItem` tree (System, Text Display,
  Bookmarks, Display, Help, Debug, plus per-title additions) in
  `system/Menus.tjs`. Windows shows it as a Win32 popup and Android as a dialog;
  Linux draws an SDL3 menu bar in `environ/sdl3/sdl3_menu.cpp`. The bar gets its
  own window space (the client area is offset by the bar height), dropdowns and
  overlays are composited as sprites, and text is rendered with SDL3_ttf. The
  root `menu.visible`, fullscreen transitions and item destruction update the
  bar; `F1` and `MenuItem.popup` open the tree at the pointer, also in
  fullscreen. `Alt`+mnemonic opens or activates the matching top-level item and
  selects mnemonics inside an open menu. Top-level leaf items are clickable
  directly. Plain letters always stay with the game (`R` = backlog), even while
  a menu is open. `MenuItem.shortcut` (or the caption text after a tab) works
  as an accelerator while the bar is shown. Menu actions exposed as window
  properties (`quickSaveMenu`, `quickLoadMenu`, `saveMenuItem`,
  `loadMenuItem`, `voiceRepeatMenu`, `showHistoryMenu`) get direct keys
  Q/W/S/L/V/O; a disabled or missing action leaves the key to the game, and
  `KRKR_MENU_DIRECT_KEYS=0` turns the direct keys off. `-dump` and `AutoTest.capture` see the game texture only, so
  screenshots contain no bar.
- **Composite Y origin (GL/Vulkan).** The compositor passes top-left pixel
  coordinates to `DrawWindowTexture`, but the GL and Vulkan window shaders
  address pixels from the bottom. Both backends convert the coordinate;
  otherwise the bar and overlays render at the bottom while hit-testing stays
  at the top.
- **Mouse input already applies the window offset.** `KRKR_Trig_Mouse*`
  subtracts `pSprite->xPos/yPos` and divides by `scale`; the compositor sets
  those for the letterbox and menu-bar inset. Subtracting the bar height again
  in the SDL event path moves every click one bar height too high.
- **Word wrapping in KAG3 dialogue and backlog.** Standard KAG3
  `MessageLayer.processCh` and `HistoryLayer.store` receive one character at a
  time and wrap as soon as the character crosses `relinexpos` / `relinePos`,
  applying only Japanese kinsoku rules (`wwFollowing`/`wwLeading`), and
  `ignoreCR = true` concatenates consecutive `.ks` source lines without adding
  a space. English and other Latin-script translations therefore split words
  mid-word at the right margin and press words together across `.ks` line
  breaks. `patches/word-wrap.patch` exposes `curLineRest` and `lastCh` on
  `KAGParser` (and `KAGParserEx`/`ExtKAGParser`) at the exact UTF-8 byte offset,
  emits a single space across `ignoreCR` line joins between Western text and
  the next Western word, and hooks `MessageLayer.processCh`,
  `HistoryLayer.store`, and `tagHandlers.ch` after startup (catching
  late-allocated or subclassed message layers too) to measure the upcoming word
  before drawing it and break cleanly at word boundaries (spaces,
  hyphens/dashes, ellipses) while leaving CJK text, vertical text, em-dashes,
  and `autoReturn = false` untouched. Set `KRKR_WORD_WRAP=0` to disable it.
- **Font initialisation crash.** `TVPApplication::StartApplication()` calls
  `TVPInitFontNames()` *before* `TVPInitializeBaseSystems()`, which registers
  the storage media. `GetResourceStream("DroidSansFallback.ttf")` then
  normalises a path, finds no media and throws `TJS::eTJSError`
  ("unsupported media type"). Any TTF at `<game dir>/default.ttf` takes the
  earlier enumeration branch and avoids the crash.
- **`<exe>.cf` check.** Some KAG3 titles do
  `Storages.chopStorageExt(System.exeName) + ".cf"`. krkrsdl3 sets
  `System.exeName` to the game directory, so the lookup becomes
  `<game dir>/.cf` (empty stem). A file literally named `.cf` satisfies it.
- **Absolute game path required.** A relative path such as `krkrsdl3 data` is
  normalised as an unknown storage scheme and throws before startup.
- **Frame capture** only works with `-render=software`. OpenGL readback returns
  nothing on this port, so `-dump` and `AutoTest.capture` fail on the GL path.
- **`System.sleep` does not exist** in TJS2; headless harnesses busy-wait on
  `System.getTickCount()` while calling `AutoTest.pump`.
- **KAG waits are real-time.** Advancing frames quickly does not shorten
  `[wait time=...]`, so a headless run reaches the title sequence in wall-clock
  time, not a frame budget.

## Plugins

KiriKiri distributions commonly ship dozens of DLLs under `plugin/`, most of
which a given title never links. Feature checks in the scripts decide this, so
treat the folder as a distribution rather than a requirement list.

The common gameplay needs are covered by the engine: Ogg playback,
KiriKiri's extra transitions (wave/mosaic/turn/rotate/ripple), and movie
playback. Games that depend on Windows-only plugins (COM/OLE, Windows Script
Host, registry access, Flash ActiveX, signature checks) remain a Proton case,
because those are OS services rather than engine features.
