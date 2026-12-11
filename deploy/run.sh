#!/bin/sh
# Generic KiriKiri launcher.
#
# Runs a game with krkrsdl3 and finds the engine and the game data itself, so
# the same script works for any KiriKiri title:
#
#   run.sh [GAMEDIR] [engine arguments...]
#
# With no GAMEDIR it uses the folder this script is in, which is what a
# game launcher needs when it runs the .sh from inside the game folder.
#
# Engine lookup order: $KRKRSDL3, beside this script, ../dist, ../, then
# $XDG_DATA_HOME/kirikiri (or ~/.local/share/kirikiri), then PATH.
set -eu

self=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)

find_engine() {
    for candidate in "${KRKRSDL3:-}" \
                     "$self/krkrsdl3" \
                     "$self/../dist/krkrsdl3" \
                     "$self/../krkrsdl3" \
                     "${XDG_DATA_HOME:-$HOME/.local/share}/kirikiri/krkrsdl3" \
                     "$HOME/.local/share/kirikiri/krkrsdl3"; do
        [ -n "$candidate" ] || continue
        if [ -x "$candidate" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    command -v krkrsdl3 2>/dev/null || return 1
}

game=$self
if [ "$#" -gt 0 ]; then
    case $1 in
        -*) ;;
        *)
            [ -d "$1" ] || { printf 'no such game directory: %s\n' "$1" >&2; exit 1; }
            game=$1
            shift
            ;;
    esac
fi
game=$(CDPATH='' cd -- "$game" && pwd)

engine=$(find_engine) || {
    printf 'krkrsdl3 not found: set KRKRSDL3 or install it in %s\n' \
           "${XDG_DATA_HOME:-$HOME/.local/share}/kirikiri/" >&2
    exit 1
}
case $engine in
    /*) ;;
    */*) engine=$(CDPATH='' cd -- "$(dirname -- "$engine")" && pwd)/$(basename -- "$engine") ;;
esac

# The engine is given the directory holding startup.tjs. Games that were not
# unpacked keep it packed in data.xp3, which the engine reads in place.
if [ -f "$game/startup.tjs" ]; then
    data=$game
elif [ -f "$game/data/startup.tjs" ]; then
    data=$game/data
elif [ -n "$(find "$game" -maxdepth 1 -iname '*.xp3' -print -quit 2>/dev/null)" ]; then
    data=$game
else
    printf 'No KiriKiri data in %s: no startup.tjs, data/ or *.xp3\n' "$game" >&2
    exit 1
fi

cd "$game" || exit 1
exec "$engine" "$data" "$@"
