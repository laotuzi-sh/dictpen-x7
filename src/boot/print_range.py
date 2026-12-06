import sys
path = sys.argv[1]
lo = int(sys.argv[2]); hi = int(sys.argv[3])
data = open(path, "rb").read()
txt = data.replace(b"\x00", b"\n").decode("utf-8", "replace")
lines = txt.splitlines()
for i in range(lo, min(hi, len(lines))):
    print("%5d %s" % (i, lines[i][:210]))
