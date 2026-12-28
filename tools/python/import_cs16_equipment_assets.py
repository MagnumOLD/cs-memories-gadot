#!/usr/bin/env python3
"""Import byte-identical CS 1.6 world models for dropped grenades and C4 pickups."""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import struct
import zipfile
import zlib
from pathlib import Path

EQUIPMENT_MODELS = {
    "hegrenade": "w_hegrenade.mdl",
    "flashbang": "w_flashbang.mdl",
    "smokegrenade": "w_smokegrenade.mdl",
    "c4_backpack": "w_backpack.mdl",
    "c4_planted": "w_c4.mdl",
}

VIEWMODEL_MODELS = {
    "hegrenade": "v_hegrenade.mdl",
    "flashbang": "v_flashbang.mdl",
    "smokegrenade": "v_smokegrenade.mdl",
    "c4": "v_c4.mdl",
}


def open_source_archive(path: Path) -> zipfile.ZipFile:
    outer = zipfile.ZipFile(path)
    nested = next((name for name in outer.namelist() if name.lower().endswith("hl.zip")), None)
    if nested is None:
        if any(name.startswith("hl/cstrike/models/") for name in outer.namelist()):
            return outer
        raise ValueError("Archive does not contain hl.zip or an extracted hl/ tree")
    return zipfile.ZipFile(io.BytesIO(outer.read(nested)))


def inspect_mdl(data: bytes, label: str) -> dict:
    if len(data) < 244 or data[:4] != b"IDST":
        raise ValueError(f"{label}: invalid GoldSrc MDL header")
    version = struct.unpack_from("<i", data, 4)[0]
    declared_length = struct.unpack_from("<i", data, 72)[0]
    bones, bone_offset = struct.unpack_from("<ii", data, 140)
    sequences, sequence_offset = struct.unpack_from("<ii", data, 164)
    if version != 10 or declared_length not in (0, len(data)):
        raise ValueError(f"{label}: unsupported MDL version/length")
    if not 0 < bones <= 128 or bone_offset < 244 or bone_offset + bones * 112 > len(data):
        raise ValueError(f"{label}: invalid bone table")
    if not 0 < sequences <= 2048 or sequence_offset < 244 or sequence_offset + sequences * 176 > len(data):
        raise ValueError(f"{label}: invalid sequence table")
    sequence_names = []
    for index in range(sequences):
        offset = sequence_offset + index * 176
        name = data[offset:offset + 32].split(b"\0", 1)[0].decode("latin-1", errors="replace")
        fps = struct.unpack_from("<f", data, offset + 32)[0]
        frames = struct.unpack_from("<i", data, offset + 56)[0]
        if not name or fps <= 0 or frames <= 0:
            raise ValueError(f"{label}: invalid sequence {index}")
        sequence_names.append({"index": index, "name": name, "fps": round(fps, 4), "frames": frames})
    return {
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "bones": bones,
        "sequences": sequence_names,
    }



def _png_chunk(kind: bytes, payload: bytes) -> bytes:
    checksum = zlib.crc32(kind + payload) & 0xFFFFFFFF
    return struct.pack(">I", len(payload)) + kind + payload + struct.pack(">I", checksum)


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


def _read_mdl_name(data: bytes, offset: int, length: int) -> str:
    return data[offset:offset + length].split(b"\0", 1)[0].decode("latin-1", errors="replace")


def extract_embedded_textures(model_data: bytes, texture_data: bytes, label: str, output_dir: Path, texture_role: str = "viewmodel") -> dict:
    """Extract original indexed textures, including GoldSrc external T.mdl companions."""
    if len(model_data) < 244 or model_data[:4] != b"IDST" or len(texture_data) < 244 or texture_data[:4] != b"IDST":
        raise ValueError(f"{label}: invalid GoldSrc MDL header")
    texture_count, texture_table = struct.unpack_from("<ii", texture_data, 180)
    skin_ref_count, skin_family_count, skin_table = struct.unpack_from("<iii", model_data, 192)
    bodypart_count, bodypart_table = struct.unpack_from("<ii", model_data, 204)
    if not 1 <= texture_count <= 256 or texture_table < 244 or texture_table + texture_count * 80 > len(texture_data):
        raise ValueError(f"{label}: invalid embedded texture table")
    if not 1 <= skin_ref_count <= 256 or not 1 <= skin_family_count <= 256 or skin_table < 244:
        raise ValueError(f"{label}: invalid skin reference table")
    if skin_table + skin_ref_count * skin_family_count * 2 > len(model_data):
        raise ValueError(f"{label}: truncated skin reference table")
    if not 1 <= bodypart_count <= 32 or bodypart_table < 244 or bodypart_table + bodypart_count * 76 > len(model_data):
        raise ValueError(f"{label}: invalid bodypart table")

    texture_names: list[str] = []
    texture_files: list[dict] = []
    for texture_index in range(texture_count):
        record = texture_table + texture_index * 80
        texture_name = _read_mdl_name(texture_data, record, 64).strip()
        flags, width, height, pixel_offset = struct.unpack_from("<iiii", texture_data, record + 64)
        if not texture_name or not 1 <= width <= 1024 or not 1 <= height <= 1024:
            raise ValueError(f"{label}: invalid texture record {texture_index}")
        pixel_count = width * height
        if pixel_offset < 244 or pixel_offset + pixel_count + 768 > len(texture_data):
            raise ValueError(f"{label}: texture {texture_name} pixel/palette data is truncated")
        pixels = texture_data[pixel_offset:pixel_offset + pixel_count]
        palette = texture_data[pixel_offset + pixel_count:pixel_offset + pixel_count + 768]
        rgba = bytearray(pixel_count * 4)
        masked = bool(flags & 0x40)
        for pixel_index, palette_index in enumerate(pixels):
            color_offset = palette_index * 3
            alpha = 0 if masked and palette_index == 255 else 255
            target = pixel_index * 4
            rgba[target:target + 4] = bytes((
                palette[color_offset],
                palette[color_offset + 1],
                palette[color_offset + 2],
                alpha,
            ))
        safe_name = "".join(char.lower() if char.isalnum() or char in "_-" else "_" for char in texture_name)
        relative_file = f"models/items/{output_dir.name}/textures/{texture_role}/{texture_index:02d}_{safe_name}.png"
        _write_png(output_dir / "textures" / texture_role / f"{texture_index:02d}_{safe_name}.png", width, height, bytes(rgba))
        texture_names.append(texture_name.lower())
        texture_files.append({"name": texture_name.lower(), "file": relative_file, "width": width, "height": height, "flags": flags})

    skin_refs = list(struct.unpack_from(f"<{skin_ref_count * skin_family_count}h", model_data, skin_table))
    mesh_texture_map: dict[str, list[str]] = {}
    for bodypart_index in range(bodypart_count):
        record = bodypart_table + bodypart_index * 76
        bodypart_name = _read_mdl_name(model_data, record, 64).strip().lower()
        model_count, _base, model_offset = struct.unpack_from("<iii", model_data, record + 64)
        if not bodypart_name or not 1 <= model_count <= 256 or model_offset < 244:
            raise ValueError(f"{label}: invalid bodypart record {bodypart_index}")
        model_record = model_offset
        if model_record + 112 > len(model_data):
            raise ValueError(f"{label}: truncated model record for {bodypart_name}")
        mesh_count, mesh_offset = struct.unpack_from("<ii", model_data, model_record + 72)
        if not 1 <= mesh_count <= 2048 or mesh_offset < 244 or mesh_offset + mesh_count * 20 > len(model_data):
            raise ValueError(f"{label}: invalid mesh table for {bodypart_name}")
        mapped_names: list[str] = []
        for mesh_index in range(mesh_count):
            mesh_record = mesh_offset + mesh_index * 20
            skin_ref = struct.unpack_from("<i", model_data, mesh_record + 8)[0]
            if not 0 <= skin_ref < skin_ref_count:
                raise ValueError(f"{label}: invalid skin reference in {bodypart_name}")
            resolved_texture = skin_refs[skin_ref]
            if not 0 <= resolved_texture < len(texture_names):
                raise ValueError(f"{label}: skin reference points outside texture table")
            mapped_names.append(texture_names[resolved_texture])
        mesh_texture_map[bodypart_name] = mapped_names

    return {"mesh_texture_map": mesh_texture_map, "texture_files": texture_files}



EFFECT_SPRITES = ("zerogxplode", "eexplo", "fexplo", "steam1")


def extract_goldsrc_sprite(data: bytes, name: str, output_dir: Path) -> dict:
    if len(data) < 42:
        raise ValueError(f"{name}: truncated GoldSrc sprite")
    ident, version, sprite_type, texture_format = struct.unpack_from("<4siii", data, 0)
    if ident != b"IDSP" or version != 2:
        raise ValueError(f"{name}: unsupported GoldSrc sprite header")
    _radius, atlas_width, atlas_height, top_level_frames, _beam_length, _sync_type = struct.unpack_from("<fiiifi", data, 16)
    if not 1 <= atlas_width <= 4096 or not 1 <= atlas_height <= 4096 or not 1 <= top_level_frames <= 256:
        raise ValueError(f"{name}: invalid sprite dimensions/frame count")
    position = 40
    palette_count = struct.unpack_from("<H", data, position)[0]
    position += 2
    if not 1 <= palette_count <= 256 or position + palette_count * 3 > len(data):
        raise ValueError(f"{name}: invalid sprite palette")
    palette = [tuple(data[position + i * 3:position + i * 3 + 3]) for i in range(palette_count)]
    position += palette_count * 3

    def read_frame(frame_index: int, duration: float) -> dict:
        nonlocal position
        if position + 16 > len(data):
            raise ValueError(f"{name}: truncated frame header {frame_index}")
        origin_x, origin_y, width, height = struct.unpack_from("<4i", data, position)
        position += 16
        if not 1 <= width <= 4096 or not 1 <= height <= 4096:
            raise ValueError(f"{name}: invalid frame dimensions {width}x{height}")
        pixel_count = width * height
        if position + pixel_count > len(data):
            raise ValueError(f"{name}: truncated frame pixels {frame_index}")
        pixels = data[position:position + pixel_count]
        position += pixel_count
        rgba = bytearray(pixel_count * 4)
        for pixel_index, palette_index in enumerate(pixels):
            if palette_index >= len(palette):
                raise ValueError(f"{name}: palette index outside palette")
            red, green, blue = palette[palette_index]
            transparent = palette_index == 255 and texture_format in (2, 3)
            if texture_format == 1:
                transparent = (red, green, blue) == (0, 0, 0)
            target = pixel_index * 4
            rgba[target:target + 4] = bytes((red, green, blue, 0 if transparent else 255))
        filename = f"{name}_{frame_index:02d}.png"
        _write_png(output_dir / filename, width, height, bytes(rgba))
        return {"file": f"sprites/original_effects/{filename}", "width": width, "height": height,
                "origin": [origin_x, origin_y], "duration": max(duration, 0.001)}

    frames = []
    for _top_index in range(top_level_frames):
        if position + 4 > len(data):
            raise ValueError(f"{name}: truncated top-level frame type")
        frame_type = struct.unpack_from("<i", data, position)[0]
        position += 4
        if frame_type == 0:
            frames.append(read_frame(len(frames), 1.0 / 15.0))
        elif frame_type == 1:
            if position + 4 > len(data):
                raise ValueError(f"{name}: truncated sprite group")
            group_count = struct.unpack_from("<i", data, position)[0]
            position += 4
            if not 1 <= group_count <= 256 or position + group_count * 4 > len(data):
                raise ValueError(f"{name}: invalid sprite group frame count")
            intervals = list(struct.unpack_from(f"<{group_count}f", data, position))
            position += group_count * 4
            if any(interval <= 0.0 for interval in intervals):
                raise ValueError(f"{name}: invalid sprite frame interval")
            for interval in intervals:
                frames.append(read_frame(len(frames), interval))
        else:
            raise ValueError(f"{name}: unsupported sprite frame type {frame_type}")
    if not frames:
        raise ValueError(f"{name}: no sprite frames were extracted")
    average_interval = sum(frame["duration"] for frame in frames) / len(frames)
    return {"source_sha256": hashlib.sha256(data).hexdigest(), "sprite_type": sprite_type,
            "texture_format": texture_format, "width": atlas_width, "height": atlas_height,
            "fps": round(1.0 / max(average_interval, 0.001), 4), "frames": frames}


def extract_bomb_effect_sprites(source: zipfile.ZipFile, names: set[str], root: Path) -> None:
    output = root / "sprites" / "original_effects"
    manifest = {"source": "user-provided licensed CS 1.6 installation archive", "sprites": {}}
    for sprite_name in EFFECT_SPRITES:
        suffix = f"/sprites/{sprite_name}.spr"
        candidates = sorted(
            (name for name in names if name.lower().endswith(suffix)),
            key=lambda name: ("/cstrike/" not in name.lower(), name.lower()),
        )
        if not candidates:
            raise SystemExit(f"Missing original CS 1.6 bomb effect sprite in cstrike/ or valve/: {sprite_name}.spr")
        source_path = candidates[0]
        print("CS16 C4 effect sprite source:", sprite_name, "=>", source_path)
        manifest["sprites"][sprite_name] = extract_goldsrc_sprite(source.read(source_path), sprite_name, output)
    output.mkdir(parents=True, exist_ok=True)
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print("Imported original CS16 C4 effect sprites:", ", ".join(EFFECT_SPRITES))


def extract_scorch_decals(source: zipfile.ZipFile, names: set[str], root: Path) -> None:
    manifest = {"source_wad": None, "decals": {}}
    wad_candidates = sorted(
        (name for name in names if name.lower().endswith("/decals.wad")),
        key=lambda name: ("/cstrike/" not in name.lower(), name.lower()),
    )
    for wad_path in wad_candidates:
        wad_data = source.read(wad_path)
        if len(wad_data) < 12:
            continue
        magic, lump_count, directory_offset = struct.unpack_from("<4sii", wad_data, 0)
        if magic not in (b"WAD2", b"WAD3") or lump_count < 1:
            continue
        if directory_offset < 12 or directory_offset + lump_count * 32 > len(wad_data):
            continue
        found = {}
        for lump_index in range(lump_count):
            entry_offset = directory_offset + lump_index * 32
            file_pos, disk_size, _unpacked_size, lump_type, compression, _pad, raw_name = struct.unpack_from(
                "<iiiBBH16s", wad_data, entry_offset
            )
            lump_name = raw_name.split(bytes((0,)), 1)[0].decode("latin1", errors="ignore").lstrip("{").casefold()
            if lump_name not in ("scorch1", "scorch2") or lump_type != 0x43 or compression != 0:
                continue
            if file_pos < 0 or disk_size < 40 or file_pos + disk_size > len(wad_data):
                continue
            lump = wad_data[file_pos:file_pos + disk_size]
            texture_header = struct.unpack_from("<16sii4i", lump, 0)
            _texture_name, width, height = texture_header[:3]
            mip_offsets = texture_header[3:]
            if not 1 <= width <= 2048 or not 1 <= height <= 2048:
                continue
            mip0_offset = mip_offsets[0]
            mip3_offset = mip_offsets[3]
            if mip0_offset < 40 or mip3_offset < 0:
                continue
            pixel_count = width * height
            palette_offset = mip3_offset + max(width >> 3, 1) * max(height >> 3, 1)
            if mip0_offset + pixel_count > len(lump) or palette_offset + 2 > len(lump):
                continue
            palette_count = struct.unpack_from("<H", lump, palette_offset)[0]
            palette_offset += 2
            if not 1 <= palette_count <= 256 or palette_offset + palette_count * 3 > len(lump):
                continue
            palette = [tuple(lump[palette_offset + i * 3:palette_offset + i * 3 + 3]) for i in range(palette_count)]
            pixels = lump[mip0_offset:mip0_offset + pixel_count]
            rgba = bytearray(pixel_count * 4)
            valid = True
            for pixel_index, palette_index in enumerate(pixels):
                if palette_index >= len(palette):
                    valid = False
                    break
                red, green, blue = palette[palette_index]
                target = pixel_index * 4
                rgba[target:target + 4] = bytes((red, green, blue, 0 if palette_index == 255 else 255))
            if not valid:
                continue
            decal_name = lump_name
            filename = f"{decal_name}.png"
            _write_png(root / "textures" / "decals" / filename, width, height, bytes(rgba))
            found[decal_name] = {"file": f"textures/decals/{filename}", "width": width, "height": height}
        if found:
            manifest["source_wad"] = wad_path
            manifest["decals"] = found
            break
    if not manifest["decals"]:
        print("Original scorch decals not found in decals.wad; runtime uses the procedural scorch fallback.")
    manifest_path = root / "data" / "cs16_bomb_decal_import.json"
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(manifest, indent=2) + chr(10), encoding="utf-8")


def extract_bomb_debris_sounds(source: zipfile.ZipFile, names: set[str], root: Path) -> None:
    manifest = {"source_files": [], "files": []}
    for sound_index in range(1, 4):
        sound_name = f"debris{sound_index}.wav"
        suffix = f"/sound/weapons/{sound_name}"
        candidates = sorted(
            (name for name in names if name.lower().endswith(suffix)),
            key=lambda name: ("/cstrike/" not in name.lower(), name.lower()),
        )
        if not candidates:
            print("Original CS16 debris sound not found:", sound_name)
            continue
        source_path = candidates[0]
        destination = root / "sound" / "weapons" / sound_name
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(source.read(source_path))
        manifest["source_files"].append(source_path)
        manifest["files"].append(f"sound/weapons/{sound_name}")
        print("Imported original CS16 C4 debris sound:", source_path)
    manifest_path = root / "data" / "cs16_bomb_debris_import.json"
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(manifest, indent=2) + chr(10), encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("archive", type=Path)
    parser.add_argument("--root", type=Path, default=Path("."))
    args = parser.parse_args()
    source = open_source_archive(args.archive)
    names = set(source.namelist())
    root = args.root.resolve()
    extract_bomb_effect_sprites(source, names, root)
    extract_scorch_decals(source, names, root)
    extract_bomb_debris_sounds(source, names, root)
    report = {
        "source": "user-provided licensed CS 1.6 installation archive",
        "models": {},
        "viewmodels": {},
    }
    casefold_names = {name.lower(): name for name in names}
    for item_name, filename in EQUIPMENT_MODELS.items():
        source_path = f"hl/cstrike/models/{filename}"
        if source_path not in names:
            raise SystemExit(f"Missing original equipment model: {source_path}")
        data = source.read(source_path)
        info = inspect_mdl(data, source_path)
        destination = root / "models" / "items" / item_name / filename
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        info["source_path"] = source_path
        info["imported_path"] = destination.relative_to(root).as_posix()
        texture_source_candidate = source_path[:-4] + "T.mdl"
        texture_source_path = casefold_names.get(texture_source_candidate.lower(), "")
        texture_data = source.read(texture_source_path) if texture_source_path else data
        if texture_source_path:
            texture_companion = destination.parent / (destination.stem + "T.mdl")
            texture_companion.write_bytes(texture_data)
            info["texture_source_path"] = texture_source_path
            info["texture_companion_path"] = texture_companion.relative_to(root).as_posix()
            info["texture_companion_sha256"] = hashlib.sha256(texture_data).hexdigest()
        else:
            info["texture_source_path"] = source_path
            if struct.unpack_from("<i", texture_data, 180)[0] <= 0:
                raise ValueError(f"{source_path}: no embedded textures or T.mdl companion")
        info.update(extract_embedded_textures(data, texture_data, source_path, root / "models" / "items" / item_name, "worldmodel"))
        report["models"][item_name] = info

    for item_name, filename in VIEWMODEL_MODELS.items():
        source_path = f"hl/cstrike/models/{filename}"
        if source_path not in names:
            raise SystemExit(f"Missing original first-person equipment model: {source_path}")
        data = source.read(source_path)
        info = inspect_mdl(data, source_path)
        destination = root / "models" / "items" / item_name / filename
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        info["source_path"] = source_path
        info["imported_path"] = destination.relative_to(root).as_posix()
        texture_source_candidate = source_path[:-4] + "T.mdl"
        casefold_names = {name.lower(): name for name in names}
        texture_source_path = casefold_names.get(texture_source_candidate.lower(), "")
        texture_data = source.read(texture_source_path) if texture_source_path else data
        print("CS16 equipment texture source:", source_path, "=>", texture_source_path or "embedded model", "header:", struct.unpack_from("<ii", texture_data, 180))
        if texture_source_path:
            texture_companion = destination.parent / (destination.stem + "T.mdl")
            texture_companion.write_bytes(texture_data)
            info["texture_source_path"] = texture_source_path
            info["texture_companion_path"] = texture_companion.relative_to(root).as_posix()
            info["texture_companion_sha256"] = hashlib.sha256(texture_data).hexdigest()
        else:
            info["texture_source_path"] = source_path
            if struct.unpack_from("<i", texture_data, 180)[0] <= 0:
                matches = sorted(name for name in names if item_name in name.lower() and name.lower().endswith(".mdl"))
                raise ValueError(f"{source_path}: no embedded textures or T.mdl companion; related archive models: {matches}")
        info.update(extract_embedded_textures(data, texture_data, source_path, root / "models" / "items" / item_name))
        report["viewmodels"][item_name] = info

    report_path = root / "data" / "cs16_equipment_source_audit.json"
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"Imported {len(report['models'])} original CS16 equipment world models and {len(report['viewmodels'])} first-person models.")
    print(f"Equipment source audit: {report_path.relative_to(root)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
