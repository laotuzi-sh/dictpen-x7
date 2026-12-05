import struct, hashlib, os

BOOT = r"<PROJECT_ROOT>\boot"
img = open(os.path.join(BOOT, "boot_b_new.img"), "rb").read()
dtb = open(os.path.join(BOOT, "dtb_venc.dtb"), "rb").read()
src = open(os.path.join(BOOT, "boot_a.img"), "rb").read()

magic, tsize = struct.unpack(">II", img[:8])
print("header magic %x totalsize 0x%x" % (magic, tsize))
fdt_pos, fdt_size = 0x800, int.from_bytes(img[0xd8:0xdc], "big")
ker_pos, ker_size = int.from_bytes(img[0x1b4:0x1b8], "big"), int.from_bytes(img[0x1a4:0x1a8], "big")
print("fdt: pos=0x%x size=%d (dtb len %d)" % (fdt_pos, fdt_size, len(dtb)))
print("kernel: pos=0x%x size=%d" % (ker_pos, ker_size))

ALIGN = lambda x: (x + 3) & ~3
# 模拟 U-Boot: fit_image_load_one 的块偏移
blk = 512
fdt_off = fdt_pos - tsize
ker_off = ker_pos - tsize
fdt_blkoff = (ALIGN(tsize) + fdt_off) // blk
ker_blkoff = (ALIGN(tsize) + ker_off) // blk
print("fdt blkoff", fdt_blkoff, "-> 0x%x" % (fdt_blkoff * blk))
print("kernel blkoff", ker_blkoff, "-> 0x%x" % (ker_blkoff * blk))
assert fdt_blkoff * blk == fdt_pos and ker_blkoff * blk == ker_pos

fdt_data = img[fdt_pos:fdt_pos + fdt_size]
print("dtb bytes equal:", fdt_data == dtb)
print("fdt hash ok:", hashlib.sha256(fdt_data).digest() == img[0x150:0x170])
ker = img[ker_pos:ker_pos + ker_size]
print("kernel equal orig:", ker == src[0xfa00:0xfa00 + ker_size])
print("kernel hash ok:", hashlib.sha256(ker).hexdigest() == img[0x240:0x260].hex())

# bootables size 模拟
off0 = fdt_off + ALIGN(fdt_size)
off1 = ker_off + ALIGN(ker_size)
need = ALIGN(tsize) + max(off0, off1)
print("bootables size 0x%x, partition 0x%x" % (need, len(img)))
assert need <= len(img)

# DTB 节点检查
def be32(b, o): return struct.unpack(">I", b[o:o+4])[0]
magic2, totalsize2, o_s, o_str, o_rsv, ver, last, cpuid, sz_str, sz_st = struct.unpack(">10I", dtb[:40])
strings = dtb[o_str:o_str+sz_str]
def gs(off):
    e = strings.find(b"\0", off); return strings[off:e].decode("utf-8", "replace")
o = o_s; cur = ""; stack = []; nodes = {}
while True:
    tag = be32(dtb, o); o += 4
    if tag == 1:
        e = dtb.find(b"\0", o); name = dtb[o:e].decode(); o = (e + 4) & ~3
        cur = ("/" + name if name else "/") if cur in ("", "/") else cur + "/" + name
        stack.append(cur); nodes[cur] = {}
    elif tag == 2:
        stack.pop(); cur = stack[-1] if stack else ""
    elif tag == 3:
        plen = be32(dtb, o); o += 4; noff = be32(dtb, o); o += 4
        pn = gs(noff); nodes[cur][pn] = dtb[o:o+plen]; o = (o + plen + 3) & ~3
    elif tag == 4:
        pass
    elif tag == 9:
        break
vr = [p for p in nodes if "rkvenc" in p or "ff36f000" in p]
print("venc/iommu nodes:", vr)
for p in vr:
    st = nodes[p].get("status", b"")
    print("  ", p, "status=", st)
