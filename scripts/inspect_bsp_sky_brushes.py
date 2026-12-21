#!/usr/bin/env python3
"""Inspect GoldSrc BSP brush models and report faces with missing/empty textures.

This is deliberately read-only: it does not alter the source BSP. The report is used
to identify legacy sky enclosure brushes before any geometry or collision is removed.
"""
from __future__ import annotations

import json
import re
import struct
import sys
from collections import Counter
from pathlib import Path

LUMP_COUNT = 15
LUMP_TEXTURES = 2
LUMP_VERTICES = 3
LUMP_TEXINFO = 6
LUMP_FACES = 7
LUMP_MODELS = 14


def parse_entities(raw: bytes) -> list[dict[str, str]]:
    text = raw.decode("latin-1", errors="replace")
    entities: list[dict[str, str]] = []
    for block in re.findall(r"\{([^{}]*)\}", text):
        pairs = re.findall(r'"([^"]+)"\s+"([^"]*)"', block)
        entities.append(dict(pairs))
    return entities


def inspect(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < 124:
        raise ValueError("BSP is shorter than its 124-byte header")
    version = struct.unpack_from("<i", data, 0)[0]
    if version != 30:
        raise ValueError(f"Expected GoldSrc BSP v30, got {version}")

    lumps = []
    for i in range(LUMP_COUNT):
        offset, length = struct.unpack_from("<ii", data, 4 + i * 8)
        if offset < 0 or length < 0 or offset + length > len(data):
            raise ValueError(f"Invalid lump {i}: offset={offset}, length={length}")
        lumps.append((offset, length))

    def lump_bytes(index: int) -> bytes:
        off, size = lumps[index]
        return data[off:off + size]

    tex_lump = lump_bytes(LUMP_TEXTURES)
    textures: list[str] = []
    if len(tex_lump) >= 4:
        count = struct.unpack_from("<i", tex_lump, 0)[0]
        if count < 0 or 4 + count * 4 > len(tex_lump):
            raise ValueError("Invalid texture lump")
        for i in range(count):
            rel = struct.unpack_from("<i", tex_lump, 4 + i * 4)[0]
            if rel < 0 or rel + 40 > len(tex_lump):
                textures.append("")
            else:
                name = tex_lump[rel:rel + 16].split(b"\0", 1)[0].decode("ascii", "replace")
                textures.append(name)

    ti_raw = lump_bytes(LUMP_TEXINFO)
    if len(ti_raw) % 40:
        raise ValueError("Texture-info lump has an invalid size")
    texinfo = [struct.unpack_from("<8fii", ti_raw, i)[8]
               for i in range(0, len(ti_raw), 40)]

    faces_raw = lump_bytes(LUMP_FACES)
    if len(faces_raw) % 20:
        raise ValueError("Face lump has an invalid size")
    faces = []
    for i in range(0, len(faces_raw), 20):
        planenum, side, firstedge, numedges, ti = struct.unpack_from("<HHiHH", faces_raw, i)
        if ti >= len(texinfo):
            name = "<invalid-texinfo>"
        else:
            tex_index = texinfo[ti]
            name = textures[tex_index] if 0 <= tex_index < len(textures) else ""
        faces.append(name)

    models_raw = lump_bytes(LUMP_MODELS)
    if len(models_raw) % 64:
        raise ValueError("Model lump has an invalid size")
    models = []
    for i in range(0, len(models_raw), 64):
        values = struct.unpack_from("<9f4i3i", models_raw, i)
        mins, maxs = values[0:3], values[3:6]
        firstface, numfaces = values[14], values[15]
        models.append((mins, maxs, firstface, numfaces))

    entities = parse_entities(lump_bytes(0))
    entity_by_model = {}
    for ent in entities:
        key = ent.get("model", "")
        if key.startswith("*"):
            entity_by_model[key] = ent

    report_models = []
    for index, (mins, maxs, firstface, numfaces) in enumerate(models):
        if firstface < 0 or numfaces < 0 or firstface + numfaces > len(faces):
            raise ValueError(f"Model {index} has invalid face range")
        names = Counter(faces[firstface:firstface + numfaces])
        ent = entity_by_model.get(f"*{index}", {})
        missing = sum(v for k, v in names.items()
                      if k == "" or k == "<invalid-texinfo>")
        report_models.append({
            "model_index": index,
            "classname": ent.get("classname", "worldspawn" if index == 0 else "<unmapped>"),
            "targetname": ent.get("targetname", ""),
            "model": f"*{index}" if index else "worldspawn",
            "origin": ent.get("origin", ""),
            "face_count": numfaces,
            "missing_texture_face_count": missing,
            "texture_counts": dict(sorted(names.items())),
            "bounds": {"mins": list(mins), "maxs": list(maxs)},
            "size": [round(maxs[a] - mins[a], 3) for a in range(3)],
        })

    return {
        "source": str(path),
        "bsp_version": version,
        "texture_count": len(textures),
        "face_count": len(faces),
        "model_count": len(models),
        "models_with_missing_texture_faces": [
            item for item in report_models if item["missing_texture_face_count"] > 0
        ],
        "models": report_models,
        "notes": [
            "Read-only diagnostic; no BSP or scene data is changed.",
            "A missing/empty face texture alone does not prove a model is a sky enclosure.",
            "Candidate removal requires confirming the complete brush model is only an enclosure.",
        ],
    }


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: inspect_bsp_sky_brushes.py INPUT.bsp OUTPUT.json")
    result = inspect(Path(sys.argv[1]))
    out = Path(sys.argv[2])
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(result, indent=2), encoding="utf-8")
    print(json.dumps(result["models_with_missing_texture_faces"], indent=2))
    print(f"Full BSP brush report: {out}")
