#!/usr/bin/env python3
"""把 scripts/modelkit 裡的雕塑烘焙成 game/assets/models/*.glb。

用法：python3 scripts/build_models.py [--only id1,id2] [--jobs 4]
需要：numpy、scikit-image、fast-simplification
"""
import argparse
import importlib
import multiprocessing as mp
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
OUT = os.path.join(HERE, "..", "game", "assets", "models")
MODULES = ["beasts", "people", "crowd", "spirits", "holy", "warlock", "devices", "effects", "plates", "props", "trickster", "dream", "fallen", "story", "summon"]


def catalog():
    out = {}
    for name in MODULES:
        if os.path.exists(os.path.join(HERE, "modelkit", name + ".py")):
            mod = importlib.import_module("modelkit." + name)
            for k, fn in mod.ALL.items():
                out[k] = (name, fn)
    return out


def bake(key):
    from modelkit import glb
    t = time.time()
    m = catalog()[key][1]()
    tris, verts = glb.write(m, os.path.join(OUT, key + ".glb"))
    return key, tris, verts, time.time() - t, os.path.getsize(os.path.join(OUT, key + ".glb"))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--jobs", type=int, default=4)
    a = ap.parse_args()
    os.makedirs(OUT, exist_ok=True)
    keys = [k for k in catalog() if not a.only or k in a.only.split(",")]
    os.environ.setdefault("OMP_NUM_THREADS", "1")
    with mp.Pool(min(a.jobs, len(keys))) as pool:
        for r in pool.imap_unordered(bake, keys):
            print("%-20s %6d 面 %6d 頂點 %5.1f 秒 %5d KB" % (r[0], r[1], r[2], r[3], r[4] // 1024), flush=True)
