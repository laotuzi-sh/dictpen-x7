import struct, sys

path = r"<PROJECT_ROOT>\boot\boot_a.img"
data = open(path, "rb").read()

def be32(b, o): return struct.unpack(">I", b[o:o+4])[0]

buf = data
magic, totalsize, off_struct, off_strings, off_rsv, ver, lastver, cpuid, size_strings, size_struct = struct.unpack(">10I", buf[:40])
strings = buf[off_strings:off_strings+size_strings]
def gs(off):
    e = strings.find(b"\x00", off)
    return strings[off:e].decode("utf-8", "replace")

o = off_struct
stack, nodes, cur = [], {}, ""
while True:
    tag = be32(buf, o); o += 4
    if tag == 1:
        e = buf.find(b"\x00", o)
        name = buf[o:e].decode()
        o = (e + 4) & ~3
        if cur in ("", "/"):
            cur = "/" + name if name else "/"
        else:
            cur = cur + "/" + name
        nodes[cur] = {}
        stack.append(cur)
    elif tag == 2:
        stack.pop(); cur = stack[-1] if stack else ""
    elif tag == 3:
        plen = be32(buf, o); o += 4
        noff = be32(buf, o); o += 4
        pname = gs(noff)
        val = buf[o:o+plen]
        o = (o + plen + 3) & ~3
        nodes[cur][pname] = val
    elif tag == 4:
        pass
    elif tag == 9:
        break

def fmt(v):
    if len(v) in (1, 4, 8) and any(c < 9 for c in v):
        return "0x%x (%d)" % (int.from_bytes(v, "big"), int.from_bytes(v, "big"))
    if all(32 <= c < 127 or c == 0 for c in v):
        return repr(v.rstrip(b"\x00").decode("utf-8", "replace"))
    return v.hex()[:64] + ("..." if len(v) > 32 else "")

for p in sorted(nodes):
    print("\nNODE", p)
    for k, v in nodes[p].items():
        print("    %-28s = %s" % (k, fmt(v)))
