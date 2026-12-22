#!/usr/bin/env python3
"""Statically inspect GoldSrc BSP30 embedded textures and external WAD dependencies.

BSP30 stores -1 for external miptex offsets without preserving the external
texture names in the BSP texture lump. Therefore this audit deliberately checks
WAD availability and integrity, but does not claim a name-by-name resolution.
"""

from __future__ import annotations

import argparse
import json
import struct
from pathlib import Path


def checked_range(offset: int, length: int, total: int, label: str) -> None:
    if offset < 0 or length < 0 or offset + length > total:
        raise ValueError(f"{label}: invalid range ({offset}, {length}) for {total} bytes")


def inspect_bsp(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < 4 + 15 * 8:
        raise ValueError("BSP header is truncated")
    version = struct.unpack_from("<i", data, 0)[0]
    if version != 30:
        raise ValueError(f"Expected GoldSrc BSP version 30, got {version}")

    entities_offset, entities_length = struct.unpack_from("<ii", data, 4)
    checked_range(entities_offset, entities_length, len(data), "entity lump")
    entities = data[entities_offset:entities_offset + entities_length].decode("latin-1", errors="replace")
    wad_value = ""
    for line in entities.splitlines():
        if '"wad"' in line:
            parts = line.split('"')
            if len(parts) >= 4 and parts[1] == "wad":
                wad_value = parts[3]
                break

    mip_offset, mip_length = struct.unpack_from("<ii", data, 4 + 2 * 8)
    checked_range(mip_offset, mip_length, len(data), "texture lump")
    if mip_length < 4:
        raise ValueError("Texture lump is truncated")
    lump = data[mip_offset:mip_offset + mip_length]
    count = struct.unpack_from("<i", lump, 0)[0]
    if count < 0 or 4 + count * 4 > len(lump):
        raise ValueError("Texture lump directory is invalid")

    embedded = []
    external_indices = []
    for index in range(count):
        relative = struct.unpack_from("<i", lump, 4 + index * 4)[0]
        if relative == -1:
            external_indices.append(index)
            continue
        if relative < 0 or relative + 40 > len(lump):
            raise ValueError(f"Texture {index} has invalid miptex offset {relative}")
        raw_name = lump[relative:relative + 16].split(b"\\0", 1)[0]
        name = raw_name.decode("ascii", errors="replace")
        width, height = struct.unpack_from("<ii", lump, relative + 16)
        embedded.append({"index": index, "name": name, "width": width, "height": height})

    return {
        "version": version,
        "texture_count": count,
        "embedded_count": len(embedded),
        "external_count": len(external_indices),
        "embedded_textures": embedded,
        "external_texture_indices": external_indices,
        "worldspawn_wad_value": wad_value,
    }


def inspect_wad(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < 12 or data[:4] != b"WAD3":
        raise ValueError(f"{path}: not a valid WAD3 file")
    count, directory_offset = struct.unpack_from("<ii", data, 4)
    if count < 0:
        raise ValueError(f"{path}: negative lump count")
    checked_range(directory_offset, count * 32, len(data), f"{path} directory")
    names = []
    for index in range(count):
        entry = directory_offset + index * 32
        file_pos, disk_size, _, _, _ = struct.unpack_from("<iiiBB", data, entry)
        checked_range(file_pos, disk_size, len(data), f"{path} lump {index}")
        raw_name = data[entry + 16:entry + 32].split(b"\\0", 1)[0]
        names.append(raw_name.decode("ascii", errors="replace"))
    return {"file": str(path), "lump_count": count, "texture_names": names}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("bsp", type=Path)
    parser.add_argument("--wad", action="append", type=Path, required=True)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()

    bsp = inspect_bsp(args.bsp)
    wads = [inspect_wad(path) for path in args.wad]
    expected_wads = {"halflife.wad", "decals.wad", "cs_dust.wad"}
    actual_wads = {Path(item["file"]).name.casefold() for item in wads}
    missing_wads = sorted(expected_wads - actual_wads)

    report = {
        "bsp": str(args.bsp),
        **bsp,
        "wad_archives": [
            {"file": item["file"], "lump_count": item["lump_count"]}
            for item in wads
        ],
        "wad_texture_lump_count": sum(item["lump_count"] for item in wads),
        "missing_required_wads": missing_wads,
        "limitation": "BSP30 marks external miptex offsets as -1 and does not retain their names in the BSP texture lump; this report verifies WAD3 integrity and presence, not one-to-one external texture-name resolution.",
    }
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, indent=2) + "\\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    if missing_wads:
        raise SystemExit(f"Missing required WAD archives: {', '.join(missing_wads)}")
    print("BSP texture dependency audit passed: all required WAD3 archives are present and valid.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
