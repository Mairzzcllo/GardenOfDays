"""Mint Sunshine retint for monthly_garden.glb.

Only material factors are rewritten; node hierarchy, meshes and slot names are
left byte-for-byte intact. Run with the repository Python:

    python tools/blender/retint_monthly_garden.py
"""

import argparse
import json
import struct
from pathlib import Path

GLB_MAGIC = b"glTF"
JSON_CHUNK = 0x4E4F534A

DEFAULT_INPUT = Path(__file__).resolve().parents[2] / (
    "entry/src/main/resources/rawfile/models/monthly_garden.glb"
)

SLOT_FRAME_MESH = "PlantingSlotFrameMesh"
SLOT_FRAME_MATERIAL = "SlotFrameGray"
SLOT_FRAME_COLOR = "#C6D0CC"

# material name -> (sRGB hex, roughness, sRGB emissive hex or None)
MATERIALS = {
    "GrassTop": ("#93D6A6", 0.96, None),
    "GrassDeep": ("#6DB884", 0.96, None),
    "GrassEdge": ("#B2E6C1", 0.96, None),
    "LeafMint": ("#A2E2B6", 0.86, None),
    "LeafMint2": ("#86D29D", 0.86, None),
    "LeafDeep": ("#68B77F", 0.86, None),
    "CreamTrim": ("#FFF4D8", 0.80, None),
    "WoodLight": ("#E8D0A0", 0.85, None),
    "WoodMid": ("#D4B274", 0.85, None),
    "WoodDark": ("#BE9554", 0.85, None),
    "SoilBrown": ("#D8B98A", 0.92, None),
    "PathStoneA": ("#F5E8C8", 0.88, None),
    "PathStoneB": ("#E4D0A4", 0.88, None),
    "PathMortar": ("#D0B584", 0.90, None),
    "RockWarm": ("#E2D0B2", 0.90, None),
    "RockCool": ("#C8DDD0", 0.90, None),
    "LampDark": ("#B0905C", 0.80, None),
    "LampGlow": ("#FFE0A0", 0.60, "#FFC85C"),
}


def srgb_to_linear(value):
    v = max(0.0, min(1.0, value))
    if v <= 0.04045:
        return v / 12.92
    return ((v + 0.055) / 1.055) ** 2.4


def hex_to_linear(hex_value):
    raw = hex_value.lstrip("#")
    rgb = [int(raw[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return [srgb_to_linear(v) for v in rgb]


def read_glb(path):
    data = path.read_bytes()
    magic, version, total = struct.unpack_from("<4sII", data, 0)
    if magic != GLB_MAGIC or version != 2:
        raise SystemExit("not a glTF 2.0 GLB: %s" % path)
    if total != len(data):
        raise SystemExit("GLB header length mismatch: %s" % path)
    offset = 12
    json_doc = None
    chunks = []
    while offset < len(data):
        length, chunk_type = struct.unpack_from("<II", data, offset)
        payload = data[offset + 8:offset + 8 + length]
        offset += 8 + length
        if chunk_type == JSON_CHUNK:
            json_doc = json.loads(payload.decode("utf-8"))
        else:
            chunks.append((chunk_type, payload))
    if json_doc is None:
        raise SystemExit("JSON chunk missing: %s" % path)
    return json_doc, chunks


def write_glb(path, doc, chunks):
    raw = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    raw += b" " * ((4 - len(raw) % 4) % 4)
    body = struct.pack("<II", len(raw), JSON_CHUNK) + raw
    for chunk_type, payload in chunks:
        body += struct.pack("<II", len(payload), chunk_type) + payload
    header = struct.pack("<4sII", GLB_MAGIC, 2, 12 + len(body))
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_bytes(header + body)
    tmp.replace(path)


def apply_retint(doc):
    changed = []
    for material in doc.get("materials", []):
        spec = MATERIALS.get(material.get("name"))
        if spec is None:
            continue
        base_hex, roughness, emissive_hex = spec
        pbr = material.setdefault("pbrMetallicRoughness", {})
        base = hex_to_linear(base_hex)
        pbr["baseColorFactor"] = [base[0], base[1], base[2], 1.0]
        pbr["metallicFactor"] = 0.0
        pbr["roughnessFactor"] = roughness
        if emissive_hex is not None:
            emissive = hex_to_linear(emissive_hex)
            material["emissiveFactor"] = [emissive[0], emissive[1], emissive[2]]
        changed.append(material["name"])
    return changed


def apply_slot_frame_gray(doc):
    """只把种植槽白框换成独立的灰奶油材质，不动门/木牌等 CreamTrim。"""
    materials = doc.get("materials", [])
    source = next((m for m in materials if m.get("name") == "CreamTrim"), None)
    if source is None:
        return None
    gray = next((m for m in materials if m.get("name") == SLOT_FRAME_MATERIAL), None)
    if gray is None:
        gray = json.loads(json.dumps(source))
        gray["name"] = SLOT_FRAME_MATERIAL
        materials.append(gray)
    base = hex_to_linear(SLOT_FRAME_COLOR)
    pbr = gray.setdefault("pbrMetallicRoughness", {})
    pbr["baseColorFactor"] = [base[0], base[1], base[2], 1.0]
    pbr["metallicFactor"] = 0.0
    pbr["roughnessFactor"] = 0.9
    material_index = materials.index(gray)
    remapped = 0
    for mesh in doc.get("meshes", []):
        if mesh.get("name") != SLOT_FRAME_MESH:
            continue
        for primitive in mesh.get("primitives", []):
            primitive["material"] = material_index
            remapped += 1
    return remapped


def main():
    parser = argparse.ArgumentParser(prog="retint_monthly_garden.py")
    parser.add_argument("--input", default=str(DEFAULT_INPUT))
    parser.add_argument("--output", default=None)
    args = parser.parse_args()

    source = Path(args.input)
    target = Path(args.output) if args.output else source
    doc, chunks = read_glb(source)
    nodes_before = len(doc.get("nodes", []))
    meshes_before = len(doc.get("meshes", []))
    changed = apply_retint(doc)
    remapped = apply_slot_frame_gray(doc)
    nodes_after = len(doc.get("nodes", []))
    meshes_after = len(doc.get("meshes", []))
    if nodes_before != nodes_after or meshes_before != meshes_after:
        raise SystemExit("node/mesh count changed unexpectedly")
    write_glb(target, doc, chunks)
    print("[retint] materials=%d nodes=%d meshes=%d slotFramePrimitives=%s" %
          (len(doc.get("materials", [])), nodes_after, meshes_after, remapped))
    print("[retint] changed=%s" % ", ".join(changed))
    print("[retint] output=%s" % target)


if __name__ == "__main__":
    main()
