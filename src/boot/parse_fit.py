import struct, sys, os

path = sys.argv[1] if len(sys.argv) > 1 else r"<PROJECT_ROOT>\boot\boot_a.img"
data = open(path, "rb").read()

def be32(b, o): return struct.unpack(">I", b[o:o+4])[0]
def be64(b, o): return struct.unpack(">Q", b[o:o+8])[0]

def parse_fdt(buf, base=0):
    magic, totalsize, off_struct, off_strings, off_rsv, ver, lastver, cpuid, size_strings, size_struct = struct.unpack(">10I", buf[:40])
    assert magic == 0xd00dfeed, hex(magic)
    strings = buf[off_strings:off_strings+size_strings]
    def getstr(off):
        end = strings.find(b"\x00", off)
        return strings[off:end].decode("utf-8", "replace")
    o = off_struct
    stack = []
    node_paths = []
    nodes = {}
    cur_path = ""
    while True:
        tag = be32(buf, o); o += 4
        if tag == 1:  # BEGIN_NODE
            end = buf.find(b"\x00", o)
            name = buf[o:end].decode("utf-8", "replace")
            o = (end + 4) & ~3
            if cur_path in ("", "/"):
                cur_path = "/" + name if name else "/"
            else:
                cur_path = cur_path + "/" + name
            nodes[cur_path] = {}
            stack.append(cur_path)
        elif tag == 2:  # END_NODE
            stack.pop()
            cur_path = stack[-1] if stack else ""
        elif tag == 3:  # PROP
            plen = be32(buf, o); o += 4
            nameoff = be32(buf, o); o += 4
            pname = getstr(nameoff)
            val = buf[o:o+plen]
            o = (o + plen + 3) & ~3
            nodes[cur_path][pname] = val
        elif tag == 4:
            pass
        elif tag == 9:
            break
        else:
            raise SystemExit("bad tag %d at %d" % (tag, o))
    return nodes, totalsize

nodes, ts = parse_fdt(data)
print("FIT totalsize:", ts, "file size:", len(data))

def sval(v):
    if v is None: return None
    if len(v) in (4, 8):
        return "0x%x" % int.from_bytes(v, "big")
    if len(v) and v[-1] == 0:
        try: return v.rstrip(b"\x00").decode()
        except: pass
    return "<%d bytes>" % len(v)

for p in sorted(nodes):
    if p in ("/",):
        continue
    props = nodes[p]
    if any(k in props for k in ("data-position", "data-size", "type", "compression")):
        print("\nNODE", p)
        for k in ("description", "type", "compression", "os", "arch", "data-position", "data-size", "data-offset", "load", "entry", "algo", "value", "key-name-hint", "sign-images", "default", "timestamp"):
            if k in props:
                print("   %-16s = %s" % (k, sval(props[k])))

# 找 fdt 数据
cfg = nodes.get("/images/fdt") or {}
pos = cfg.get("data-position"); size = cfg.get("data-size")
if pos and size:
    p = int.from_bytes(pos, "big"); s = int.from_bytes(size, "big")
    dtb = data[p:p+s]
    print("\nDTB at 0x%x size %d magic %s" % (p, s, dtb[:4].hex()))
    out = os.path.join(os.path.dirname(path), "dtb_orig.dtb")
    open(out, "wb").write(dtb)
    print("saved", out)
    n2, ts2 = parse_fdt(dtb)
    print("DTB totalsize", ts2, "model:", (n2.get("/", {}).get("model", b"") or b"").rstrip(b"\x00").decode("utf-8", "replace"))
    print("has rkvenc:", any("rkvenc" in k for k in n2))
    print("has iommu ff36f000:", any("ff36f000" in k for k in n2))
