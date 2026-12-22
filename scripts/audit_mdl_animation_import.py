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
        blend_count = struct.unpack_from("<i", data, offset + 120)[0]
        blend_type = list(struct.unpack_from("<2i", data, offset + 128))
        blend_start = list(struct.unpack_from("<2f", data, offset + 136))
        blend_end = list(struct.unpack_from("<2f", data, offset + 144))
        blend_parent = struct.unpack_from("<i", data, offset + 152)[0]
        linear_movement = list(struct.unpack_from("<3f", data, offset + 76))
        mins = struct.unpack_from("<3f", data, offset + 96)
        maxs = struct.unpack_from("<3f", data, offset + 108)
        seqgroup = struct.unpack_from("<i", data, offset + 156)[0]
        if not name or frames <= 0 or fps <= 0 or blend_count <= 0:
            raise ValueError(f"{path}: invalid sequence {index}: {name!r}, {frames} frames, {fps} fps")
        sequences.append({
            "index": index,
            "name": name,
            "fps": fps,
            "flags": flags,
            "looping": bool(flags & 1),
            "frame_count": frames,
            "blend_count": blend_count,
            "blend_type": blend_type,
            "blend_start": blend_start,
            "blend_end": blend_end,
            "blend_parent": blend_parent,
            "linear_movement": linear_movement,
            "duration_seconds": frames / fps,
            "last_key_time_seconds": (frames - 1) / fps,
            "sequence_group": seqgroup,
            "bounds_mins_goldsrc": list(mins),
            "bounds_maxs_goldsrc": list(maxs),
        })

    return {"bone_count": bone_count, "bones": bones, "sequence_count": sequence_count, "sequences": sequences}


def safe_import_name(value: str) -> str:
    return value.replace(" ", "_").replace("/", "_").casefold()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("models_dir", type=Path)
    parser.add_argument("godot_report", type=Path)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--strict", action="store_true", help="fail if any imported skeleton or animation metadata differs")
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
        blend_distribution = {}
        for sequence in source["sequences"]:
            blend_distribution[str(sequence["blend_count"])] = blend_distribution.get(str(sequence["blend_count"]), 0) + 1
        source_name_counts = {}
        for sequence in source["sequences"]:
            safe_base = sequence["name"].replace(" ", "_").replace("/", "_").casefold()
            source_name_counts[safe_base] = source_name_counts.get(safe_base, 0) + 1
        imported_by_name = {animation["name"].casefold(): animation for animation in imported_animations}
        manifest_path = args.models_dir / name / "animation_blends.json"
        manifest_errors = []
        manifest = {}
        if manifest_path.is_file():
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        else:
            manifest_errors.append("per-model animation_blends.json is missing")
        manifest_by_index = {int(item["index"]): item for item in manifest.get("sequences", [])}
        if manifest.get("model") != name:
            manifest_errors.append("manifest model name mismatch")
        if int(manifest.get("source_sequence_count", -1)) != source["sequence_count"]:
            manifest_errors.append("manifest source sequence count mismatch")
        if int(manifest.get("source_blend_count", -1)) != expected_blend_count:
            manifest_errors.append("manifest source blend count mismatch")
        if int(manifest.get("expanded_sequence_count", -1)) != expected_blend_count:
            manifest_errors.append("manifest expanded clip count mismatch")
        if len(manifest_by_index) != source["sequence_count"]:
            manifest_errors.append("manifest sequence index coverage mismatch")
        used_expected_names = set()
        expected_blend_count = sum(sequence["blend_count"] for sequence in source["sequences"])

        name_matches = []
        missing_sequences = []
        duration_comparisons = []
        loop_matches = []
        for original in source["sequences"]:
            safe_base = original["name"].replace(" ", "_").replace("/", "_").casefold()
            duplicate = source_name_counts[safe_base] > 1
            for blend_index in range(original["blend_count"]):
                width = 3
                while True:
                    if original["blend_count"] > 1:
                        suffix = f"_s{original['index']:0{width}d}_b{blend_index:02d}"
                    elif duplicate:
                        suffix = f"_s{original['index']:0{width}d}"
                    else:
                        suffix = ""
                    expected_name = original["name"][:31 - len(suffix)] + suffix if suffix else original["name"]
                    safe_expected_name = expected_name.replace(" ", "_").replace("/", "_").casefold()
                    if safe_expected_name not in used_expected_names:
                        break
                    if not suffix:
                        duplicate = True
                        continue
                    width += 1
                    if width > 8:
                        raise ValueError(f"{name}: cannot generate unique name for sequence {original['index']} blend {blend_index}")
                used_expected_names.add(safe_expected_name)
                manifest_sequence = manifest_by_index.get(original["index"])
                if manifest_sequence is None:
                    manifest_errors.append(f"manifest missing source sequence index {original['index']}")
                else:
                    manifest_names = manifest_sequence.get("imported_names", [])
                    if (
                        int(manifest_sequence.get("blend_count", -1)) != original["blend_count"]
                        or len(manifest_names) != original["blend_count"]
                        or safe_import_name(str(manifest_names[blend_index])) != safe_expected_name
                        or int(manifest_sequence.get("frame_count", -1)) != original["frame_count"]
                        or abs(float(manifest_sequence.get("fps", -1.0)) - original["fps"]) > 0.0001
                        or bool(manifest_sequence.get("looping")) != original["looping"]
                        or list(manifest_sequence.get("blend_type", [])) != original["blend_type"]
                        or list(manifest_sequence.get("blend_parent", [])) != [original["blend_parent"]]
                    ):
                        manifest_errors.append(f"manifest metadata mismatch at source sequence {original['index']} blend {blend_index}")
                    for field in ("blend_start", "blend_end", "linear_movement"):
                        expected_values = original[field]
                        actual_values = manifest_sequence.get(field, [])
                        if len(actual_values) != len(expected_values) or any(
                            abs(float(actual_values[i]) - float(expected_values[i])) > 0.0001
                            for i in range(len(expected_values))
                        ):
                            manifest_errors.append(f"manifest {field} mismatch at source sequence {original['index']}")
                converted = imported_by_name.get(safe_expected_name)
                if converted is None:
                    missing_sequences.append({
                        "index": original["index"],
                        "blend_index": blend_index,
                        "source_name": original["name"],
                        "expected_import_name": expected_name,
                    })
                    continue
                name_matches.append((original["index"], blend_index))
                duration = float(converted["length_seconds"])
                duration_comparisons.append({
                    "index": original["index"],
                    "blend_index": blend_index,
                    "blend_count": original["blend_count"],
                    "name": original["name"],
                    "import_name": expected_name,
                    "source_seconds": round(original["duration_seconds"], 6),
                    "source_last_key_time_seconds": round(original["last_key_time_seconds"], 6),
                    "imported_seconds": round(duration, 6),
                    "difference_seconds": round(duration - original["duration_seconds"], 6),
                    "source_frames": original["frame_count"],
                    "source_fps": original["fps"],
                })
                loop_matches.append({
                    "index": original["index"],
                    "blend_index": blend_index,
                    "name": original["name"],
                    "source_looping": original["looping"],
                    "imported_loop_mode": converted["loop_mode"],
                    "loop_flag_match": bool(converted["loop_mode"] == (1 if original["looping"] else 0)),
                    "track_count": converted["track_count"],
                    "expected_bone_transform_tracks": source["bone_count"] * 2,
                    "track_count_match": converted["track_count"] == source["bone_count"] * 2,
                    "track_types": converted.get("track_types", {}),
                })

        source_bone_names = [bone["name"].casefold() for bone in source["bones"]]
        imported_bone_names = [bone.casefold() for bone in imported_bones]
        bone_name_order_matches = source_bone_names == imported_bone_names
        results.append({
            "model": name,
            "source_bone_count": source["bone_count"],
            "imported_bone_count": len(imported_bones),
            "bone_name_order_matches": bone_name_order_matches,
            "source_sequence_count": source["sequence_count"],
            "source_blend_count": expected_blend_count,
            "source_blend_distribution": blend_distribution,
            "imported_animation_count": len(imported_animations),
            "sequence_names_matched": len(name_matches),
            "sequence_name_match_ratio": round(len(name_matches) / max(1, expected_blend_count), 4),
            "missing_sequences": missing_sequences,
            "duration_comparisons": duration_comparisons,
            "loop_and_track_metadata": loop_matches,
            "source_sequences": source["sequences"],
            "bone_count_match": skeleton.get("bone_count") == source["bone_count"],
            "sequence_count_match": len(imported_animations) == expected_blend_count,
            "all_source_sequences_matched": len(name_matches) == expected_blend_count and not missing_sequences,
            "manifest_metadata_match": not manifest_errors,
            "manifest_errors": manifest_errors,
            "passed": skeleton.get("bone_count") == source["bone_count"],
        })

    report = {
        "source": "GoldSrc MDL v10 header, bone table and sequence descriptor table",
        "models": results,
        "total_source_sequences": sum(item["source_sequence_count"] for item in results),
        "total_source_blends": sum(
            sequence["blend_count"] for item in results for sequence in item["source_sequences"]
        ),
        "source_blend_distribution": {
            str(blend_count): sum(
                1 for item in results for sequence in item["source_sequences"]
                if sequence["blend_count"] == blend_count
            )
            for blend_count in sorted({
                sequence["blend_count"] for item in results for sequence in item["source_sequences"]
            })
        },
        "multi_blend_sequence_count": sum(
            1 for item in results for sequence in item["source_sequences"] if sequence["blend_count"] > 1
        ),
        "total_imported_animations": sum(item["imported_animation_count"] for item in results),
        "all_bone_counts_match": all(item["bone_count_match"] for item in results),
        "all_bone_name_orders_match": all(item["bone_name_order_matches"] for item in results),
        "all_animation_blend_counts_match": all(item["sequence_count_match"] for item in results),
        "all_sequence_names_imported": all(item["all_source_sequences_matched"] for item in results),
        "all_animation_loop_flags_match": all(
            all(entry["loop_flag_match"] for entry in item["loop_and_track_metadata"])
            for item in results
        ),
        "all_animation_tracks_match_skeleton": all(
            all(entry["track_count_match"] for entry in item["loop_and_track_metadata"])
            for item in results
        ),
        "metadata_count_audit_passed": all(item["passed"] for item in results),
        "limitations": [
            "Matching clip counts and metadata do not prove frame-by-frame pose equivalence.",
            "Bone name order, sequence names, durations and loop flags are reported separately for review.",
            "Animated mesh envelopes, root motion, bone transforms and in-game hit registration still require dedicated validation.",
        ],
    }
    args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    if args.strict:
        failures = []
        if not report["all_bone_counts_match"]:
            failures.append("bone counts")
        if not report["all_bone_name_orders_match"]:
            failures.append("bone name order")
        if not report["all_animation_blend_counts_match"]:
            failures.append("animation blend counts")
        if not report["all_sequence_names_imported"]:
            failures.append("sequence names")
        if not report["all_animation_loop_flags_match"]:
            failures.append("loop flags")
        if not report["all_animation_tracks_match_skeleton"]:
            failures.append("animation track counts")
        max_duration_error = max(
            (abs(entry["difference_seconds"])
             for model in results for entry in model["duration_comparisons"]),
            default=0.0,
        )
        report["maximum_animation_duration_error_seconds"] = round(max_duration_error, 8)
        if max_duration_error > 0.0001:
            failures.append("animation durations")
        args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        if failures:
            raise ValueError("Strict classic player animation audit failed: " + ", ".join(failures))
    print("Classic player skeleton and animation metadata audit passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
