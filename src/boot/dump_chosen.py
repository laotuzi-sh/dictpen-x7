import struct, sys
path = sys.argv[1] if len(sys.argv) > 1 else r"<PROJECT_ROOT>\boot\boot_a.img"
data = open(path, "rb").read()
def be32(b, o): return struct.unpack(">I", b[o:o+4])[0]
magic, totalsize, off_s, off_str, off_rsv, ver, last, cpuid, sz_str, sz_struct = struct.unpack(">10I", data[:40])
strings = data[off_str:off_str+sz_str]
def gs(off):
    e = strings.find(b"\0", off); return strings[off:e].decode("utf-8", "replace")
o = off_s; cur = ""; stack = []; nodes = {}
while True:
    tag = be32(data, o); o += 4
    if tag == 1:
        e = data.find(b"\0", o); name = data[o:e].decode(); o = (e + 4) & ~3
        cur = ("/" + name if name else "/") if cur in ("", "/") else cur + "/" + name
        stack.append(cur); nodes[cur] = {}
    elif tag == 2:
        stack.pop(); cur = stack[-1] if stack else ""
    elif tag == 3:
        plen = be32(data, o); o += 4; noff = be32(data, o); o += 4
        pn = gs(noff); val = data[o:o+plen]; o = (o + plen + 3) & ~3
        nodes[cur][pn] = val
    elif tag == 4:
        pass
    elif tag == 9:
        break
    else:
        raise SystemExit("tag %d" % tag)
for p in ["/", "/chosen", "/configurations", "/configurations/conf"]:
    if p in nodes:
        print("==", p)
        for k, v in nodes[p].items():
            try: sv = v.rstrip(b"\0").decode()
            except Exception: sv = v.hex()
            print("   %s = %r" % (k, sv if len(sv) < 400 else sv[:400] + "..."))
print("all nodes:", sorted(nodes))
