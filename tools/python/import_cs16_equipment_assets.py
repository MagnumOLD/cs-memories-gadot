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


def extract_embedded_textures(model_data: bytes, texture_data: bytes, label: str, output_dir: Path) -> dict:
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
        relative_file = f"models/items/{output_dir.name}/textures/viewmodel/{texture_index:02d}_{safe_name}.png"
        _write_png(output_dir / "textures" / "viewmodel" / f"{texture_index:02d}_{safe_name}.png", width, height, bytes(rgba))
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



def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("archive", type=Path)
    parser.add_argument("--root", type=Path, default=Path("."))
    args = parser.parse_args()
    source = open_source_archive(args.archive)
    names = set(source.namelist())
    root = args.root.resolve()
    report = {
        "source": "user-provided licensed CS 1.6 installation archive",
        "models": {},
        "viewmodels": {},
    }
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
        if item_name == "c4_planted":
            info.update(extract_embedded_textures(data, data, source_path, root / "models" / "items" / item_name))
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
