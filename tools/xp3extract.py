#!/usr/bin/env python3
"""Minimal XP3 (KiriKiri) lister/extractor, v1 and v2.

Usage:
  xp3extract.py list    data.xp3
  xp3extract.py extract data.xp3 [-o OUTDIR] [--decrypt none|adler|auto]

Handles per-segment zlib/stored data, File/hnfn/elif entries, adlr name
mapping, and the adler32-derived XOR obfuscation used by some repacked
releases (plaintext XOR (adler32(plaintext) & 0xFF), key stored in the
entry's adlr chunk).  --decrypt auto decides once per archive, from entries
whose content can be checked, whether to undo that XOR on every entry.
"""

import argparse
import io
import os
import struct
import sys
import zlib

MAGIC = b"XP3\r\n \x0a\x1a\x8b\x67\x01"


class Reader:
    def __init__(self, f):
        self.f = f

    def read(self, n):
        d = self.f.read(n)
        if len(d) != n:
            raise SystemExit("truncated archive")
        return d

    def u8(self):
        return self.read(1)[0]

    def u16(self):
        return struct.unpack("<H", self.read(2))[0]

    def u32(self):
        return struct.unpack("<I", self.read(4))[0]

    def u64(self):
        return struct.unpack("<Q", self.read(8))[0]


def utf16_name(data):
    return data.decode("utf-16-le", "replace")


def index_offset(r):
    r.f.seek(0)
    if r.read(len(MAGIC)) != MAGIC:
        raise SystemExit("not an XP3 archive (bad magic)")
    main_offset = r.u64()
    r.f.seek(19)
    if r.u32() == 1:  # v2: pointer to extra header, then flags/size/offset
        r.f.seek(main_offset)
        r.u8()               # flags
        r.u64()              # table size
        return r.u64()       # table offset
    return main_offset       # v1


def read_table(r):
    r.f.seek(index_offset(r))
    compressed = r.u8() != 0
    size_comp = r.u64()
    if compressed:
        r.u64()              # original size, unused
    data = r.read(size_comp)
    if compressed:
        data = zlib.decompress(data)
    return io.BytesIO(data)


def parse_entries(table):
    fn_map = {}
    raw = []
    while True:
        head = table.read(4)
        if len(head) < 4:
            break
        size = struct.unpack("<Q", table.read(8))[0]
        raw.append((head, io.BytesIO(table.read(size))))
    # name tables (hnfn/elif) may come before or after the File entries
    for head, payload in raw:
        if head in (b"hnfn", b"eliF"):
            key = struct.unpack("<I", payload.read(4))[0]
            n = struct.unpack("<H", payload.read(2))[0]
            fn_map[key] = utf16_name(payload.read(n * 2))
    entries = []
    for head, payload in raw:
        if head == b"File":
            entries.append(parse_file_entry(payload, fn_map))
        elif head not in (b"hnfn", b"eliF"):
            raise SystemExit("unknown table entry %r" % head)
    return entries


def parse_file_entry(buf, fn_map):
    info = segm = adlr = None
    while True:
        head = buf.read(4)
        if len(head) < 4:
            break
        size = struct.unpack("<Q", buf.read(8))[0]
        body = io.BytesIO(buf.read(size))
        if head == b"info":
            flags = struct.unpack("<I", body.read(4))[0]
            orig = struct.unpack("<Q", body.read(8))[0]
            comp = struct.unpack("<Q", body.read(8))[0]
            n = struct.unpack("<H", body.read(2))[0]
            info = {"flags": flags, "size": orig, "comp": comp,
                    "name": utf16_name(body.read(n * 2))}
        elif head == b"segm":
            segm = []
            while True:
                raw = body.read(28)
                if len(raw) < 28:
                    break
                body.seek(-28, 1)
                segm.append({
                    "flags": struct.unpack("<I", body.read(4))[0],
                    "offset": struct.unpack("<Q", body.read(8))[0],
                    "orig": struct.unpack("<Q", body.read(8))[0],
                    "comp": struct.unpack("<Q", body.read(8))[0],
                })
        elif head == b"adlr":
            adlr = struct.unpack("<I", body.read(4))[0]
        # "time" and unknown chunks are ignored
    if info is None or not segm:
        raise SystemExit("malformed File entry")
    path = fn_map.get(adlr) or info["name"]
    return {"path": clean(path), "size": info["size"], "segments": segm,
            "adlr": adlr}


# Enough magic to tell plain from XORed content for the usual KiriKiri files.
MAGICS = {
    ".png": (b"\x89PNG\r\n\x1a\n",),
    ".jpg": (b"\xff\xd8\xff",),
    ".jpeg": (b"\xff\xd8\xff",),
    ".ogg": (b"OggS",),
    ".opus": (b"OggS",),
    ".wav": (b"RIFF",),
    ".tlg": (b"TLG5.0\x00", b"TLG6.0\x00", b"TLG0.0\x00"),
    ".psb": (b"PSB",),
    ".anm": (b"PSB",),
}

TEXT_EXTS = (".ks", ".tjs", ".txt", ".csv", ".json", ".asd")


def text_score(data):
    """UTF-16LE (zero high bytes) or ASCII. Decoding as cp932 is no use: almost
    every byte is printable there, so XORed UTF-16 would pass as text."""
    if data[:2] in (b"\xff\xfe", b"\xfe\xff"):
        return 1.0
    sample = data[:4096]
    if not sample:
        return 1.0
    high = sample[1::2]
    zero_high = sum(1 for byte in high if byte == 0) / max(1, len(high))
    ascii_bytes = sum(1 for byte in sample if byte in (9, 10, 13) or 32 <= byte < 127)
    return max(zero_high, ascii_bytes / len(sample))


def plausible(path, data):
    ext = os.path.splitext(path)[1].lower()
    magic = MAGICS.get(ext)
    if magic:
        return any(data.startswith(m) for m in magic)
    if ext in TEXT_EXTS:
        return text_score(data) > 0.8
    return True


def can_check(path):
    ext = os.path.splitext(path)[1].lower()
    return ext in MAGICS or ext in TEXT_EXTS


def clean(path):
    path = path.replace("\\", "/").lstrip("/")
    parts = [p for p in path.split("/") if p not in ("", ".", "..")]
    if parts and parts[0].endswith(":"):
        parts = parts[1:]
    return "/".join(parts)


def read_entry(r, entry):
    chunks = []
    for s in entry["segments"]:
        r.f.seek(s["offset"])
        if s["flags"] & 7:
            chunks.append(zlib.decompress(r.read(s["comp"])))
        else:
            chunks.append(r.read(s["orig"]))
    return b"".join(chunks)


def xor_bytes(data, key):
    return bytes(b ^ key for b in data)


def detect_xor(r, entries):
    """Decide once per archive whether its entries are XORed."""
    xor_votes = plain_votes = checked = 0
    keyed = False
    for entry in entries:
        key = entry.get("adlr")
        if key is None or not key & 0xFF:
            continue
        keyed = True
        if not can_check(entry["path"]):
            continue
        if checked >= 32:
            break
        key &= 0xFF
        raw = read_entry(r, entry)
        alt = xor_bytes(raw, key)
        ext = os.path.splitext(entry["path"])[1].lower()
        if ext in MAGICS:
            raw_ok = plausible(entry["path"], raw)
            alt_ok = plausible(entry["path"], alt)
            if alt_ok and not raw_ok:
                xor_votes += 1
            elif raw_ok and not alt_ok:
                plain_votes += 1
            else:
                continue
        else:
            raw_score = text_score(raw)
            alt_score = text_score(alt)
            if alt_score > 0.8 and alt_score >= raw_score + 0.2:
                xor_votes += 1
            elif raw_score > 0.8 and raw_score >= alt_score + 0.2:
                plain_votes += 1
            else:
                continue
        checked += 1
    if not keyed:
        return False
    if not checked:
        return None
    return xor_votes > plain_votes


def extract(r, entry, outdir, decrypt, xor=False):
    data = read_entry(r, entry)
    key = entry.get("adlr")
    if key is not None and key & 0xFF:
        if decrypt == "adler":
            data = xor_bytes(data, key & 0xFF)
        elif decrypt == "auto" and xor:
            data = xor_bytes(data, key & 0xFF)
    dest = os.path.join(outdir, entry["path"])
    os.makedirs(os.path.dirname(dest) or outdir, exist_ok=True)
    with open(dest, "wb") as f:
        f.write(data)
    return len(data)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("command", choices=("list", "extract"))
    ap.add_argument("archive")
    ap.add_argument("-o", "--out", default="xp3-out")
    ap.add_argument("--decrypt", choices=("none", "adler", "auto"), default="none",
                    help="adler: undo XOR with adler32(plaintext)&0xFF; "
                         "auto: only where the plain bytes look wrong")
    args = ap.parse_args()

    with open(args.archive, "rb") as f:
        r = Reader(f)
        entries = parse_entries(read_table(r))
        total = sum(e["size"] for e in entries)
        print("%d entries, %d bytes uncompressed" % (len(entries), total))
        if args.command == "list":
            for e in entries:
                print("%12d  %s" % (e["size"], e["path"]))
        else:
            xor = False
            if args.decrypt == "auto":
                verdict = detect_xor(r, entries)
                if verdict is None:
                    print("warning: %s: decryption could not be verified; "
                          "entries left as written" % args.archive,
                          file=sys.stderr)
                else:
                    xor = verdict
            for e in entries:
                extract(r, e, args.out, args.decrypt, xor)
            print("extracted to %s" % args.out)


if __name__ == "__main__":
    main()
