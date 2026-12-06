import json, os, statistics

base = r"<PROJECT_ROOT>\diag\iq_compare"
orig = json.load(open(os.path.join(base, "gc05a2_orig.json")))
cur = json.load(open(os.path.join(base, "gc05a2_default_default_720lsc.json")))
tuned = json.load(open(os.path.join(base, "gc05a2_default_default.json")))

def lsc(o):
    return o["main_scene"][0]["sub_scene"][0]["scene_isp32"]["lsc_v2"]

lo, lc, lt = lsc(orig), lsc(cur), lsc(tuned)

print("=== resolutionAll ===")
print("orig:", json.dumps(lo["common"]["resolutionAll"], ensure_ascii=False)[:800])
print("cur :", json.dumps(lc["common"]["resolutionAll"], ensure_ascii=False)[:1200])
print("tuned:", json.dumps(lt["common"]["resolutionAll"], ensure_ascii=False)[:1600])

def tbl_summary(t, label):
    ta = t["tbl"]["tableAll"]
    print(f"\n=== {label}: tableAll n={len(ta)} ===")
    for i, item in enumerate(ta):
        keys = list(item.keys())
        name = item.get("name", "?")
        # 找数据数组
        info = []
        for k, v in item.items():
            if isinstance(v, list):
                info.append(f"{k}[{len(v)}]")
            elif isinstance(v, (int, float)):
                info.append(f"{k}={v}")
        print(f"  [{i}] keys={keys} name={name} {','.join(info)[:160]}")
    return ta

to = tbl_summary(lo, "orig")
tc = tbl_summary(lc, "current")
tt = tbl_summary(lt, "tuned")

# 对比前15张表内容
print("\n=== compare orig tables vs current first 15 ===")
for i in range(min(15, len(to), len(tc))):
    a = {k: v for k, v in to[i].items()}
    b = {k: v for k, v in tc[i].items()}
    same_keys = set(a) & set(b)
    diffs = []
    for k in same_keys:
        if a[k] != b[k]:
            if isinstance(a[k], list) and isinstance(b[k], list):
                diffs.append(f"{k} len {len(a[k])}->{len(b[k])} vals(0..4) {a[k][:5]} -> {b[k][:5]}")
            else:
                diffs.append(f"{k}: {a[k]} -> {b[k]}")
    print(f"  table[{i}] name {a.get('name')} / {b.get('name')} diffs={len(diffs)}")
    for d in diffs[:6]:
        print("     ", d[:200])

print("\n=== current tables 15..29 (new 720p) ===")
for i in range(15, len(tc)):
    item = tc[i]
    print(f"  [{i}] name={item.get('name')} keys={list(item.keys())}")

# 检查 tuned 与原厂 LSC 是否一致
print("\n=== tuned vs orig LSC resolutionAll ===")
print("tuned n_res:", len(lt["common"]["resolutionAll"]), "tables:", len(lt["tbl"]["tableAll"]))
