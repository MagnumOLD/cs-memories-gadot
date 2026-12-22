#!/usr/bin/env python3
"""Expand GoldSrc MDL animation blends into unique temporary sequence descriptors.

Godot's current GoldSrc importer reads blend zero only. This import-time rewrite
creates one descriptor per original blend and points it at that blend's original
MDL animation data. Original MDLs are restored from Git immediately after import.
"""

from __future__ import annotations

import argparse
import json
import struct
from collections import defaultdict
from pathlib import Path

HEADER_SIZE = 244
SEQUENCE_RECORD_SIZE = 176
SEQUENCE_COUNT_OFFSET = 164
BONE_COUNT_OFFSET = 140
MAX_IMPORTED_SEQUENCES = 2048
MODEL_NAMES = ("arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban", "vip")


def safe_import_name(value: str) -> str:
    return value.replace(" ", "_").replace("/", "_").lower()


def read_c_string(data: bytes, offset: int, length: int) -> str:
    return data[offset:offset + length].split(b"\0", 1)[0].decode("latin-1", errors="replace")


def make_label(original: str, sequence_index: int, blend_index: int, blend_count: int, duplicate: bool, width: int = 3) -> str:
    if blend_count > 1:
        suffix = f"_s{sequence_index:0{width}d}_b{blend_index:02d}"
    elif duplicate:
        suffix = f"_s{sequence_index:0{width}d}"
    else:
        suffix = ""
    if not suffix:
        return original
    return original[: 31 - len(suffix)] + suffix


def patch_model(path: Path) -> dict:
    data = bytearray(path.read_bytes())
    if len(data) < HEADER_SIZE or data[:4] != b"IDST":
        raise ValueError(f"{path}: invalid GoldSrc MDL header")
    if struct.unpack_from("<i", data, 4)[0] != 10:
        raise ValueError(f"{path}: expected GoldSrc MDL v10")

    bone_count, bone_offset = struct.unpack_from("<ii", data, BONE_COUNT_OFFSET)
    sequence_count, sequence_offset = struct.unpack_from("<ii", data, SEQUENCE_COUNT_OFFSET)
    if not 0 < bone_count <= 128:
        raise ValueError(f"{path}: invalid bone count {bone_count}")
    if not 0 < sequence_count <= 2048:
        raise ValueError(f"{path}: invalid sequence count {sequence_count}")
    if bone_offset < HEADER_SIZE or bone_offset + bone_count * 112 > len(data):
        raise ValueError(f"{path}: bone table outside file")
    if sequence_offset < HEADER_SIZE or sequence_offset + sequence_count * SEQUENCE_RECORD_SIZE > len(data):
        raise ValueError(f"{path}: sequence table outside file")

    source_sequences = []
    normalized_groups: dict[str, list[int]] = defaultdict(list)
    for index in range(sequence_count):
        record_offset = sequence_offset + index * SEQUENCE_RECORD_SIZE
        name = read_c_string(data, record_offset, 32)
        blend_count = struct.unpack_from("<i", data, record_offset + 120)[0]
        animation_offset = struct.unpack_from("<i", data, record_offset + 124)[0]
        sequence_group = struct.unpack_from("<i", data, record_offset + 156)[0]
        fps = struct.unpack_from("<f", data, record_offset + 32)[0]
        flags = struct.unpack_from("<i", data, record_offset + 36)[0]
        frame_count = struct.unpack_from("<i", data, record_offset + 56)[0]
        blend_type = list(struct.unpack_from("<2i", data, record_offset + 128))
        blend_start = list(struct.unpack_from("<2f", data, record_offset + 136))
        blend_end = list(struct.unpack_from("<2f", data, record_offset + 144))
        blend_parent = struct.unpack_from("<i", data, record_offset + 152)[0]
        linear_movement = list(struct.unpack_from("<3f", data, record_offset + 76))
        if not name or not 1 <= blend_count <= 9 or fps <= 0 or frame_count <= 0:
            raise ValueError(f"{path}: invalid sequence {index}: {name!r}, blends={blend_count}")
        if sequence_group != 0:
            raise ValueError(f"{path}: sequence {index} uses external sequence group {sequence_group}")
        if animation_offset <= 0 or animation_offset + blend_count * bone_count * 12 > len(data):
            raise ValueError(f"{path}: sequence {index} animation blend tables lie outside file")
        safe_base = safe_import_name(name)
        normalized_groups[safe_base].append(index)
        source_sequences.append({
            "index": index,
            "name": name,
            "blend_count": blend_count,
            "animation_offset": animation_offset,
            "sequence_group": sequence_group,
            "fps": fps,
            "flags": flags,
            "frame_count": frame_count,
            "blend_type": blend_type,
            "blend_start": blend_start,
            "blend_end": blend_end,
            "blend_parent": blend_parent,
            "linear_movement": linear_movement,
            "record_offset": record_offset,
        })

    expanded_records = []
    manifest_sequences = []
    used_names: set[str] = set()
    for sequence in source_sequences:
        index = sequence["index"]
        original_name = sequence["name"]
        blend_count = sequence["blend_count"]
        duplicate = len(normalized_groups[safe_import_name(original_name)]) > 1
        imported_names = []
        for blend_index in range(blend_count):
            width = 3
            label = make_label(original_name, index, blend_index, blend_count, duplicate, width)
            if safe_import_name(label) in used_names and not (blend_count > 1 or duplicate):
                duplicate = True
                width = 3
                label = make_label(original_name, index, blend_index, blend_count, duplicate, width)
            while safe_import_name(label) in used_names:
                width += 1
                if width > 8:
                    raise ValueError(f"{path}: could not generate unique label for sequence {index}, blend {blend_index}")
                label = make_label(original_name, index, blend_index, blend_count, duplicate, width)
            encoded = label.encode("latin-1")
            if len(encoded) > 31:
                raise ValueError(f"{path}: generated sequence label exceeds 31 bytes")
            safe_name = safe_import_name(label)
            if safe_name in used_names:
                raise ValueError(f"{path}: generated duplicate import label {safe_name}")
            used_names.add(safe_name)

            descriptor = bytearray(data[sequence["record_offset"]:sequence["record_offset"] + SEQUENCE_RECORD_SIZE])
            descriptor[0:32] = encoded.ljust(32, b"\0")
            struct.pack_into("<i", descriptor, 120, 1)
            blend_animation_offset = sequence["animation_offset"] + blend_index * bone_count * 12
            struct.pack_into("<i", descriptor, 124, blend_animation_offset)
            expanded_records.append(bytes(descriptor))
            imported_names.append(label)

        manifest_sequences.append({
            "index": index,
            "original_name": original_name,
            "blend_count": blend_count,
            "fps": sequence["fps"],
            "frame_count": sequence["frame_count"],
            "looping": bool(sequence["flags"] & 0x0001),
            "blend_type": sequence["blend_type"],
            "blend_start": sequence["blend_start"],
            "blend_end": sequence["blend_end"],
            "blend_parent": sequence["blend_parent"],
            "linear_movement": sequence["linear_movement"],
            "imported_names": imported_names,
        })

    if len(expanded_records) > MAX_IMPORTED_SEQUENCES:
        raise ValueError(f"{path}: expanded sequence count {len(expanded_records)} exceeds importer limit {MAX_IMPORTED_SEQUENCES}")

    new_sequence_offset = (len(data) + 3) & ~3
    if new_sequence_offset > len(data):
        data.extend(b"\0" * (new_sequence_offset - len(data)))
    data.extend(b"".join(expanded_records))
    struct.pack_into("<i", data, SEQUENCE_COUNT_OFFSET, len(expanded_records))
    struct.pack_into("<i", data, SEQUENCE_COUNT_OFFSET + 4, new_sequence_offset)
    struct.pack_into("<i", data, 72, len(data))
    path.write_bytes(data)

    model_manifest = {
        "format_version": 1,
        "model": path.stem,
        "blend_layout": "GoldSrc CS 3x3 yaw/pitch grid for nine-blend sequences; individual clips are stored in row-major source blend order.",
        "source_sequence_count": sequence_count,
        "source_blend_count": sum(item["blend_count"] for item in source_sequences),
        "multi_blend_sequence_count": sum(1 for item in source_sequences if item["blend_count"] > 1),
        "expanded_sequence_count": len(expanded_records),
        "sequences": manifest_sequences,
    }
    manifest_path = path.parent / "animation_blends.json"
    manifest_path.write_text(json.dumps(model_manifest, indent=2) + "\\n", encoding="utf-8")
    return model_manifest


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("models_dir", type=Path)
    parser.add_argument("--manifest", type=Path, required=True)
    args = parser.parse_args()

    results = [patch_model(args.models_dir / name / f"{name}.mdl") for name in MODEL_NAMES]
    report = {
        "purpose": "Temporarily expand every source MDL sequence blend into a separate importer sequence descriptor; original MDL files are restored from Git after import.",
        "models": results,
        "total_source_sequences": sum(item["source_sequence_count"] for item in results),
        "total_source_blends": sum(item["source_blend_count"] for item in results),
        "total_expanded_import_sequences": sum(item["expanded_sequence_count"] for item in results),
        "total_multi_blend_sequences": sum(item["multi_blend_sequence_count"] for item in results),
    }
    args.manifest.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    print("All GoldSrc MDL animation blends expanded into separate import clips.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
