#!/usr/bin/env python3
"""Extract original Counter-Strike 1.6 HUD sprite atlases from hl.zip and convert GoldSrc SPR v2 to PNG."""
from __future__ import annotations

import argparse
import hashlib
import json
import struct
import zipfile
import zlib
from pathlib import Path

BASE_SPRITES = ("640hud1", "640hud2", "640hud3", "640hud7")
SOURCE_PREFIX = "hl/cstrike/sprites/"
# Keep Valve VGUI .res definitions as .res.txt so Godot never treats them as binary resources.
# Refresh the original VGUI reference set alongside the sprite atlases.
UI_RESOURCE_FILES = (
    "resource/ClientScheme.res",
    "resource/GameMenu.res",
    "resource/UI/BuyMenu.res",
    "resource/UI/MainBuyMenu.res",
    "resource/UI/BuyPistols_CT.res",
    "resource/UI/BuyPistols_TER.res",
    "resource/UI/BuyShotguns_CT.res",
    "resource/UI/BuyShotguns_TER.res",
    "resource/UI/BuySubMachineguns_CT.res",
    "resource/UI/BuySubMachineguns_TER.res",
    "resource/UI/BuyRifles_CT.res",
    "resource/UI/BuyRifles_TER.res",
    "resource/UI/BuyMachineguns_CT.res",
    "resource/UI/BuyMachineguns_TER.res",
    "resource/UI/BuyEquipment_CT.res",
    "resource/UI/BuyEquipment_TER.res",
    "autobuy.txt",
    "rebuy.txt",
)


def _png_chunk(kind: bytes, data: bytes) -> bytes:
    checksum = zlib.crc32(kind + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", checksum)


def _write_png(path: Path, width: int, height: int, rgba: bytes) -> None:
    rows = b"".join(
        b"\x00" + rgba[y * width * 4:(y + 1) * width * 4]
        for y in range(height)
    )
    png = b"\x89PNG\r\n\x1a\n"
    png += _png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += _png_chunk(b"IDAT", zlib.compress(rows, 9))
    png += _png_chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def _convert_sprite(data: bytes, name: str) -> dict:
    if len(data) < 42:
        raise ValueError(f"{name}: truncated GoldSrc sprite")
    ident, version, sprite_type, texture_format = struct.unpack_from("<4siii", data, 0)
    if ident != b"IDSP" or version != 2:
        raise ValueError(f"{name}: unsupported sprite header {ident!r} version {version}")
    _radius, atlas_width, atlas_height, frame_count, _beam_length, _sync_type = struct.unpack_from("<fiiifi", data, 16)
    if frame_count != 1:
        raise ValueError(f"{name}: expected one atlas frame, got {frame_count}")

    position = 40
    color_count = struct.unpack_from("<H", data, position)[0]
    position += 2
    if color_count < 1 or color_count > 256 or position + color_count * 3 > len(data):
        raise ValueError(f"{name}: invalid palette size {color_count}")
    palette = [
        tuple(data[position + index * 3:position + index * 3 + 3])
        for index in range(color_count)
    ]
    position += color_count * 3
    frame_type = struct.unpack_from("<i", data, position)[0]
    position += 4
    if frame_type != 0:
        raise ValueError(f"{name}: expected a single frame, got frame type {frame_type}")

    origin_x, origin_y, width, height = struct.unpack_from("<4i", data, position)
    position += 16
    pixels = data[position:position + width * height]
    if width != atlas_width or height != atlas_height or len(pixels) != width * height:
        raise ValueError(f"{name}: invalid atlas dimensions or pixel data")

    rgba = bytearray(width * height * 4)
    for pixel_index, palette_index in enumerate(pixels):
        if palette_index >= len(palette):
            raise ValueError(f"{name}: pixel index {palette_index} outside palette")
        red, green, blue = palette[palette_index]
        # GoldSrc HUD atlases use additive black as transparency.
        alpha = 0 if texture_format == 1 and (red, green, blue) == (0, 0, 0) else 255
        rgba[pixel_index * 4:pixel_index * 4 + 4] = bytes((red, green, blue, alpha))

    return {
        "width": width,
        "height": height,
        "origin": [origin_x, origin_y],
        "version": version,
        "sprite_type": sprite_type,
        "texture_format": texture_format,
        "frames": frame_count,
        "palette_entries": color_count,
        "source_sha256": hashlib.sha256(data).hexdigest(),
        "rgba": bytes(rgba),
    }



def _read_weapon_icon_definitions(archive: zipfile.ZipFile) -> tuple[list[str], dict]:
    atlases = set(BASE_SPRITES)
    weapon_icons = {}
    prefix = SOURCE_PREFIX + "weapon_"
    for source_path in archive.namelist():
        if not source_path.startswith(prefix) or not source_path.endswith(".txt"):
            continue
        weapon_name = source_path[len(prefix):-4]
        definitions = {}
        for line in archive.read(source_path).decode("latin-1").splitlines()[1:]:
            fields = line.split()
            if len(fields) < 7 or fields[0] not in ("weapon", "weapon_s"):
                continue
            try:
                resolution = int(fields[1])
                x, y, width, height = (int(value) for value in fields[3:7])
            except ValueError:
                continue
            if resolution != 640:
                continue
            atlas_name = fields[2]
            atlases.add(atlas_name)
            definitions["active" if fields[0] == "weapon" else "inactive"] = {
                "atlas": atlas_name,
                "region": [x, y, width, height],
            }
        if "active" in definitions and "inactive" in definitions:
            weapon_icons[weapon_name] = definitions
    return sorted(atlases), weapon_icons

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("archive", type=Path)
    parser.add_argument("--root", type=Path, default=Path("."))
    args = parser.parse_args()

    output = args.root / "sprites" / "original_hud"
    manifest = {
        "source_archive_member": SOURCE_PREFIX,
        "source_hud_txt_sha256": None,
        "sprites": {},
        "weapon_icons": {},
        "ui_resources": {},
    }
    with zipfile.ZipFile(args.archive) as archive:
        hud_data = archive.read(SOURCE_PREFIX + "hud.txt")
        output.mkdir(parents=True, exist_ok=True)
        (output / "hud.txt").write_bytes(hud_data)
        manifest["source_hud_txt_sha256"] = hashlib.sha256(hud_data).hexdigest()

        sprite_names, weapon_icons = _read_weapon_icon_definitions(archive)
        manifest["weapon_icons"] = weapon_icons
        for name in sprite_names:
            source_data = archive.read(SOURCE_PREFIX + name + ".spr")
            info = _convert_sprite(source_data, name)
            rgba = info.pop("rgba")
            _write_png(output / (name + ".png"), info["width"], info["height"], rgba)
            manifest["sprites"][name] = info

        ui_output = args.root / "data" / "cs16_original_ui"
        if ui_output.exists():
            for stale_resource in ui_output.rglob("*.res"):
                stale_resource.unlink()
        for relative_path in UI_RESOURCE_FILES:
            source_path = "hl/cstrike/" + relative_path
            resource_data = archive.read(source_path)
            destination_relative = relative_path + ".txt" if relative_path.endswith(".res") else relative_path
            destination = ui_output / destination_relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(resource_data)
            manifest["ui_resources"][relative_path] = hashlib.sha256(resource_data).hexdigest()

    (output / "manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n",
        encoding="utf-8",
    )
    print("CS16 original HUD sprite extraction passed:", len(sprite_names), "atlases and", len(weapon_icons), "weapon icon sets.")


if __name__ == "__main__":
    main()
