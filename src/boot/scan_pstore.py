import re, sys
BOOT = r"<PROJECT_ROOT>\boot"
for fn in ("pstore_0.txt", "pstore_1.txt"):
    data = open(BOOT + "\\" + fn, "rb").read()
    txt = data.replace(b"\x00", b"\n").decode("utf-8", "replace")
    lines = txt.splitlines()
    print("=====", fn, "lines", len(lines))
    kw = re.compile(r"Unable to handle|Internal error|pc :|lr :|Call trace|Kernel panic|rkvenc|mpp_|BUG:|SError|watchdog|panic|Oops|die|CPU:")
    hits = [i for i, l in enumerate(lines) if kw.search(l)]
    print("hits:", len(hits))
    for i in hits[:120]:
        print("%5d %s" % (i, lines[i][:200]))
