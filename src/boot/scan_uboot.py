import re, sys, struct

path = r"<PROJECT_ROOT>\boot\uboot_a.img"
data = open(path, "rb").read()
print("size", len(data), "magic", data[:8].hex())

# 1) strings
strs = [(m.start(), m.group().decode("latin1")) for m in re.finditer(rb"[\x20-\x7e]{6,}", data)]
kw = ["bootcmd", "slot_suffix", "boot_android", "androidboot", "fastboot", "recovery",
      "boot_fit", "bootm", "misc", "avb", "AB0", "bootargs", "distro", "boot_a", "boot_b",
      "root=", "dev/mmcblk", "Android", "bootdelay", "preboot"]
hits = [(o, s) for o, s in strs if any(k.lower() in s.lower() for k in kw)]
print("string hits:", len(hits))
for o, s in hits[:400]:
    print("0x%06x  %s" % (o, s[:160]))

# 2) mystery 4m fdt
p2 = r"<PROJECT_ROOT>\boot\mystery_4m.img"
d2 = open(p2, "rb").read()
def be32(b, o): return struct.unpack(">I", b[o:o+4])[0]
magic, totalsize, off_s, off_str, off_rsv, ver, last, cpuid, sz_str, sz_struct = struct.unpack(">10I", d2[:40])
print("\nmystery: magic %x totalsize %d" % (magic, totalsize))
strings = d2[off_str:off_str+sz_str]
def gs(off):
    e = strings.find(b"\0", off); return strings[off:e].decode("utf-8", "replace")
o = off_s; cur = ""; stack = []; nodes = {}
while True:
    tag = be32(d2, o); o += 4
    if tag == 1:
        e = d2.find(b"\0", o); name = d2[o:e].decode(); o = (e + 4) & ~3
        cur = ("/" + name if name else "/") if cur in ("", "/") else cur + "/" + name
        stack.append(cur); nodes[cur] = {}
    elif tag == 2:
        stack.pop(); cur = stack[-1] if stack else ""
    elif tag == 3:
        plen = be32(d2, o); o += 4; noff = be32(d2, o); o += 4
        pn = gs(noff); val = d2[o:o+plen]; o = (o + plen + 3) & ~3
        nodes[cur][pn] = val
    elif tag == 4:
        pass
    elif tag == 9:
        break
    else:
        print("bad tag", tag); break
for p in sorted(nodes):
    print("NODE", p)
    for k, v in nodes[p].items():
        try: sv = v.rstrip(b"\0").decode()
        except Exception: sv = v.hex()
        print("   %s = %r" % (k, sv if len(sv) < 400 else sv[:400] + "..."))
