#!/usr/bin/env bash
# Build krkrsdl3 (Linux) from source: vcpkg dependencies + the engine.
#
# Usage: VCPKG_ROOT=/path/to/vcpkg ./build-engine.sh [output-dir]
#
# The clone of vcpkg must be complete (not shallow): krkrsdl3_build pins a
# baseline commit that a shallow clone does not contain.
set -euo pipefail

# The patches in patches/ are made against these mirrored krkrsdl3 revisions.
KRKRSDL3_BUILD_URL=${KRKRSDL3_BUILD_URL:-https://github.com/nosini/krkrsdl3_build}
KRKRSDL3_CPP_URL=${KRKRSDL3_CPP_URL:-https://github.com/nosini/krkrsdl3}
KRKRSDL3_BUILD_REV=23be2f0b20810824744dbf3ec8f2f1859b52e33f
KRKRSDL3_CPP_REV=78ed4992f43543bf19272117db7889d0bd2dc307

here=$(cd "$(dirname "$0")/.." && pwd)
out=${1:-$here/build/out}
VCPKG_ROOT=${VCPKG_ROOT:-$out/vcpkg}
export VCPKG_ROOT

mkdir -p "$out"
if [ -n "${VCPKG_DOWNLOADS:-}" ]; then
    mkdir -p "$VCPKG_DOWNLOADS"
fi

if [ ! -x "$VCPKG_ROOT/vcpkg" ]; then
    git clone https://github.com/microsoft/vcpkg "$VCPKG_ROOT"
    "$VCPKG_ROOT/bootstrap-vcpkg.sh" -disableMetrics
fi

if [ ! -d "$out/krkrsdl3_build/.git" ]; then
    git clone "$KRKRSDL3_BUILD_URL" "$out/krkrsdl3_build"
fi

if [ "$(git -C "$out/krkrsdl3_build" rev-parse HEAD)" != "$KRKRSDL3_BUILD_REV" ]; then
    if [ -z "$(git -C "$out/krkrsdl3_build" status --porcelain)" ]; then
        git -C "$out/krkrsdl3_build" checkout --detach "$KRKRSDL3_BUILD_REV"
    else
        echo "note: $out/krkrsdl3_build has local changes; not changing its revision" >&2
    fi
fi

# .gitmodules in krkrsdl3_build points at the removed upstream URL, so clone
# cpp from the mirror directly instead of using git submodule update.
if [ ! -e "$out/krkrsdl3_build/cpp/.git" ]; then
    rmdir "$out/krkrsdl3_build/cpp" 2>/dev/null || true
    git clone "$KRKRSDL3_CPP_URL" "$out/krkrsdl3_build/cpp"
fi

if [ "$(git -C "$out/krkrsdl3_build/cpp" rev-parse HEAD)" != "$KRKRSDL3_CPP_REV" ]; then
    if [ -z "$(git -C "$out/krkrsdl3_build/cpp" status --porcelain)" ]; then
        git -C "$out/krkrsdl3_build/cpp" checkout --detach "$KRKRSDL3_CPP_REV"
    else
        echo "note: $out/krkrsdl3_build/cpp has local changes; not changing its revision" >&2
    fi
fi

# SDL3 menu bar for Window.menu (Linux). The patches are against the revisions
# pinned by krkrsdl3_build; a newer pin needs a rebase.
apply_patch() {
    local repo=$1 patch=$2
    if git -C "$repo" apply --check "$patch" 2>/dev/null; then
        git -C "$repo" apply "$patch"
        echo "applied $(basename "$patch")"
    elif git -C "$repo" apply --reverse --check "$patch" 2>/dev/null; then
        echo "$(basename "$patch") already applied"
    else
        echo "error: $(basename "$patch") does not apply; the engine revision changed" >&2
        exit 1
    fi
}

if [ -f "$here/patches/krkrsdl3-build-menu.patch" ]; then
    apply_patch "$out/krkrsdl3_build" "$here/patches/krkrsdl3-build-menu.patch"
fi
if [ -f "$here/patches/window-menu.patch" ]; then
    apply_patch "$out/krkrsdl3_build/cpp" "$here/patches/window-menu.patch"
fi
# Mouse wheel: correct direction, cursor position and smooth-scroll deltas.
# Applies on top of window-menu.patch.
if [ -f "$here/patches/mouse-wheel.patch" ]; then
    apply_patch "$out/krkrsdl3_build/cpp" "$here/patches/mouse-wheel.patch"
fi
# Word wrapping for KAG3 MessageLayer and HistoryLayer.
if [ -f "$here/patches/word-wrap.patch" ]; then
    apply_patch "$out/krkrsdl3_build/cpp" "$here/patches/word-wrap.patch"
fi

cd "$out/krkrsdl3_build"
cmake --preset "Linux Config"
cmake --build --preset "Linux Release Build" -j "$(nproc)"

binary=$out/krkrsdl3_build/out/linux/Release/krkrsdl3
install -D -m755 "$binary" "$here/dist/krkrsdl3"
printf 'Built %s\nInstalled %s\n' "$binary" "$here/dist/krkrsdl3"
