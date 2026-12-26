"""把 Model 寫成 GLB（glTF 2.0）。

頂點資料的用法：COLOR_0 = 顏色(sRGB) + 遮蔽；TEXCOORD_0 = (材質編號+參數, 原始 y)；TEXCOORD_1 = 原始 (x, z)。
原始座標讓著色器的木紋、排線在角色動作時仍貼在身上。
"""
import json
import struct
import numpy as np


def _u8weights(w):
    """量化成 0–255 且總和固定為 255"""
    q = np.floor(w * 255 + 0.5).astype(int)
    q[np.arange(len(q)), q.argmax(1)] += 255 - q.sum(1)
    return q.astype("u1")


def write(model, path):
    surfs = model.bake()
    k = getattr(model, "scale", 1.0)              # 用同一套人體尺寸雕好，再整個縮放
    if k != 1.0:
        surfs = {n: (q[0] * k,) + tuple(q[1:]) for n, q in surfs.items()}
        model.bones = [(n, par, pos * k) for n, par, pos in model.bones]
        model.height *= k
    for k, q in surfs.items():
        if not all(np.isfinite(x).all() for x in q):
            raise ValueError("%s 的 %s 表面含有 NaN" % (model.name, k))
    buf = bytearray()
    views, accs = [], []

    def acc(arr, ctype, typ, target=None, norm=False, minmax=False):
        while len(buf) % 4:
            buf.append(0)
        raw = arr.tobytes()
        v = {"buffer": 0, "byteOffset": len(buf), "byteLength": len(raw)}
        if target:
            v["target"] = target
        buf.extend(raw)
        views.append(v)
        a = {"bufferView": len(views) - 1, "componentType": ctype, "count": len(arr), "type": typ}
        if norm:
            a["normalized"] = True
        if minmax:
            a["min"] = [float(x) for x in arr.min(0)]
            a["max"] = [float(x) for x in arr.max(0)]
        accs.append(a)
        return len(accs) - 1

    prims, mats = [], []
    tris = verts = 0
    for surf, (V, N, C, F, W, M, Q, AO) in surfs.items():
        idx = np.argsort(-W, axis=1)[:, :4]
        if idx.shape[1] < 4:
            idx = np.pad(idx, ((0, 0), (0, 4 - idx.shape[1])))
            w = np.pad(np.take_along_axis(W, idx[:, :W.shape[1]], 1), ((0, 0), (0, 4 - W.shape[1])))
        else:
            w = np.take_along_axis(W, idx, 1)
        w = w / np.maximum(w.sum(1, keepdims=True), 1e-9)
        idx = np.where(w > 0, idx, 0)
        col = np.column_stack([C, AO])
        at = {
            "POSITION": acc(V.astype("<f4"), 5126, "VEC3", 34962, minmax=True),
            "NORMAL": acc(N.astype("<f4"), 5126, "VEC3", 34962),
            "COLOR_0": acc((np.clip(col, 0, 1) * 255 + 0.5).astype("u1"), 5121, "VEC4", 34962, norm=True),
            "TEXCOORD_0": acc(np.column_stack([M + np.clip(Q, 0, 0.98), V[:, 1]]).astype("<f4"), 5126, "VEC2", 34962),
            "TEXCOORD_1": acc(np.column_stack([V[:, 0], V[:, 2]]).astype("<f4"), 5126, "VEC2", 34962),
            "JOINTS_0": acc(idx.astype("u1"), 5121, "VEC4", 34962),
            "WEIGHTS_0": acc(_u8weights(w), 5121, "VEC4", 34962, norm=True),
        }
        ind = acc(F.astype("<u4").reshape(-1), 5125, "SCALAR", 34963)
        prims.append({"attributes": at, "indices": ind, "material": len(mats)})
        mats.append({"name": surf, "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0, "roughnessFactor": 1}})
        tris += len(F)
        verts += len(V)
    nodes = [{"name": model.name, "children": [1, 2]}, {"name": "Body", "mesh": 0, "skin": 0}]
    base = 2
    for name, par, pos in model.bones:
        rel = pos - (model.bones[par][2] if par >= 0 else 0)
        nodes.append({"name": name, "translation": [float(x) for x in rel]})
    for i, (name, par, pos) in enumerate(model.bones):
        if par >= 0:
            nodes[base + par].setdefault("children", []).append(base + i)
    inv = np.zeros((len(model.bones), 4, 4), "<f4")
    for i, (_, _, pos) in enumerate(model.bones):
        inv[i] = np.eye(4)
        inv[i, 3, :3] = -pos          # 以欄為主的矩陣
    ib = acc(inv.reshape(len(model.bones), 16), 5126, "MAT4")
    extras = {"height": model.height, "rig": model.rig, "floating": model.floating, **model.extras}
    nodes[0]["extras"] = extras
    doc = {
        "asset": {"version": "2.0", "generator": "cards_of_magic modelkit"},
        "scene": 0, "scenes": [{"nodes": [0]}], "nodes": nodes,
        "meshes": [{"name": model.name, "primitives": prims}],
        "skins": [{"joints": list(range(base, base + len(model.bones))), "inverseBindMatrices": ib, "skeleton": base}],
        "materials": mats, "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(buf)}],
    }
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    while len(buf) % 4:
        buf.append(0)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(buf)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(buf), 0x004E4942) + bytes(buf))
    return tris, verts
