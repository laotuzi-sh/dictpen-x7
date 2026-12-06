import json, os, sys, hashlib

base = r"<PROJECT_ROOT>\diag\iq_compare"
files = {
    "orig": os.path.join(base, "gc05a2_orig.json"),
    "current_720lsc": os.path.join(base, "gc05a2_default_default_720lsc.json"),
    "nolsc": os.path.join(base, "gc05a2_default_default_nolsc.json"),
    "tuned_1.3M": os.path.join(base, "gc05a2_default_default.json"),
}

def load(p):
    with open(p, "rb") as f:
        raw = f.read()
    try:
        return json.loads(raw), None
    except Exception as e:
        # 可能是多对象拼接
        return None, str(e)

data = {}
for k, p in files.items():
    obj, err = load(p)
    print(f"=== {k} size={os.path.getsize(p)} md5={hashlib.md5(open(p,'rb').read()).hexdigest()}")
    if obj is None:
        print("  JSON parse error:", err)
        # 尝试逐对象扫描
        txt = open(p, encoding="utf-8", errors="replace").read()
        print("  first 200 chars:", repr(txt[:200]))
        data[k] = None
    else:
        print("  top keys:", list(obj.keys())[:20] if isinstance(obj, dict) else type(obj))
        data[k] = obj

def flatten(o, prefix=""):
    out = {}
    if isinstance(o, dict):
        for kk, vv in o.items():
            out.update(flatten(vv, f"{prefix}/{kk}"))
    elif isinstance(o, list):
        out[f"{prefix}/__len__"] = len(o)
        for i, vv in enumerate(o[:3]):
            out.update(flatten(vv, f"{prefix}[{i}]"))
    else:
        out[prefix] = o
    return out

def summarize(name, obj):
    if not isinstance(obj, dict):
        return
    print(f"\n########## {name} ##########")
    for k, v in obj.items():
        if isinstance(v, dict):
            n = len(v)
            print(f"  {k}: dict({n}) keys={list(v.keys())[:8]}")
        elif isinstance(v, list):
            print(f"  {k}: list({len(v)})")
        else:
            print(f"  {k}: {v!r}")

for k in ["orig", "current_720lsc", "nolsc"]:
    summarize(k, data[k])

# 比较 orig vs current 的扁平 key 集合
if all(isinstance(data[k], dict) for k in ["orig", "current_720lsc"]):
    fo = flatten(data["orig"])
    fc = flatten(data["current_720lsc"])
    so, sc = set(fo), set(fc)
    print("\n===== orig vs current_720lsc =====")
    print("only in orig:", len(so - sc))
    for k in sorted(so - sc)[:60]:
        v = fo[k]
        s = str(v)
        print("  -", k, "=", s[:80])
    print("only in current:", len(sc - so))
    for k in sorted(sc - so)[:60]:
        v = fc[k]
        s = str(v)
        print("  +", k, "=", s[:80])
    common = so & sc
    diffs = [(k, fo[k], fc[k]) for k in common if fo[k] != fc[k]]
    print("changed values:", len(diffs))
    for k, a, b in diffs[:80]:
        print("  *", k, ":", str(a)[:60], "->", str(b)[:60])
