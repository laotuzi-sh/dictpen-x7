import re, sys
path = sys.argv[1]
data = open(path, "rb").read()
txt = data.replace(b"\x00", b"\n").decode("utf-8", "replace")
lines = txt.splitlines()
print("=====", path, "lines", len(lines))
kw = re.compile(r"Unable to handle|Internal error|pc :|lr :|Call trace|Kernel panic|rkvenc|mpp|BUG:|SError|watchdog|panic|Oops|Comm:")
hits = [i for i, l in enumerate(lines) if kw.search(l)]
print("hits:", len(hits))
for i in hits[:60]:
    print("%5d %s" % (i, lines[i][:200]))
