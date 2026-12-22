#!/usr/bin/env python3
"""Give duplicate GoldSrc MDL sequence labels unique temporary names for import.

The original MDL files are restored from Git immediately after import. Only the
generated Godot AnimationLibrary keeps the deterministic sequence-index suffix.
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


def read_name(data: bytes, offset: int) -> str:
    return data[offset:offset + 32].split(b"\0", 1)[0].decode("latin-1", errors="replace")


def patch_model(path: Path) -> dict:
    data = bytearray(path.read_bytes())
    if len(data) < HEADER_SIZE or data[:4] != b"IDST":
        raise ValueError(f"{path}: invalid GoldSrc MDL header")
    if struct.unpack_from("<i", data, 4)[0] != 10:
        raise ValueError(f"{path}: expected GoldSrc MDL v10")

    count, offset = struct.unpack_from("<ii", data, SEQUENCE_COUNT_OFFSET)
    if count < 0 or count > 2048 or (count and not (HEADER_SIZE <= offset <= len(data) - count * SEQUENCE_RECORD_SIZE)):
        raise ValueError(f"{path}: invalid sequence table ({count}, {offset})")

    names = [read_name(data, offset + i * SEQUENCE_RECORD_SIZE) for i in range(count)]
    if any(not name for name in names):
        raise ValueError(f"{path}: empty sequence label found")
    groups: dict[str, list[int]] = defaultdict(list)
    for index, name in enumerate(names):
        groups[name].append(index)

    duplicate_groups = {name: indices for name, indices in groups.items() if len(indices) > 1}
    reserved = {name for name, indices in groups.items() if len(indices) == 1}
    changes = []
    for original, indices in duplicate_groups.items():
        for index in indices:
            width = 3
            while True:
                suffix = f"_s{index:0{width}d}"
                candidate = original[: 31 - len(suffix)] + suffix
                if candidate not in reserved:
                    break
                width += 1
                if width > 8:
                    raise ValueError(f"{path}: could not generate a unique label for sequence {index}")
            encoded = candidate.encode("latin-1")
            if len(encoded) > 31:
                raise ValueError(f"{path}: generated label exceeds MDL label field")
            record = offset + index * SEQUENCE_RECORD_SIZE
            data[record:record + 32] = encoded.ljust(32, b"\0")
            reserved.add(candidate)
            changes.append({"index": index, "original_name": original, "import_name": candidate})

    if changes:
        path.write_bytes(data)
    return {
        "model": path.stem,
        "sequence_count": count,
        "duplicate_label_groups": len(duplicate_groups),
        "renamed_sequence_count": len(changes),
        "changes": changes,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("models_dir", type=Path)
    parser.add_argument("--manifest", type=Path, required=True)
    args = parser.parse_args()

    names = ("arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban", "vip")
    results = [patch_model(args.models_dir / name / f"{name}.mdl") for name in names]
    report = {
        "purpose": "Temporary unique labels prevent Godot AnimationLibrary from discarding MDL sequences with duplicate labels.",
        "models": results,
        "total_sequences": sum(item["sequence_count"] for item in results),
        "renamed_sequences": sum(item["renamed_sequence_count"] for item in results),
    }
    args.manifest.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    print("Duplicate MDL sequence labels disambiguated for import.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
