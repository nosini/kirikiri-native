# Tools

Besides the launcher and engine build, the kit carries three helpers for
getting a game tree into a shape krkrsdl3 can run.

## kirikiri-unpack

```
kirikiri-unpack [--decrypt none|adler|auto] [--out DIR] GAMEDIR
```

Unpacks every `*.xp3` at the top of `GAMEDIR` into `DIR` (default
`GAMEDIR/data`). Base archives go first and `patch*.xp3` last, so a patch
overrides what it patches. The archives stay where they are.

`--decrypt auto` (the default) is for repacks: where the plain bytes do not
look like the file their name promises, the `adler32 & 0xFF` XOR is undone.
Normal archives extract unchanged.

Packed games do not need this — krkrsdl3 reads `data.xp3` in place.

The engine prefers `data.xp3` over a loose `data/`, so a tree that was unpacked
for editing or translation must have the archives moved out of the game folder
for the loose tree to be used. The unpacker leaves them where they are and
does not move anything itself.

## kirikiri-flatten

```
kirikiri-flatten [--copy] [--dry-run] GAMEDIR
```

Moves the media folders a loose tree keeps beside `data/` (`bgm/`, `cv/`,
`se/`, `evecg/`, `syscg/`, … as listed in `system/Initialize.tjs`) into
`data/` itself. That is the one path the engine resolves regardless of the
launcher's working directory; the game's own relative auto paths are not.

The media is hardlinked by default (`--copy` for a copy), existing files under
`data/` win, and `--dry-run` prints what would happen. Only trees with
`data/startup.tjs` are touched.

## kirikiri-install

```
kirikiri-install [--engine PATH] [--flatten] [--force] GAMEDIR
```

Copies `krkrsdl3` and the generic `run.sh` into a game folder, optionally
flattens it, and runs `deploy/prepare-tree.sh` (`.cf`, `default.ttf`). Use it
when a game launcher runs a `.sh` from inside the game folder.

The engine itself can also live once at `~/.local/share/kirikiri/krkrsdl3`;
`deploy/run.sh` looks there.
