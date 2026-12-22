#!/usr/bin/env python3
"""Compare imported classic-player skeletons and animation clips with GoldSrc MDL metadata."""

from __future__ import annotations

import argparse
import json
import struct
from pathlib import Path

HEADER_SIZE = 244
BONE_RECORD_SIZE = 112
SEQUENCE_RECORD_SIZE = 176
EXPECTED_MODELS = ("arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban", "vip")


def read_c_string(data: bytes, offset: int, length: int) -> str:
    return data[offset:offset + length].split(b"\0", 1)[0].decode("latin-1", errors="replace")


def read_mdl(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < HEADER_SIZE or data[:4] != b"IDST":
        raise ValueError(f"{path}: invalid GoldSrc MDL header")
    version = struct.unpack_from("<i", data, 4)[0]
    if version != 10:
        raise ValueError(f"{path}: expected MDL v10, got {version}")

    bone_count, bone_offset = struct.unpack_from("<ii", data, 140)
    sequence_count, sequence_offset = struct.unpack_from("<ii", data, 164)
    if not 0 < bone_count <= 128:
        raise ValueError(f"{path}: invalid bone count {bone_count}")
    if not 0 <= bone_offset <= len(data) - bone_count * BONE_RECORD_SIZE:
        raise ValueError(f"{path}: bone table outside file")
    if not 0 <= sequence_count <= 2048:
        raise ValueError(f"{path}: invalid sequence count {sequence_count}")
    if sequence_count and not (HEADER_SIZE <= sequence_offset <= len(data) - sequence_count * SEQUENCE_RECORD_SIZE):
        raise ValueError(f"{path}: sequence table outside file")

    bones = []
    for index in range(bone_count):
        offset = bone_offset + index * BONE_RECORD_SIZE
        name = read_c_string(data, offset, 32)
        parent, flags = struct.unpack_from("<ii", data, offset + 32)
        if not name:
            raise ValueError(f"{path}: bone {index} has an empty name")
        if parent >= bone_count or parent < -1:
            raise ValueError(f"{path}: bone {index} has invalid parent {parent}")
        bones.append({"index": index, "name": name, "parent": parent, "flags": flags})

    sequences = []
    for index in range(sequence_count):
        offset = sequence_offset + index * SEQUENCE_RECORD_SIZE
        name = read_c_string(data, offset, 32)
        fps = struct.unpack_from("<f", data, offset + 32)[0]
        flags = struct.unpack_from("<i", data, offset + 36)[0]
        frames = struct.unpack_from("<i", data, offset + 56)[0]
        mins = struct.unpack_from("<3f", data, offset + 96)
        maxs = struct.unpack_from("<3f", data, offset + 108)
        seqgroup = struct.unpack_from("<i", data, offset + 156)[0]
        if not name or frames <= 0 or fps <= 0:
            raise ValueError(f"{path}: invalid sequence {index}: {name!r}, {frames} frames, {fps} fps")
        sequences.append({
            "index": index,
            "name": name,
            "fps": fps,
            "flags": flags,
            "looping": bool(flags & 1),
            "frame_count": frames,
            "duration_seconds": (frames - 1) / fps,
            "sequence_group": seqgroup,
            "bounds_mins_goldsrc": list(mins),
            "bounds_maxs_goldsrc": list(maxs),
        })

    return {"bone_count": bone_count, "bones": bones, "sequence_count": sequence_count, "sequences": sequences}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("models_dir", type=Path)
    parser.add_argument("godot_report", type=Path)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()

    godot = json.loads(args.godot_report.read_text(encoding="utf-8"))
    imported = {item["name"]: item for item in godot["models"]}
    if set(imported) != set(EXPECTED_MODELS):
        raise ValueError(f"Expected nine imported classic models, got {sorted(imported)}")

    results = []
    for name in EXPECTED_MODELS:
        source = read_mdl(args.models_dir / name / f"{name}.mdl")
        model = imported[name]
        skeletons = model.get("skeleton_rest_bounds", [])
        if len(skeletons) != 1:
            raise ValueError(f"{name}: expected one imported Skeleton3D, got {len(skeletons)}")
        skeleton = skeletons[0]
        imported_bones = skeleton.get("bone_names", [])
        if skeleton.get("bone_count") != source["bone_count"] or len(imported_bones) != source["bone_count"]:
            raise ValueError(
                f"{name}: source has {source['bone_count']} bones, imported skeleton has "
                f"{skeleton.get('bone_count')} ({len(imported_bones)} names)"
            )

        animation_data = model.get("animation_data", {})
        imported_animations = [
            animation
            for player in animation_data.get("players", [])
            for animation in player.get("animations", [])
        ]
        imported_by_name = {}
        for animation in imported_animations:
            imported_by_name.setdefault(animation["name"].casefold(), []).append(animation)
        source_by_name = {}
        for sequence in source["sequences"]:
            source_by_name.setdefault(sequence["name"].casefold(), []).append(sequence)

        name_matches = []
        missing_sequences = []
        duplicate_or_ambiguous_names = []
        duration_comparisons = []
        loop_matches = []
        for key, source_items in source_by_name.items():
            imported_items = imported_by_name.get(key, [])
            if not imported_items:
                missing_sequences.extend(item["name"] for item in source_items)
                continue
            if len(source_items) != len(imported_items):
                duplicate_or_ambiguous_names.append({
                    "name": source_items[0]["name"],
                    "source_occurrences": len(source_items),
                    "imported_occurrences": len(imported_items),
                })
            for original, converted in zip(source_items, imported_items):
                name_matches.append(original["name"])
                duration = float(converted["length_seconds"])
                duration_comparisons.append({
                    "name": original["name"],
                    "source_seconds": round(original["duration_seconds"], 6),
                    "imported_seconds": round(duration, 6),
                    "difference_seconds": round(duration - original["duration_seconds"], 6),
                    "source_frames": original["frame_count"],
                    "source_fps": original["fps"],
                })
                loop_matches.append({
                    "name": original["name"],
                    "source_looping": original["looping"],
                    "imported_loop_mode": converted["loop_mode"],
                    "track_count": converted["track_count"],
                    "track_types": converted.get("track_types", {}),
                })

        source_bone_names = [bone["name"].casefold() for bone in source["bones"]]
        imported_bone_names = [bone.casefold() for bone in imported_bones]
        results.append({
            "model": name,
            "source_bone_count": source["bone_count"],
            "imported_bone_count": len(imported_bones),
            "bone_name_order_matches": source_bone_names == imported_bone_names,
            "source_sequence_count": source["sequence_count"],
            "imported_animation_count": len(imported_animations),
            "sequence_names_matched": len(name_matches),
            "sequence_name_match_ratio": round(len(name_matches) / max(1, source["sequence_count"]), 4),
            "missing_sequences": missing_sequences,
            "duplicate_or_ambiguous_sequence_names": duplicate_or_ambiguous_names,
            "duration_comparisons": duration_comparisons,
            "loop_and_track_metadata": loop_matches,
            "source_sequences": source["sequences"],
            "bone_count_match": skeleton.get("bone_count") == source["bone_count"],
            "sequence_count_match": len(imported_animations) == source["sequence_count"],
            "passed": skeleton.get("bone_count") == source["bone_count"],
        })

    report = {
        "source": "GoldSrc MDL v10 header, bone table and sequence descriptor table",
        "models": results,
        "total_source_sequences": sum(item["source_sequence_count"] for item in results),
        "total_imported_animations": sum(item["imported_animation_count"] for item in results),
        "all_bone_counts_match": all(item["bone_count_match"] for item in results),
        "all_sequence_counts_match": all(item["sequence_count_match"] for item in results),
        "all_sequence_names_imported": all(not item["missing_sequences"] for item in results),
        "metadata_count_audit_passed": all(item["passed"] for item in results),
        "limitations": [
            "Matching clip counts and metadata do not prove frame-by-frame pose equivalence.",
            "Bone name order, sequence names, durations and loop flags are reported separately for review.",
            "Animated mesh envelopes, root motion, bone transforms and in-game hit registration still require dedicated validation.",
        ],
    }
    args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    print("Classic player skeleton and animation metadata audit completed; sequence differences are reported.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
