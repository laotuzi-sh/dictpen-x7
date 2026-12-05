import sys
BOOT = r"<PROJECT_ROOT>\boot"
data = open(BOOT + r"\pstore_1.txt", "rb").read()
txt = data.replace(b"\x00", b"\n").decode("utf-8", "replace")
lines = txt.splitlines()
start = 1239
end = 1330
for i in range(start, min(end, len(lines))):
    print("%5d %s" % (i, lines[i][:220]))
