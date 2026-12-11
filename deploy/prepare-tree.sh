#!/bin/sh
# Add the two files a KiriKiri 2 / KAG3 game needs to start under krkrsdl3:
#
#   <data>/.cf          satisfies the "<exe>.cf" existence check, which the
#                       engine resolves against the game directory
#   <data>/default.ttf  font found before the storage media is registered,
#                       avoiding a startup exception
#
# Usage: prepare-tree.sh GAMEDIR
#
# GAMEDIR is the folder holding startup.tjs, data/ or data.xp3. Packed games
# need no preparation; the script then does nothing.
set -eu

src=${1:?usage: prepare-tree.sh GAMEDIR}
[ -d "$src" ] || { printf 'not a directory: %s\n' "$src" >&2; exit 1; }
src=$(CDPATH='' cd -- "$src" && pwd)

if [ -f "$src/startup.tjs" ]; then
    data=$src
elif [ -f "$src/data/startup.tjs" ]; then
    data=$src/data
else
    printf '%s: no startup.tjs, nothing to prepare\n' "$src"
    exit 0
fi

if [ ! -f "$data/.cf" ]; then
    cf=$(find "$src" "$data" "$(dirname -- "$data")" -maxdepth 1 \
              -type f -iname '*.cf' 2>/dev/null | head -n 1)
    if [ -n "$cf" ]; then
        cp "$cf" "$data/.cf"
        printf 'created %s from %s\n' "$data/.cf" "$cf"
    else
        printf 'warning: no .cf found under %s; games that check for it will exit\n' "$src" >&2
    fi
fi

if [ ! -f "$data/default.ttf" ]; then
    font=$(fc-match -f '%{file}' sans 2>/dev/null || true)
    if [ ! -f "${font:-}" ]; then
        font=
        for candidate in \
            /usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf \
            /usr/share/fonts/truetype/LiberationSans-Regular.ttf \
            /usr/share/fonts/liberation-sans/LiberationSans-Regular.ttf \
            /usr/share/fonts/liberation-sans-fonts/LiberationSans-Regular.ttf; do
            if [ -f "$candidate" ]; then
                font=$candidate
                break
            fi
        done
    fi
    [ -n "${font:-}" ] || font=$(find /usr/share/fonts -name 'LiberationSans-Regular.ttf' -print -quit 2>/dev/null || true)
    if [ -f "$font" ]; then
        cp "$font" "$data/default.ttf"
        printf 'installed %s from %s\n' "$data/default.ttf" "$font"
    else
        printf 'warning: no TTF available for %s\n' "$data/default.ttf" >&2
    fi
fi
