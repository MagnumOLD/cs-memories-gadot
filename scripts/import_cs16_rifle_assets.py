#!/usr/bin/env python3
"""Import the user's licensed CS 1.6 rifle MDLs and weapon WAVs from the archived HL install."""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import shutil
import struct
import zipfile
from pathlib import Path

PISTOLS = ("glock18", "usp", "p228", "deagle", "fiveseven", "elite")
SHOTGUNS = ("m3", "xm1014")
SMGS = ("mac10", "tmp", "mp5", "ump45", "p90")
RIFLES = ("ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550")
MACHINE_GUNS = ("m249",)
FIREARMS = (*PISTOLS, *SHOTGUNS, *SMGS, *RIFLES, *MACHINE_GUNS)
ROLES = {"v": "viewmodel", "p": "playermodel", "w": "worldmodel"}
KNIFE_ROLES = {"v": "viewmodel", "p": "playermodel", "w": "worldmodel"}
EFFECT_SPRITES = tuple(f"muzzleflash{i}.spr" for i in range(1, 5)) + tuple(f"wall_puff{i}.spr" for i in range(1, 5))
BULLET_DECALS = tuple(f"{{shot{i}" for i in range(1, 6))
HEADER_SIZE = 244
BONE_RECORD_SIZE = 112
SEQUENCE_RECORD_SIZE = 176
BODYPART_RECORD_SIZE = 76


def c_string(data: bytes, offset: int, size: int) -> str:
    return data[offset:offset + size].split(b"\0", 1)[0].decode("latin-1", errors="replace")


def inspect_mdl(data: bytes, label: str) -> dict:
    if len(data) < HEADER_SIZE or data[:4] != b"IDST":
        raise ValueError(f"{label}: invalid GoldSrc MDL header")
    version = struct.unpack_from("<i", data, 4)[0]
    declared_length = struct.unpack_from("<i", data, 72)[0]
    if version != 10 or declared_length not in (0, len(data)):
        raise ValueError(f"{label}: invalid MDL version/length ({version}, {declared_length})")
    bone_count, bone_offset = struct.unpack_from("<ii", data, 140)
    sequence_count, sequence_offset = struct.unpack_from("<ii", data, 164)
    bodypart_count, bodypart_offset = struct.unpack_from("<ii", data, 204)
    if not 0 < bone_count <= 128 or bone_offset < HEADER_SIZE or bone_offset + bone_count * BONE_RECORD_SIZE > len(data):
        raise ValueError(f"{label}: invalid bone table")
    if not 0 < sequence_count <= 2048 or sequence_offset < HEADER_SIZE or sequence_offset + sequence_count * SEQUENCE_RECORD_SIZE > len(data):
        raise ValueError(f"{label}: invalid sequence table")
    if not 0 < bodypart_count <= 32 or bodypart_offset < HEADER_SIZE or bodypart_offset + bodypart_count * BODYPART_RECORD_SIZE > len(data):
        raise ValueError(f"{label}: invalid bodypart table")
    bones = [c_string(data, bone_offset + i * BONE_RECORD_SIZE, 32) for i in range(bone_count)]
    sequences = []
    for i in range(sequence_count):
        offset = sequence_offset + i * SEQUENCE_RECORD_SIZE
        name = c_string(data, offset, 32)
        fps = struct.unpack_from("<f", data, offset + 32)[0]
        frames = struct.unpack_from("<i", data, offset + 56)[0]
        blends = struct.unpack_from("<i", data, offset + 120)[0]
        animation_offset = struct.unpack_from("<i", data, offset + 124)[0]
        if not name or fps <= 0 or frames <= 0 or not 1 <= blends <= 9:
            raise ValueError(f"{label}: invalid sequence descriptor {i}")
        if animation_offset <= 0 or animation_offset + blends * bone_count * 12 > len(data):
            raise ValueError(f"{label}: invalid animation data for {name}")
        sequences.append({"index": i, "name": name, "fps": round(fps, 4), "frames": frames, "blends": blends})
    attachment_count, attachment_offset = struct.unpack_from("<ii", data, 212)
    if not 0 <= attachment_count <= 32:
        raise ValueError(f"{label}: invalid attachment count")
    if attachment_count and (attachment_offset < HEADER_SIZE or attachment_offset + attachment_count * 88 > len(data)):
        raise ValueError(f"{label}: invalid attachment table")
    attachments = []
    for i in range(attachment_count):
        offset = attachment_offset + i * 88
        attachment_name = c_string(data, offset, 32)
        attachment_type, attachment_bone = struct.unpack_from("<ii", data, offset + 32)
        origin = struct.unpack_from("<3f", data, offset + 40)
        axes = [struct.unpack_from("<3f", data, offset + 52 + axis * 12) for axis in range(3)]
        if not 0 <= attachment_bone < bone_count:
            raise ValueError(f"{label}: attachment {i} references invalid bone {attachment_bone}")
        attachments.append({
            "index": i,
            "name": attachment_name,
            "type": attachment_type,
            "bone": attachment_bone,
            "origin": [round(value, 6) for value in origin],
            "axes": [[round(value, 6) for value in axis] for axis in axes],
        })

    texture_count, texture_offset = struct.unpack_from("<ii", data, 180)
    texture_data_offset = struct.unpack_from("<i", data, 188)[0]
    skinref_count, skin_family_count, skin_offset = struct.unpack_from("<iii", data, 192)
    if not 0 < texture_count <= 100 or texture_offset < HEADER_SIZE or texture_offset + texture_count * 80 > len(data):
        raise ValueError(f"{label}: invalid texture table")
    if not 0 < skinref_count <= 100 or not 0 < skin_family_count <= 100 or skin_offset < HEADER_SIZE:
        raise ValueError(f"{label}: invalid skin reference table")
    if skin_offset + skinref_count * skin_family_count * 2 > len(data):
        raise ValueError(f"{label}: truncated skin reference table")

    textures = []
    for i in range(texture_count):
        offset = texture_offset + i * 80
        name = c_string(data, offset, 64)
        flags, width, height, pixel_offset = struct.unpack_from("<4i", data, offset + 64)
        pixel_end = pixel_offset + width * height
        if not name or width <= 0 or height <= 0 or pixel_offset < texture_data_offset:
            raise ValueError(f"{label}: invalid embedded texture record {i}")
        if pixel_end + 768 > len(data):
            raise ValueError(f"{label}: truncated embedded texture {name}")
        textures.append({
            "index": i,
            "name": name,
            "flags": flags,
            "width": width,
            "height": height,
            "pixel_offset": pixel_offset,
        })

    skinrefs = list(struct.unpack_from("<" + "h" * (skinref_count * skin_family_count), data, skin_offset))
    default_skin = skinrefs[:skinref_count]
    bodyparts = []
    mesh_texture_map = {}
    for i in range(bodypart_count):
        offset = bodypart_offset + i * BODYPART_RECORD_SIZE
        bodypart_name = c_string(data, offset, 64)
        model_count, _base, model_offset = struct.unpack_from("<iii", data, offset + 64)
        if model_count < 1 or model_offset < HEADER_SIZE or model_offset + model_count * 112 > len(data):
            raise ValueError(f"{label}: invalid model table for bodypart {bodypart_name}")
        models = []
        for model_index in range(model_count):
            current_model = model_offset + model_index * 112
            model_name = c_string(data, current_model, 64)
            mesh_count, mesh_offset = struct.unpack_from("<ii", data, current_model + 72)
            if mesh_count < 1 or mesh_offset < HEADER_SIZE or mesh_offset + mesh_count * 20 > len(data):
                raise ValueError(f"{label}: invalid mesh table for {bodypart_name}/{model_name}")
            mesh_textures = []
            for mesh_index in range(mesh_count):
                mesh_record = mesh_offset + mesh_index * 20
                _triangles, _triangle_offset, skinref, _normals, _normal_offset = struct.unpack_from("<5i", data, mesh_record)
                if not 0 <= skinref < len(default_skin):
                    raise ValueError(f"{label}: invalid skin reference in {bodypart_name}/{model_name}")
                texture_index = default_skin[skinref]
                if not 0 <= texture_index < len(textures):
                    raise ValueError(f"{label}: invalid texture index in {bodypart_name}/{model_name}")
                mesh_textures.append(textures[texture_index]["name"])
            models.append({
                "index": model_index,
                "name": model_name,
                "textures": mesh_textures,
            })
        bodyparts.append({
            "name": bodypart_name,
            "models": models,
        })
        if models:
            mesh_texture_map[bodypart_name] = models[0]["textures"]

    return {
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "bones": bone_count,
        "bone_names": bones,
        "attachments": attachments,
        "sequences": sequences,
        "textures": textures,
        "mesh_texture_map": mesh_texture_map,
        "bodyparts": bodyparts,
    }


def convert_goldsrc_mdl_texture_to_tga(data: bytes, texture: dict, label: str) -> bytes:
    """Extract one embedded GoldSrc MDL paletted texture as a 32-bit RGBA TGA."""
    width = int(texture["width"])
    height = int(texture["height"])
    pixel_offset = int(texture["pixel_offset"])
    flags = int(texture["flags"])
    pixel_end = pixel_offset + width * height
    if width <= 0 or height <= 0 or pixel_end + 768 > len(data):
        raise ValueError(f"{label}: invalid texture pixel/palette range for {texture['name']}")
    pixels = data[pixel_offset:pixel_end]
    palette = data[pixel_end:pixel_end + 768]
    bgra = bytearray()
    for index in pixels:
        red, green, blue = palette[index * 3:index * 3 + 3]
        alpha = 0 if (flags & 0x0040 and index == 255) else 255
        bgra.extend((blue, green, red, alpha))
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, width, height, 32, 0x28)
    return header + bgra


def import_mdl_textures(data: bytes, info: dict, root: Path, weapon: str, role_name: str, label: str) -> None:
    texture_files = []
    for texture in info.get("textures", []):
        converted = convert_goldsrc_mdl_texture_to_tga(data, texture, label)
        filename = f"{Path(texture['name']).stem.lower()}.tga"
        destination = root / "models" / "weapons" / weapon / "textures" / role_name / filename
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(converted)
        texture_files.append({
            "name": texture["name"],
            "file": destination.relative_to(root).as_posix(),
            "width": texture["width"],
            "height": texture["height"],
            "flags": texture["flags"],
            "bytes": len(converted),
            "sha256": hashlib.sha256(converted).hexdigest(),
        })
    info["texture_files"] = texture_files


def open_source_archive(path: Path) -> zipfile.ZipFile:
    outer = zipfile.ZipFile(path)
    names = outer.namelist()
    nested = next((name for name in names if name.lower().endswith("hl.zip")), None)
    if nested is None:
        if any(name.startswith("hl/cstrike/models/") for name in names):
            return outer
        raise ValueError("The licensed archive does not contain hl.zip or an extracted hl/ tree")
    return zipfile.ZipFile(io.BytesIO(outer.read(nested)))


def convert_goldsrc_sprite_to_tga(data: bytes, label: str) -> bytes:
    """Convert a single-frame paletted GoldSrc SPR v2 image to RGBA TGA."""
    if len(data) < 42 or data[:4] != b"IDSP":
        raise ValueError(f"{label}: invalid GoldSrc sprite header")
    version = struct.unpack_from("<i", data, 4)[0]
    texture_format = struct.unpack_from("<i", data, 12)[0]
    width, height, frame_count = struct.unpack_from("<iii", data, 20)
    if version != 2 or frame_count < 1 or width <= 0 or height <= 0:
        raise ValueError(f"{label}: unsupported sprite version/frame layout")
    palette_count = struct.unpack_from("<H", data, 40)[0]
    if not 1 <= palette_count <= 256:
        raise ValueError(f"{label}: invalid sprite palette size {palette_count}")
    palette_start = 42
    palette_end = palette_start + palette_count * 3
    if palette_end + 20 > len(data):
        raise ValueError(f"{label}: truncated sprite palette/frame")
    frame_type = struct.unpack_from("<i", data, palette_end)[0]
    if frame_type != 0:
        raise ValueError(f"{label}: grouped sprite frames are not supported")
    origin_x, origin_y, frame_width, frame_height = struct.unpack_from("<iiii", data, palette_end + 4)
    pixel_start = palette_end + 20
    pixel_end = pixel_start + frame_width * frame_height
    if frame_width != width or frame_height != height or pixel_end > len(data):
        raise ValueError(f"{label}: sprite frame dimensions or byte length mismatch")
    palette = data[palette_start:palette_end]
    rgba_bgra = bytearray()
    for index in data[pixel_start:pixel_end]:
        color_offset = index * 3
        if color_offset + 2 >= len(palette):
            raise ValueError(f"{label}: pixel references an invalid palette index")
        red, green, blue = palette[color_offset:color_offset + 3]
        alpha = 0 if texture_format == 3 and index == 255 else 255
        rgba_bgra.extend((blue, green, red, alpha))
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, frame_width, frame_height, 32, 0x28)
    return header + rgba_bgra


def convert_wad3_miptex_to_tga(wad_data: bytes, texture_name: str) -> bytes:
    """Extract one paletted WAD3 mip texture as RGBA TGA; masked index 255 stays transparent."""
    if len(wad_data) < 12 or wad_data[:4] != b"WAD3":
        raise ValueError("Invalid WAD3 decal archive")
    lump_count, directory_offset = struct.unpack_from("<ii", wad_data, 4)
    if lump_count <= 0 or directory_offset < 12 or directory_offset + lump_count * 32 > len(wad_data):
        raise ValueError("Invalid WAD3 directory")
    lump = None
    for index in range(lump_count):
        entry_offset = directory_offset + index * 32
        file_offset, disk_size, _size = struct.unpack_from("<iii", wad_data, entry_offset)
        compression = wad_data[entry_offset + 13]
        name = c_string(wad_data, entry_offset + 16, 16)
        if name.lower() != texture_name.lower():
            continue
        if compression != 0 or file_offset < 0 or disk_size <= 40 or file_offset + disk_size > len(wad_data):
            raise ValueError(f"{texture_name}: unsupported or invalid WAD3 lump")
        lump = wad_data[file_offset:file_offset + disk_size]
        break
    if lump is None:
        raise ValueError(f"WAD3 decal texture is missing: {texture_name}")
    width, height = struct.unpack_from("<ii", lump, 16)
    mip_offsets = struct.unpack_from("<4i", lump, 24)
    if width <= 0 or height <= 0 or mip_offsets[0] < 40:
        raise ValueError(f"{texture_name}: invalid mip texture dimensions")
    base_start = mip_offsets[0]
    base_end = base_start + width * height
    palette_offset = base_end + (width // 2) * (height // 2) + (width // 4) * (height // 4) + (width // 8) * (height // 8)
    if palette_offset + 2 > len(lump):
        raise ValueError(f"{texture_name}: truncated mip texture")
    palette_count = struct.unpack_from("<H", lump, palette_offset)[0]
    palette_start = palette_offset + 2
    if palette_count < 256 or palette_start + palette_count * 3 > len(lump):
        raise ValueError(f"{texture_name}: invalid decal palette")
    palette = lump[palette_start:palette_start + palette_count * 3]
    bgra = bytearray()
    for index in lump[base_start:base_end]:
        offset = index * 3
        red, green, blue = palette[offset:offset + 3]
        alpha = 0 if index == 255 else 255
        bgra.extend((blue, green, red, alpha))
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, width, height, 32, 0x28)
    return header + bgra


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("archive", type=Path, help="Artifact ZIP containing the user's original hl.zip")
    parser.add_argument("--root", type=Path, default=Path("."))
    args = parser.parse_args()
    root = args.root.resolve()
    source = open_source_archive(args.archive)
    names = set(source.namelist())
    report = {
        "source": "user-provided licensed CS 1.6 installation archive",
        "weapons": {},
        "sounds": [],
        "scope_sprites": [],
        "effect_sprites": [],
        "decal_textures": [],
        "additional_sounds": [],
    }

    for weapon in FIREARMS:
        models = {}
        for role, role_name in ROLES.items():
            filename = f"{role}_{weapon}.mdl"
            source_path = f"hl/cstrike/models/{filename}"
            if source_path not in names:
                raise SystemExit(f"Missing original {role_name}: {source_path}")
            data = source.read(source_path)
            info = inspect_mdl(data, source_path)
            import_mdl_textures(data, info, root, weapon, role_name, source_path)
            destination = root / "models" / "weapons" / weapon / filename
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(data)
            models[role_name] = info

        viewmodel = models["viewmodel"]
        if not viewmodel["sequences"]:
            raise SystemExit(f"{weapon}: viewmodel has no original animation sequences")
        report["weapons"][weapon] = models

    # The original knife is a separate GoldSrc weapon set, not a rifle.
    knife_models = {}
    for role, role_name in KNIFE_ROLES.items():
        filename = f"{role}_knife.mdl"
        source_path = f"hl/cstrike/models/{filename}"
        if source_path not in names:
            raise SystemExit(f"Missing original knife {role_name}: {source_path}")
        data = source.read(source_path)
        info = inspect_mdl(data, source_path)
        import_mdl_textures(data, info, root, "knife", role_name, source_path)
        destination = root / "models" / "weapons" / "knife" / filename
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        knife_models[role_name] = info
    report["weapons"]["knife"] = knife_models

    # Import the complete original CS weapon sound bank, not only rifle samples.
    # This includes pistol, knife and equipment sounds needed by later gameplay wiring.
    sound_paths = sorted(
        name for name in names
        if name.startswith("hl/cstrike/sound/weapons/")
        and name.lower().endswith(".wav")
    )
    for source_path in sound_paths:
        data = source.read(source_path)
        if len(data) < 12 or data[:4] != b"RIFF" or data[8:12] != b"WAVE":
            raise SystemExit(f"Invalid original WAV file: {source_path}")
        filename = Path(source_path).name
        destination = root / "sound" / "weapons" / filename
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        report["sounds"].append({
            "file": filename,
            "source_path": source_path,
            "bytes": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
        })

    # Import the original player, radio and item sound banks without pulling in
    # unrelated ambient/music content. Prefer Counter-Strike files over shared HL files.
    seen_additional_sound_paths = set()
    for sound_root in ("hl/cstrike/sound", "hl/sound"):
        for sound_dir in ("player", "radio", "items"):
            source_prefix = f"{sound_root}/{sound_dir}/"
            for source_path in sorted(
                name for name in names
                if name.startswith(source_prefix)
                and name.lower().endswith(".wav")
                and Path(name).name.lower() != "vip.wav"
            ):
                relative_path = source_path[len(sound_root) + 1:]
                if relative_path in seen_additional_sound_paths:
                    continue
                seen_additional_sound_paths.add(relative_path)
                destination = root / "sound" / relative_path
                data = source.read(source_path)
                if len(data) < 12 or data[:4] != b"RIFF" or data[8:12] != b"WAVE":
                    raise SystemExit(f"Invalid original player/item WAV file: {source_path}")
                destination.parent.mkdir(parents=True, exist_ok=True)
                if not destination.exists() or destination.read_bytes() != data:
                    destination.write_bytes(data)
                report["additional_sounds"].append({
                    "file": relative_path,
                    "source_path": source_path,
                    "bytes": len(data),
                    "sha256": hashlib.sha256(data).hexdigest(),
                })

    # Preserve original optic-related sprites for a later exact scope conversion.
    scope_sprite_paths = sorted(
        name for name in names
        if name.lower().startswith("hl/cstrike/sprites/")
        and any(token in Path(name).name.lower() for token in ("scope", "zoom"))
        and Path(name).suffix.lower() in {".spr", ".tga", ".bmp", ".png"}
    )
    for source_path in scope_sprite_paths:
        data = source.read(source_path)
        filename = Path(source_path).name
        destination = root / "sprites" / "original_scope" / filename
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        sprite_entry = {
            "file": filename,
            "source_path": source_path,
            "bytes": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
        }
        if filename.lower() == "sniper_scope.spr":
            converted = convert_goldsrc_sprite_to_tga(data, source_path)
            converted_path = destination.with_suffix(".tga")
            converted_path.write_bytes(converted)
            sprite_entry["converted_to"] = converted_path.relative_to(root).as_posix()
            sprite_entry["converted_bytes"] = len(converted)
        report["scope_sprites"].append(sprite_entry)

    # Preserve original muzzle-flash and wall-puff sprites as raw SPR plus native TGA textures.
    for filename in EFFECT_SPRITES:
        source_path = f"hl/cstrike/sprites/{filename}"
        if source_path not in names:
            raise SystemExit(f"Missing original CS effect sprite: {source_path}")
        data = source.read(source_path)
        raw_destination = root / "sprites" / "original_effects" / filename
        raw_destination.parent.mkdir(parents=True, exist_ok=True)
        raw_destination.write_bytes(data)
        converted = convert_goldsrc_sprite_to_tga(data, source_path)
        converted_destination = raw_destination.with_suffix(".tga")
        converted_destination.write_bytes(converted)
        report["effect_sprites"].append({
            "file": filename,
            "source_path": source_path,
            "converted_to": converted_destination.relative_to(root).as_posix(),
            "bytes": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
        })

    # GoldSrc bullet-hole decals are masked mip textures in decals.wad.
    decals_path = "hl/cstrike/decals.wad"
    if decals_path not in names:
        raise SystemExit("Original Counter-Strike decals.wad is missing")
    decals_wad = source.read(decals_path)
    for texture_name in BULLET_DECALS:
        converted = convert_wad3_miptex_to_tga(decals_wad, texture_name)
        output_name = texture_name.lstrip("{")
        destination = root / "textures" / "decals" / f"{output_name}.tga"
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(converted)
        report["decal_textures"].append({
            "name": texture_name,
            "file": destination.relative_to(root).as_posix(),
            "bytes": len(converted),
            "sha256": hashlib.sha256(converted).hexdigest(),
        })

    materials_path = "hl/cstrike/sound/materials.txt"
    if materials_path not in names:
        raise SystemExit("Original Counter-Strike sound/materials.txt is missing")
    materials = source.read(materials_path)
    materials_destination = root / "data" / "cs16_materials.txt"
    materials_destination.parent.mkdir(parents=True, exist_ok=True)
    materials_destination.write_bytes(materials)

    report_path = root / "data" / "cs16_rifle_source_audit.json"
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"Imported {len(FIREARMS)} original firearm sets plus the original knife, {len(report['sounds'])} weapon WAV files, {len(report['effect_sprites'])} effect sprites and {len(report['decal_textures'])} bullet decals.")
    print(f"Source audit: {report_path.relative_to(root)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
