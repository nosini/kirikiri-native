# kirikiri-native

Native Linux runtime for KiriKiri visual novels, built from
[krkrsdl3](https://github.com/krkrsdl3/krkrsdl3) (an SDL3 port of KiriKiriZ),
with the tooling to unpack, prepare and launch KiriKiri games without Proton.

Nothing here is game data. `dist/krkrsdl3` is the compiled engine; the game
itself stays wherever it lives on the host.

## What is in here

```
dist/krkrsdl3            built engine (x86_64, ~92 MB with debug info)
build/build-engine.sh    reproducible build (deps, vcpkg, cmake)
build/deps-zypper.txt    system packages the build needs
deploy/run.sh            launcher script for a prepared game folder
deploy/prepare-tree.sh   fixes a flat game tree for krkrsdl3
tools/xp3extract.py      XP3 unpacker (v1/v2, zlib, adler-XOR releases)
patches/window-menu.patch SDL3 menu bar for Window.menu (engine source)
patches/krkrsdl3-build-menu.patch adds it to the Linux build
docs/port-notes.md       engine findings, bugs, and why the tree is flat
```

## Running it

The engine takes a **directory** containing `startup.tjs`, and the path must be
absolute:

```
dist/krkrsdl3 /path/to/game/data
```

A prepared game folder looks like this:
```
<game>/
  krkrsdl3          copy of dist/krkrsdl3
  run.sh            copy of deploy/run.sh
  data/             startup.tjs, system/, scenario/, media, .cf, default.ttf
```

`run.sh` is:

```sh
#!/bin/sh
cd "$(dirname "$0")" || exit 1
exec ./krkrsdl3 "$PWD/data" "$@"
```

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

3. Run `deploy/prepare-tree.sh <game>/data`. It copies the game's `.cf` to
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
    pkgconf-pkg-config zip unzip cmake ninja git gcc-c++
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

## Licensing

`krkrsdl3` is MIT-licensed with third-party components (SDL3, FFmpeg, Vorbis,
FreeType, Oniguruma). No game files are included here.
