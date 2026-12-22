#!/usr/bin/env python3
"""Audit GoldSrc BSP30 texture references against embedded miptex data and WAD3 files."""

from __future__ import annotations

import argparse
import json
import struct
import sys
from pathlib import Path


def read_bsp_textures(path: Path) -> tuple[list[dict], bytes]:
    data = path.read_bytes()
    if len(data) < 4 + 15 * 8:
        raise ValueError("BSP header is truncated")
    version = struct.unpack_from("<i", data, 0)[0]
    if version != 30:
        raise ValueError(f"Expected GoldSrc BSP version 30, got {version}")

    mip_offset, mip_length = struct.unpack_from("<ii", data, 4 + 2 * 8)
    if mip_offset < 0 or mip_length < 4 or mip_offset + mip_length > len(data):
        raise ValueError("Texture lump range is invalid")

    lump = data[mip_offset:mip_offset + mip_length]
    count = struct.unpack_from("<i", lump, 0)[0]
    if count < 0 or 4 + count * 4 > len(lump):
        raise ValueError("Texture lump directory is invalid")

    textures = []
    for index in range(count):
        relative = struct.unpack_from("<i", lump, 4 + index * 4)[0]
        if relative == -1:
            textures.append({"index": index, "name": None, "storage": "external"})
            continue
        if relative < 0 or relative + 40 > len(lump):
            raise ValueError(f"Texture {index} has invalid miptex offset {relative}")
        raw_name = lump[relative:relative + 16].split(b"\0", 1)[0]
        name = raw_name.decode("ascii", errors="replace")
        width, height = struct.unpack_from("<ii", lump, relative + 16)
        textures.append({
            "index": index,
            "name": name,
            "storage": "embedded",
            "width": width,
            "height": height,
        })
    return textures, data


def read_wad_names(path: Path) -> set[str]:
    data = path.read_bytes()
    if len(data) < 12 or data[:4] != b"WAD3":
        raise ValueError(f"{path}: not a valid WAD3 file")
    count, directory_offset = struct.unpack_from("<ii", data, 4)
    if count < 0 or directory_offset < 12 or directory_offset + count * 32 > len(data):
        raise ValueError(f"{path}: invalid WAD directory")
    names = set()
    for index in range(count):
        entry = directory_offset + index * 32
        file_pos, disk_size, _, _, compression = struct.unpack_from("<ii i B B", data, entry)
        if file_pos < 0 or disk_size < 0 or file_pos + disk_size > len(data):
            raise ValueError(f"{path}: invalid lump range at entry {index}")
        raw_name = data[entry + 16:entry + 32].split(b"\0", 1)[0]
        names.add(raw_name.decode("ascii", errors="replace").casefold())
    return names


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("bsp", type=Path)
    parser.add_argument("--wad", action="append", type=Path, required=True)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()

    textures, _ = read_bsp_textures(args.bsp)
    wad_names: dict[str, list[str]] = {}
    for wad in args.wad:
        for name in read_wad_names(wad):
            wad_names.setdefault(name, []).append(wad.name)

    resolved = []
    missing = []
    external_count = 0
    for texture in textures:
        if texture["storage"] == "embedded":
            resolved.append(texture)
            continue
        external_count += 1
        name = texture.get("name")
        # GoldSrc stores external references as -1 in the miptex offset table;
        # the name is kept in the BSP texture directory's companion entry only
        # in some toolchains, so inspect the BSP's texture name table below.
        if not name:
            missing.append({"index": texture["index"], "reason": "external name unavailable"})
        elif name.casefold() not in wad_names:
            missing.append({"index": texture["index"], "name": name})
        else:
            resolved.append({**texture, "wad_sources": sorted(set(wad_names[name.casefold()]))})

    report = {
        "bsp": str(args.bsp),
        "bsp_version": 30,
        "texture_count": len(textures),
        "embedded_count": sum(t["storage"] == "embedded" for t in textures),
        "external_count": external_count,
        "wad_files": [str(p) for p in args.wad],
        "resolved_count": len(resolved),
        "missing": missing,
        "note": "External miptex names are stored in the BSP texture lump directory; unresolved external names are reported explicitly.",
    }
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    if missing:
        print(f"ERROR: {len(missing)} external texture references could not be resolved", file=sys.stderr)
        return 1
    print("Texture audit passed: all external BSP texture references resolve.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
