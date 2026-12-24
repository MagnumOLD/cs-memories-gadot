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

RIFLES = ("ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550")
ROLES = {"v": "viewmodel", "p": "playermodel", "w": "worldmodel"}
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
    bodyparts = []
    for i in range(bodypart_count):
        offset = bodypart_offset + i * BODYPART_RECORD_SIZE
        bodyparts.append({
            "name": c_string(data, offset, 64),
            "models": struct.unpack_from("<i", data, offset + 64)[0],
        })
    return {
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "bones": bone_count,
        "bone_names": bones,
        "sequences": sequences,
        "bodyparts": bodyparts,
    }


def open_source_archive(path: Path) -> zipfile.ZipFile:
    outer = zipfile.ZipFile(path)
    names = outer.namelist()
    nested = next((name for name in names if name.lower().endswith("hl.zip")), None)
    if nested is None:
        if any(name.startswith("hl/cstrike/models/") for name in names):
            return outer
        raise ValueError("The licensed archive does not contain hl.zip or an extracted hl/ tree")
    return zipfile.ZipFile(io.BytesIO(outer.read(nested)))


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
    }

    for weapon in RIFLES:
        models = {}
        for role, role_name in ROLES.items():
            filename = f"{role}_{weapon}.mdl"
            source_path = f"hl/cstrike/models/{filename}"
            if source_path not in names:
                raise SystemExit(f"Missing original {role_name}: {source_path}")
            data = source.read(source_path)
            info = inspect_mdl(data, source_path)
            destination = root / "models" / "weapons" / weapon / filename
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(data)
            models[role_name] = info

        viewmodel = models["viewmodel"]
        if not viewmodel["sequences"]:
            raise SystemExit(f"{weapon}: viewmodel has no original animation sequences")
        report["weapons"][weapon] = models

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
        report["scope_sprites"].append({
            "file": filename,
            "source_path": source_path,
            "bytes": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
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
    print(f"Imported {len(RIFLES)} original rifle model sets, {len(report['sounds'])} weapon WAV files and {len(report['scope_sprites'])} scope sprite resources.")
    print(f"Source audit: {report_path.relative_to(root)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
