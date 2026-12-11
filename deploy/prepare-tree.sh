#!/bin/sh
# Fix up a flat KiriKiri tree for krkrsdl3:
#   <dir>/.cf          the <exe>.cf existence check, resolved to the game dir
#   <dir>/default.ttf  the font path that avoids the resource-loader crash
# Usage: prepare-tree.sh /path/to/game/data
set -eu

dir=${1:?usage: prepare-tree.sh GAME_DATA_DIR}
[ -d "$dir" ] || { echo "not a directory: $dir" >&2; exit 1; }

# The game checks Storages.isExistentStorage(chopStorageExt(System.exeName)+".cf").
# krkrsdl3 sets System.exeName to the game directory, so the name becomes
# "<dir>/.cf" -- an empty stem, not "<game>.cf".
if [ ! -f "$dir/.cf" ]; then
    cf=$(find "$dir" "$(dirname "$dir")" -maxdepth 1 -type f -name '*.cf' 2>/dev/null | head -n 1)
    if [ -n "$cf" ]; then
        cp "$cf" "$dir/.cf"
        echo "created $dir/.cf from $cf"
    else
        echo "warning: no .cf found; the game will exit at its config check" >&2
    fi
fi

# TVPInitFontNames() runs before the storage media is registered and throws
# unless a font is found through the project-dir branch. Any TTF works.
if [ ! -f "$dir/default.ttf" ]; then
    font=$(fc-match -f '%{file}' sans 2>/dev/null || true)
    [ -n "${font:-}" ] || font=/usr/share/fonts/truetype/LiberationSans-Regular.ttf
    if [ -f "$font" ]; then
        cp "$font" "$dir/default.ttf"
        echo "installed $dir/default.ttf from $font"
    else
        echo "warning: no TTF found for default.ttf" >&2
    fi
fi
