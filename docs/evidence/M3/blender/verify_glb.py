"""独立校验 M3 占位花 GLB：节点 / 材质 / 三角面 / clip 时长 / idle 循环首尾一致。

与 gen_flower.py 的校验互补：这里不经过 Blender，直接解析 GLB 的 JSON 与二进制块，
再解析阶段用 Blender 重新导入（见 report.md 的 `[reimport]` 行）交叉核对。

运行（仓库根，无需 Blender）：
    python docs/evidence/M3/blender/verify_glb.py

退出码：0 = 全部 PASS；1 = 有 FAIL。
"""

import json
import struct
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
MODELS = REPO_ROOT / "entry" / "src" / "main" / "resources" / "rawfile" / "models"

FPS = 24
BUDGET_TRIS = {0: 300, 1: 150, 2: 60}
BUDGET_TOLERANCE = 1.15
CLIP_SPEC_S = {"grow": (3.0, 5.0), "idle": (2.4, 4.0), "withered": (0.0, 2.0)}
LOOP_CLIPS = {"idle"}

BASE_NODES = ["flower", "stem", "leaf_01", "leaf_02", "center",
              "petal_01", "petal_02", "petal_03", "petal_04",
              "petal_05", "petal_06", "petal_07", "petal_08"]
VARIANT_NODES = BASE_NODES + ["glow"]

PETALS = ["petal_%02d" % i for i in range(1, 9)]

FILES = [("base", 0), ("base", 1), ("base", 2)] + [
    (v, lod) for v in ("c0", "c1", "c2", "withered") for lod in (0, 1, 2)
]

COMPONENT = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

failures = []


def fail(msg):
    failures.append(msg)
    print("  FAIL %s" % msg)


def parse_glb(path):
    data = path.read_bytes()
    magic, version, total = struct.unpack("<III", data[:12])
    assert magic == 0x46546C67 and version == 2 and total == len(data), "bad GLB header"
    offset, doc, blob = 12, None, b""
    while offset < len(data):
        length, ctype = struct.unpack("<II", data[offset:offset + 8])
        chunk = data[offset + 8:offset + 8 + length]
        if ctype == 0x4E4F534A:
            doc = json.loads(chunk.decode("utf-8"))
        elif ctype == 0x004E4942:
            blob = chunk
        offset += 8 + length
    return doc, blob


def read_accessor(doc, blob, index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    offset = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    fmt = COMPONENT[acc["componentType"]]
    ncomp = NCOMP[acc["type"]]
    size = struct.calcsize(fmt)
    stride = view.get("byteStride") or size * ncomp
    return [struct.unpack_from("<" + fmt * ncomp, blob, offset + i * stride)
            for i in range(acc["count"])]


def file_name(variant, lod):
    if variant == "base":
        return "flower_placeholder_lod%d.glb" % lod
    return "flower_placeholder_%s_lod%d.glb" % (variant, lod)


def check_file(variant, lod):
    path = MODELS / file_name(variant, lod)
    label = "%s lod%d" % (variant, lod)
    print("\n[%s] %s" % (label, path.name))
    if not path.exists():
        fail("%s missing" % label)
        return
    doc, blob = parse_glb(path)

    # --- 三角面
    tris = 0
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if prim.get("mode", 4) != 4:
                continue
            if "indices" in prim:
                tris += doc["accessors"][prim["indices"]]["count"] // 3
            else:
                tris += doc["accessors"][prim["attributes"]["POSITION"]]["count"] // 3
    budget = BUDGET_TRIS[lod]
    tolerance = int(budget * BUDGET_TOLERANCE)
    status = "ok" if tris <= budget else ("tolerance" if tris <= tolerance else "over")
    print("  tris=%d budget=%d tolerance=%d -> %s" % (tris, budget, tolerance, status))
    if tris > tolerance:
        fail("%s tris %d > tolerance %d" % (label, tris, tolerance))

    # --- 节点
    names = [n.get("name") for n in doc.get("nodes", [])]
    expected = BASE_NODES if variant == "base" else VARIANT_NODES
    missing = [n for n in expected if n not in names]
    extra = [n for n in names if n not in expected]
    print("  nodes=%d missing=%s extra=%s" % (len(names), missing or "-", extra or "-"))
    if missing:
        fail("%s missing nodes %s" % (label, missing))
    if extra:
        fail("%s unexpected nodes %s" % (label, extra))

    # --- 材质
    mats = {m.get("name"): m for m in doc.get("materials", [])}
    glow_mat = mats.get("mat_placeholder_glow")
    if variant == "base":
        needed = ["mat_placeholder_%s" % p for p in ("petal", "center", "stem", "leaf")]
    else:
        needed = ["mat_placeholder_%s_%s" % (variant, p)
                  for p in ("petal", "center", "stem", "leaf")]
    print("  materials=%s" % sorted(mats))
    for name in needed:
        if name not in mats:
            fail("%s missing material %s" % (label, name))
    for name, mat in mats.items():
        if mat.get("doubleSided") is not True:
            fail("%s material %s not doubleSided" % (label, name))
        if mat.get("extensions"):
            fail("%s material %s has extensions %s"
                 % (label, name, list(mat["extensions"])))
    if variant != "base":
        if glow_mat is None:
            fail("%s missing glow material" % label)
        else:
            alpha = glow_mat.get("pbrMetallicRoughness", {}).get("baseColorFactor", [])[3:]
            print("  glow: alphaMode=%s alpha=%s doubleSided=%s emissive=%s"
                  % (glow_mat.get("alphaMode"), alpha, glow_mat.get("doubleSided"),
                     [round(v, 3) for v in glow_mat.get("emissiveFactor", [])]))
            if glow_mat.get("alphaMode") != "BLEND":
                fail("%s glow alphaMode=%s" % (label, glow_mat.get("alphaMode")))
            if not alpha or abs(alpha[0] - 0.25) > 1e-3:
                fail("%s glow alpha=%s" % (label, alpha))

    # --- 扩展：必须无 Draco / KTX2 / emissive_strength
    exts = (doc.get("extensionsUsed") or []) + (doc.get("extensionsRequired") or [])
    print("  extensions=%s" % (exts or "none"))
    if exts:
        fail("%s has extensions %s" % (label, exts))

    # --- 动画
    animations = doc.get("animations", [])
    got = {a.get("name"): a for a in animations}
    want = {"grow"} if variant == "base" else set(CLIP_SPEC_S)
    if set(got) != want:
        fail("%s clip names %s != %s" % (label, sorted(got), sorted(want)))
    clip_info = {}
    for name, anim in got.items():
        times, outputs = [], {}
        for ci, channel in enumerate(anim["channels"]):
            sampler = anim["samplers"][channel["sampler"]]
            times.extend(t[0] for t in read_accessor(doc, blob, sampler["input"]))
            outputs[ci] = read_accessor(doc, blob, sampler["output"])
        lo, hi = min(times), max(times)
        duration = hi - lo
        spec_lo, spec_hi = CLIP_SPEC_S[name]
        print("  clip %-8s t=%.3f..%.3f dur=%.3fs ch=%d spec=%.1f-%.1fs"
              % (name, lo, hi, duration, len(anim["channels"]), spec_lo, spec_hi))
        clip_info[name] = {"duration_s": round(duration, 3),
                           "channels": len(anim["channels"])}
        if not (spec_lo - 1e-6 <= duration <= spec_hi + 1e-6):
            fail("%s clip %s duration %.3f out of spec" % (label, name, duration))
        if name in LOOP_CLIPS:
            seam = max(abs(a - b) for out in outputs.values()
                       for a, b in zip(out[0], out[-1]))
            print("  clip %-8s loop seam max delta=%.6f" % (name, seam))
            if seam > 1e-4:
                fail("%s clip %s loop seam %.6f" % (label, name, seam))
    return {"variant": variant, "lod": lod, "tris": tris, "budget": budget,
            "tolerance": tolerance, "status": status, "materials": sorted(mats),
            "glow_alpha": None if glow_mat is None else
            glow_mat.get("pbrMetallicRoughness", {}).get("baseColorFactor", [None] * 4)[3],
            "clips": clip_info, "bytes": path.stat().st_size,
            "sha256": __import__("hashlib").sha256(path.read_bytes()).hexdigest()}


def main():
    print("verify_glb.py — %s" % MODELS)
    results = []
    for variant, lod in FILES:
        info = check_file(variant, lod)
        if info:
            results.append(info)
    out = Path(__file__).resolve().parent / "verify_report.json"
    out.write_text(json.dumps({"failures": failures, "files": results},
                              indent=2, ensure_ascii=False), encoding="utf-8")
    print("\n%s (report: %s)"
          % ("ALL PASS" if not failures else "FAILURES: %d" % len(failures),
             out.name))
    for item in failures:
        print("  - %s" % item)
    return 0 if not failures else 1


if __name__ == "__main__":
    sys.exit(main())
