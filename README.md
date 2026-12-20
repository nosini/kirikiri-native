# kirikiri-native

Native Linux runtime for KiriKiri visual novels, built from
[krkrsdl3](https://github.com/krkrsdl3/krkrsdl3) (an SDL3 port of KiriKiriZ),
with the tooling to unpack, prepare and launch KiriKiri games without Proton.

Nothing here is game data. `dist/krkrsdl3` is the compiled engine; the game
itself stays wherever it lives on the host.

## What is in here

```
dist/krkrsdl3            built engine (x86_64, ~92 MB with debug info)
bin/kirikiri-run         run a game: wrapper for deploy/run.sh
bin/kirikiri-install     copy the engine and launcher into a game folder
build/build-engine.sh    reproducible build (deps, vcpkg, cmake)
build/deps-zypper.txt    system packages the build needs
deploy/run.sh            generic launcher: finds the engine and the data dir
deploy/prepare-tree.sh   adds the .cf and default.ttf a loose tree needs
tools/xp3extract.py      XP3 unpacker (v1/v2, zlib, adler-XOR releases)
patches/window-menu.patch SDL3 menu bar for Window.menu (engine source)
patches/krkrsdl3-build-menu.patch adds it to the Linux build
patches/mouse-wheel.patch  wheel direction and position fix (engine source)
patches/word-wrap.patch    word wrapping for KAG3 dialogue and backlog (engine source)
docs/port-notes.md       engine findings, bugs, and why the tree is flat
```

## Running it

The launcher finds both the engine and the game data, so it is the same script
for every KiriKiri title:

```
bin/kirikiri-run /path/to/game        # or: deploy/run.sh /path/to/game
```

With no argument it uses the folder it sits in, so a game launcher that
starts a `.sh` from inside the game folder can run it as it is.

Data lookup inside the game directory: `startup.tjs`, then `data/startup.tjs`,
then a packed `data.xp3` or any other `*.xp3`. The engine always receives an
absolute path; a relative one is treated as an unknown storage scheme and
rejected before startup.

Engine lookup: `$KRKRSDL3`, beside the script, `../dist/krkrsdl3`, `../`,
`$XDG_DATA_HOME/kirikiri/krkrsdl3`, then `PATH`.

To put the runtime into a game folder:

```
bin/kirikiri-install /path/to/game
```

It copies `krkrsdl3` and `run.sh` into the folder and runs
`deploy/prepare-tree.sh`, which adds `.cf` and `default.ttf` when the game has a
loose `startup.tjs`. Packed games need neither.

A game launcher that runs a `.sh` from inside the game folder starts such a
folder as a native Linux game, with no Proton.

The engine shows the KAG3 `Window.menu` tree as a menu bar above the game
area. The window is enlarged by the bar height, so the game keeps its full
client size. `F1` opens the same tree as a popup at the pointer, including in
fullscreen; `menu.visible` and fullscreen hide the bar. Menu text uses
`$KRKR_MENU_FONT` or the host's fontconfig default; missing Japanese glyphs
come from fontconfig's `sans:lang=ja` match,
`<engine dir>/Res/DroidSansFallback.ttf`, or the game's own font. Copy `Res/`
beside the engine to make the bundled CJK fallback available where the
host's fonts are not, such as in a container.

Menu actions that the game exposes as window properties (`quickSaveMenu`,
`quickLoadMenu`, `saveMenuItem`, `loadMenuItem`, `voiceRepeatMenu`,
`showHistoryMenu`) also have direct keys: Q quick save, W quick load, S save,
L load, V replay voice, O backlog. When an action is disabled or the game
does not have it, the key goes to the game as usual. Games that use these
letters themselves can turn the direct keys off with
`KRKR_MENU_DIRECT_KEYS=0`. Shortcuts that the game sets on its menu items
(`MenuItem.shortcut`) work while the menu bar is shown. `Alt`+letter opens the matching top-level
menu or selects its item inside an open menu; plain letters remain game keys,
so R keeps showing the backlog even after the bar was used.

## Preparing a game

1. Unpack the archives. `tools/xp3extract.py` handles KiriKiri XP3 v1 and v2,
   including the `adler32 & 0xFF` XOR obfuscation some repacks use:

   ```
   ./tools/xp3extract.py list    data.xp3
   ./tools/xp3extract.py extract data.xp3 -o game-clean/data --decrypt adler
   ```

2. Flatten the tree. Media directories (`bgm/`, `cv/`, `se/`, `evecg/`,
   `syscg/`) must be copied into `data/`. The engine's own `data/` path is the
   only one that resolves reliably when the process working directory is not
   the game folder; the game's relative auto paths break otherwise. See
   `docs/port-notes.md`.

3. Run `deploy/prepare-tree.sh GAMEDIR`, where GAMEDIR is the folder holding
   `startup.tjs`, `data/` or `data.xp3`. It copies the game's `.cf` to
   `data/.cf` and installs `data/default.ttf`; both work around krkrsdl3 bugs
   (see `docs/port-notes.md`).

## Building the engine

`build/build-engine.sh` clones `krkrsdl3_build` (which pulls the engine as a
submodule), applies the patches under `patches/`, bootstraps vcpkg and builds
the Linux preset. It expects:

- git, cmake >= 3.28, ninja, a C/C++ toolchain
- autoconf, automake, libtool, m4, autoconf-archive (needed by libxcrypt)
- nasm and yasm (FFmpeg)
- network access for vcpkg

On openSUSE Tumbleweed:

```
sudo zypper install -y automake libtool nasm yasm autoconf-archive \
    pkgconf-pkg-config zip unzip cmake ninja git gcc-c++ libdecor-devel
VCPKG_ROOT=~/vcpkg ./build/build-engine.sh
```

The build is long (vcpkg compiles FFmpeg, SDL3, libvorbis, opusfile and
friends). Output:

```
krkrsdl3_build/out/linux/Release/krkrsdl3
```

Two traps hit during the first build:

- A shallow vcpkg clone fails: the project pins a baseline commit, so the
  clone must be complete.
- PackageKit on openSUSE locks zypper; stop/mask `packagekit.service` if
  installs hang with "System management is locked".

## Releases

Pushing a `v*` tag builds the engine on GitHub Actions
(`.github/workflows/build-engine.yml`) and publishes it as a release with:

- `krkrsdl3-linux-x86_64`: the engine, without debug info
- `krkrsdl3-linux-x86_64.debug`: its debug info, which `gdb` finds through
  the engine's debug link when both are in the same folder
- `SHA256SUMS`
- `SHA256SUMS.mldsa87.sig`: ML-DSA-87 signature over `SHA256SUMS`
- `SHA256SUMS.ed448.sig`: Ed448 signature over `SHA256SUMS`

A tag with a hyphen (`v2-rc1`) becomes a prerelease.

Downloaded files can be verified offline with OpenSSL 3.5+ against the public
keys in `keys/` without a GitHub account:

```
openssl pkeyutl -verify -pubin -inkey keys/release-mldsa87.pub -rawin \
    -in SHA256SUMS -sigfile SHA256SUMS.mldsa87.sig
openssl pkeyutl -verify -pubin -inkey keys/release-ed448.pub -rawin \
    -in SHA256SUMS -sigfile SHA256SUMS.ed448.sig
sha256sum --check SHA256SUMS
```

Each release also carries a build provenance attestation, so a downloaded
engine can be traced to the run that built it:

```
gh attestation verify krkrsdl3-linux-x86_64 --repo nosini/kirikiri-native
```

Tag builds restore the vcpkg cache that a build on `main` saved, but not one
from another tag. Starting the workflow by hand on `main` (**Actions** →
**build-engine** → **Run workflow**) before tagging keeps the release build
from compiling FFmpeg and the other dependencies from scratch.

## Running headless (for testing)

```
krkrsdl3 /abs/path/data -offscreen=yes -silent=yes -frames=600 -dump=out.png
```

- `-render=software` is required for frame capture; OpenGL readback returns
  nothing on this port.
- `-at_harness=script.tjs` runs a TJS script after startup. It can drive the
  game (`Plugins.link("autotest.dll")`, `AutoTest.pump`, `AutoTest.click`,
  `AutoTest.capture`, `AutoTest.write`) and quit.
- Waits in KAG are real-time; pumping frames does not skip them.

## Status

Working: title screen, game start, audio, save/load, and the window menu. KAG3 builds the `MenuItem` tree; the engine draws it as an SDL3 menu bar
with dropdowns, nested submenus, checked and radio items, separators and
right-aligned shortcut columns. The bar is above the client area, so it does
not cover the game. `menu.visible`, fullscreen and disabled items are honoured.
The same tree opens as a popup from `F1` or `MenuItem.popup`, with mouse hover,
arrow keys, Enter and Escape. Popups work in fullscreen too; only the bar
itself is hidden there.

The menu bar is a Linux/SDL3 addition on top of upstream krkrsdl3. The Win32
and Android targets keep their own native menu paths. `window-menu.patch`
changes `sdl3_app.cpp`, `linux_core.cpp`, `tjsNativeMenuItem.cpp` and
`TVPCompositor.*`, and adds `sdl3_menu.{h,cpp}`;
`krkrsdl3-build-menu.patch` adds the new source file to the Linux build.

`mouse-wheel.patch` corrects the SDL3 mouse wheel input. Upstream sends the
wheel direction inverted, so scrolling down moved up a backlog, and it passes
the scroll amount where the cursor position belongs. With the patch, scrolling
up sends a positive delta, as in Win32's `WM_MOUSEWHEEL`, and the event carries
the cursor position in game coordinates. Fractional touchpad deltas are added
up into whole 120-unit notches.

`word-wrap.patch` adds Western word wrapping for KAG3 dialogue (`MessageLayer`)
and backlog (`HistoryLayer`). Standard KAG3 wraps character by character using
Japanese kinsoku rules, which splits Latin-script words across lines whenever
text reaches the right margin, and `ignoreCR` joins consecutive `.ks` lines
without inserting a space. The patch exposes UTF-8-aware line lookahead on
`KAGParser` (`curLineRest`, `lastCh`, including `KAGParserEx` and
`ExtKAGParser`), inserts a space across `ignoreCR` line joins between Western
text/punctuation and the next Western word, and hooks `MessageLayer.processCh`,
`HistoryLayer.store`, and `tagHandlers.ch` after startup so words move as a
whole to the next line without leading spaces. CJK text, vertical text,
em-dashes, and layers with `autoReturn` disabled are left unchanged. Set
`KRKR_WORD_WRAP=0` to disable it for a title that handles wrapping itself.

## Licensing

`krkrsdl3` is MIT-licensed with third-party components (SDL3, FFmpeg, Vorbis,
FreeType, Oniguruma). No game files are included here.
