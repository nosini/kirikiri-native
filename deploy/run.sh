#!/bin/sh
# Launcher for a prepared game folder. Place beside a copy of krkrsdl3 and
# the game's data/ directory. A launcher may run this script from anywhere,
# so the path handed to the engine must be absolute.
cd "$(dirname "$0")" || exit 1
exec ./krkrsdl3 "$PWD/data" "$@"
