"""独立校验花园场景资产（GLB）：节点 / 三角面 / 材质 / 贴图 / clip / 扩展。

不经过 Blender：直接解析 GLB 的 JSON 与二进制块。
运行（仓库根）：
    python tools/blender/verify_env_glb.py
退出码：0 = 全部 PASS；1 = 有 FAIL。
"""

import hashlib
import json
import struct
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
MODELS = REPO_ROOT / "entry" / "src" / "main" / "resources" / "rawfile" / "models"
TEXTURES = REPO_ROOT / "entry" / "src" / "main" / "resources" / "rawfile" / "textures"
EVIDENCE = REPO_ROOT / "docs" / "evidence" / "M5" / "env"

FLOWER_BUDGET = {0: 300, 1: 150, 2: 60}
ENV_BUDGET = {
    "lawn": (96, 48, 12),
    "bed": (100, 60, 40),
    "tuft": (72, 48, 12),
    "stone": (64, 48, 32),
    "marker": (26, 26, 26),
    "ridge": (48, 48, 48),
}
CLIPS = {"grow": (3.0, 5.0), "idle": (2.4, 4.0), "withered": (0.0, 2.0)}
ENV_PARTS = ["lawn", "bed", "tuft", "stone", "marker"]

COMPONENT = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

failures = []


def fail(name, message):
    failures.append("%s: %s" % (name, message))
    print("  FAIL %s: %s" % (name, message))


def parse_glb(path):
    data = path.read_bytes()
    magic, version, total = struct.unpack("<III", data[:12])
    if magic != 0x46546C67 or version != 2 or total != len(data):
        raise ValueError("bad GLB header: %s" % path)
    offset, doc, blob = 12, None, b""
    while offset < len(data):
        length, ctype = struct.unpack("<II", data[offset:offset + 8])
        chunk = data[offset + 8:offset + 8 + length]
        if ctype == 0x4E4F534A:
            doc = json.loads(chunk.decode("utf-8"))
        elif ctype == 0x004E4942:
            blob = chunk
        offset += 8 + length
    if doc is None:
        raise ValueError("missing JSON chunk: %s" % path)
    return doc, blob


def accessor_minmax(doc, accessor_index):
    acc = doc["accessors"][accessor_index]
    return acc.get("min"), acc.get("max")


def tri_count(doc):
    accessors = doc.get("accessors", [])
    tris = 0
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if prim.get("mode", 4) != 4:
                continue
            if "indices" in prim:
                tris += accessors[prim["indices"]]["count"] // 3
            else:
                tris += accessors[prim["attributes"]["POSITION"]]["count"] // 3
    return tris


def clip_info(doc):
    accessors = doc.get("accessors", [])
    result = {}
    for anim in doc.get("animations", []):
        lo, hi = None, None
        for sampler in anim.get("samplers", []):
            acc = accessors[sampler["input"]]
            amin = acc.get("min", [None])[0]
            amax = acc.get("max", [None])[0]
            if amin is not None:
                lo = amin if lo is None else min(lo, amin)
            if amax is not None:
                hi = amax if hi is None else max(hi, amax)
        duration = (hi - lo) if (lo is not None and hi is not None) else None
        result[anim.get("name")] = {
            "duration_s": duration,
            "channels": len(anim.get("channels", [])),
        }
    return result


def check_common(name, doc, expected_nodes, budget, expect_clips, expect_texture):
    checks = {}
    node_names = [n.get("name") for n in doc.get("nodes", [])]
    checks["nodes"] = len(doc.get("nodes", []))
    if checks["nodes"] != expected_nodes:
        fail(name, "node_count %d != %d (%s)"
             % (checks["nodes"], expected_nodes, node_names))
    tris = tri_count(doc)
    checks["tris"] = tris
    if tris > budget:
        fail(name, "tris %d > budget %d" % (tris, budget))
    extensions = doc.get("extensionsUsed", []) + doc.get("extensionsRequired", [])
    checks["extensions"] = extensions
    if extensions:
        fail(name, "extensions %s" % extensions)
    images = doc.get("images", [])
    checks["images"] = len(images)
    if expect_texture and not images:
        fail(name, "no embedded texture image")
    materials = doc.get("materials", [])
    checks["materials"] = [m.get("name") for m in materials]
    for mat in materials:
        pbr = mat.get("pbrMetallicRoughness", {})
        if expect_texture and "baseColorTexture" not in pbr and "glow" not in (mat.get("name") or ""):
            fail(name, "material %s has no baseColorTexture" % mat.get("name"))
        if mat.get("extensions"):
            fail(name, "material %s extensions %s"
                 % (mat.get("name"), sorted(mat["extensions"].keys())))
    clips = clip_info(doc)
    checks["clips"] = clips
    if expect_clips:
        for clip, (lo, hi) in CLIPS.items():
            if clip not in clips:
                fail(name, "missing clip %s" % clip)
                continue
            duration = clips[clip]["duration_s"]
            if duration is None or not (lo <= duration <= hi):
                fail(name, "clip %s duration %s not in %s"
                     % (clip, duration, (lo, hi)))
    elif clips:
        fail(name, "unexpected clips %s" % sorted(clips.keys()))
    return checks


def position_bounds(doc):
    bounds = None
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            pos = prim.get("attributes", {}).get("POSITION")
            if pos is None:
                continue
            lo, hi = accessor_minmax(doc, pos)
            if lo is None or hi is None:
                continue
            if bounds is None:
                bounds = [list(lo), list(hi)]
            else:
                bounds[0] = [min(bounds[0][i], lo[i]) for i in range(3)]
                bounds[1] = [max(bounds[1][i], hi[i]) for i in range(3)]
    return bounds


def check_flower(name, doc, lod):
    checks = check_common(name, doc, 14, FLOWER_BUDGET[lod], True, True)
    bounds = position_bounds(doc)
    checks["bounds"] = bounds
    if bounds is not None:
        height = bounds[1][1] - bounds[0][1]
        checks["height_m"] = round(height, 4)
        low, high = (0.15, 0.42) if "withered" in name else (0.30, 0.70)
        if not (low <= height <= high):
            fail(name, "height %.3f outside %.2f-%.2fm" % (height, low, high))
    names = [n.get("name") for n in doc.get("nodes", [])]
    for required in ("flower", "stem", "leaf_01", "leaf_02", "center", "glow"):
        if required not in names:
            fail(name, "missing node %s" % required)
    petal_count = len([n for n in names if n and n.startswith("petal_")])
    checks["petals"] = petal_count
    if petal_count != 8:
        fail(name, "petal nodes %d != 8" % petal_count)
    return checks


def check_env(name, doc, part, lod):
    budget = ENV_BUDGET[part][lod]
    checks = check_common(name, doc, 1, budget, False, part != "ridge")
    node = (doc.get("nodes") or [{}])[0]
    checks["node_name"] = node.get("name")
    if node.get("name") != "garden_%s" % part:
        fail(name, "node name %r != garden_%s" % (node.get("name"), part))
    bounds = position_bounds(doc)
    checks["bounds"] = bounds
    if bounds is not None:
        size = [round(bounds[1][i] - bounds[0][i], 3) for i in range(3)]
        checks["size_m"] = size
        if part in ("lawn", "bed"):
            if abs(size[0] - (2.30 if part == "lawn" else 1.84)) > 0.05:
                fail(name, "width %.3f unexpected" % size[0])
            if abs(bounds[0][1]) > 0.06:
                fail(name, "bottom height %.3f not near 0" % bounds[0][1])
    return checks


def main():
    results = {}
    print("verify garden assets under %s" % MODELS)
    for variant in ("c0", "c1", "c2", "withered"):
        for lod in (0, 1, 2):
            path = MODELS / ("flower_daisy_%s_lod%d.glb" % (variant, lod))
            key = "flower_daisy_%s_lod%d" % (variant, lod)
            if not path.exists():
                fail(key, "missing file")
                continue
            print("[%s]" % key)
            doc, _blob = parse_glb(path)
            entry = check_flower(key, doc, lod)
            entry["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
            entry["bytes"] = path.stat().st_size
            results[key] = entry
    for part in ENV_PARTS:
        for lod in (0, 1, 2):
            path = MODELS / "env" / ("garden_%s_lod%d.glb" % (part, lod))
            key = "garden_%s_lod%d" % (part, lod)
            if not path.exists():
                fail(key, "missing file")
                continue
            print("[%s]" % key)
            doc, _blob = parse_glb(path)
            entry = check_env(key, doc, part, lod)
            entry["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
            entry["bytes"] = path.stat().st_size
            results[key] = entry
    ridge = MODELS / "env" / "garden_ridge_lod0.glb"
    if ridge.exists():
        print("[garden_ridge_lod0]")
        doc, _blob = parse_glb(ridge)
        entry = check_env("garden_ridge_lod0", doc, "ridge", 0)
        entry["sha256"] = hashlib.sha256(ridge.read_bytes()).hexdigest()
        entry["bytes"] = ridge.stat().st_size
        results["garden_ridge_lod0"] = entry
    else:
        fail("garden_ridge_lod0", "missing file")
    for atlas in ("flower_daisy_atlas.png", "garden_atlas.png"):
        path = TEXTURES / atlas
        if not path.exists():
            fail(atlas, "missing texture")
            continue
        results[atlas] = {
            "bytes": path.stat().st_size,
            "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        }
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    report = {"failures": failures, "files": results, "ok": not failures}
    (EVIDENCE / "verify_report.json").write_text(
        json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    print("%s: %d files, %d failures"
          % ("ALL PASS" if not failures else "FAILURES", len(results), len(failures)))
    for item in failures:
        print("  - %s" % item)
    return 0 if not failures else 1


if __name__ == "__main__":
    sys.exit(main())
