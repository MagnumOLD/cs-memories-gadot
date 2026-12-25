#!/usr/bin/env python3
"""Temporarily disambiguate duplicate sequence names before importing all firearm MDLs."""

from __future__ import annotations

import argparse
import json
import shutil
import struct
from collections import defaultdict
from pathlib import Path

WEAPONS = tuple("glock18 usp p228 deagle fiveseven elite m3 xm1014 mac10 tmp mp5 ump45 p90 ak47 m4a1 galil famas aug sg552 awp scout g3sg1 sg550 m249".split())
HEADER_SIZE = 244
SEQUENCE_RECORD_SIZE = 176
SEQUENCE_COUNT_OFFSET = 164


def read_name(data: bytes, offset: int) -> str:
    return data[offset:offset + 32].split(b"\0", 1)[0].decode("latin-1", errors="replace")


def patch(path: Path, backup_dir: Path) -> dict:
    data = bytearray(path.read_bytes())
    if len(data) < HEADER_SIZE or data[:4] != b"IDST" or struct.unpack_from("<i", data, 4)[0] != 10:
        raise ValueError(f"{path}: invalid GoldSrc MDL v10")
    sequence_count, sequence_offset = struct.unpack_from("<ii", data, SEQUENCE_COUNT_OFFSET)
    if not 0 < sequence_count <= 2048 or sequence_offset < HEADER_SIZE or sequence_offset + sequence_count * SEQUENCE_RECORD_SIZE > len(data):
        raise ValueError(f"{path}: invalid sequence table")

    backup_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(path, backup_dir / path.name)
    source = []
    duplicates: dict[str, list[int]] = defaultdict(list)
    for index in range(sequence_count):
        offset = sequence_offset + index * SEQUENCE_RECORD_SIZE
        name = read_name(data, offset)
        if not name:
            raise ValueError(f"{path}: sequence {index} has no name")
        blend_count = struct.unpack_from("<i", data, offset + 120)[0]
        if blend_count != 1:
            raise ValueError(f"{path}: sequence {name} has {blend_count} blends; weapon importer patch expects one")
        duplicates[name.lower()].append(index)
        source.append((index, name, offset))

    new_records = []
    manifest = []
    used = set()
    for index, name, offset in source:
        imported_name = name
        if len(duplicates[name.lower()]) > 1:
            imported_name = f"{name[:22]}_s{index:03d}"
        if imported_name.lower() in used:
            raise ValueError(f"{path}: generated duplicate sequence label {imported_name}")
        used.add(imported_name.lower())
        record = bytearray(data[offset:offset + SEQUENCE_RECORD_SIZE])
        record[:32] = imported_name.encode("latin-1").ljust(32, b"\0")
        new_records.append(bytes(record))
        manifest.append({"index": index, "original_name": name, "imported_name": imported_name})

    if len(new_records) != sequence_count:
        raise ValueError(f"{path}: sequence count unexpectedly changed")
    new_offset = (len(data) + 3) & ~3
    if new_offset > len(data):
        data.extend(b"\0" * (new_offset - len(data)))
    data.extend(b"".join(new_records))
    struct.pack_into("<i", data, SEQUENCE_COUNT_OFFSET, len(new_records))
    struct.pack_into("<i", data, SEQUENCE_COUNT_OFFSET + 4, new_offset)
    struct.pack_into("<i", data, 72, len(data))
    path.write_bytes(data)
    return {"model": path.stem, "sequences": manifest}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("models_dir", type=Path)
    parser.add_argument("--backup-dir", type=Path, required=True)
    parser.add_argument("--manifest", type=Path, required=True)
    args = parser.parse_args()
    args.backup_dir.mkdir(parents=True, exist_ok=True)
    result = {}
    for weapon in WEAPONS:
        path = args.models_dir / weapon / f"v_{weapon}.mdl"
        if not path.is_file():
            raise SystemExit(f"Missing rifle viewmodel: {path}")
        result[weapon] = patch(path, args.backup_dir)
    args.manifest.parent.mkdir(parents=True, exist_ok=True)
    args.manifest.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(f"Viewmodel sequence names made unique for {len(WEAPONS)} original CS16 firearms.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
