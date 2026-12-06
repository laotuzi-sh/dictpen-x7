import urllib.request, os
outdir = r"<PROJECT_ROOT>\gc05a2"
cands = [
 ("torvalds_master.c", "https://cdn.jsdelivr.net/gh/torvalds/linux@master/drivers/media/i2c/gc05a2.c"),
 ("torvalds_mirror.c", "https://raw.gitmirror.com/torvalds/linux/master/drivers/media/i2c/gc05a2.c"),
 ("rk_develop61.c", "https://cdn.jsdelivr.net/gh/rockchip-linux/kernel@develop-6.1/drivers/media/i2c/gc05a2.c"),
 ("rk_develop66.c", "https://cdn.jsdelivr.net/gh/rockchip-linux/kernel@develop-6.6/drivers/media/i2c/gc05a2.c"),
]
def fetch(url, timeout=60):
    req = urllib.request.Request(url, headers={"User-Agent":"Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()
best = None
for name, url in cands:
    try:
        d = fetch(url)
        txt = d.decode("utf-8", "replace")
        ok720 = ("1280" in txt and "720" in txt)
        print(name, "OK", len(d), "has720=", ok720)
        if ok720 and (best is None or len(d) > best[1]):
            best = (name, len(d), d)
    except Exception as e:
        print(name, "FAIL", type(e).__name__, str(e)[:80])
if best:
    open(os.path.join(outdir, "upstream_gc05a2_full.c"), "wb").write(best[2])
    print("saved", best[0], best[1])
