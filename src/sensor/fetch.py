import base64, urllib.request, os
outdir = r"<PROJECT_ROOT>\gc05a2"
def get(url, timeout=120):
    req = urllib.request.Request(url, headers={"User-Agent":"Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()
tasks = [
 ("rk_develop510_gc05a2.c", "https://cdn.jsdelivr.net/gh/rockchip-linux/kernel@develop-5.10/drivers/media/i2c/gc05a2.c", False),
 ("upstream_gc05a2.c", "https://linux.googlesource.com/linux/kernel/git/torvalds/linux/+/master/drivers/media/i2c/gc05a2.c?format=TEXT", True),
]
for name, url, is_b64 in tasks:
    try:
        data = get(url)
        if is_b64:
            data = base64.b64decode(data)
        p = os.path.join(outdir, name)
        open(p, "wb").write(data)
        print(name, "OK", len(data))
    except Exception as e:
        print(name, "FAIL", type(e).__name__, e)
