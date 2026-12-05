import struct, hashlib, os

BOOT = r"<PROJECT_ROOT>\boot"
src = os.path.join(BOOT, "boot_a.img")
dtb = open(os.path.join(BOOT, "dtb_venc.dtb"), "rb").read()
d = open(src, "rb").read()

# ---- sanity checks on original FIT ----
magic, totalsize = struct.unpack(">II", d[:8])
assert magic == 0xd00dfeed and totalsize == 0x600, (hex(magic), hex(totalsize))
fdt_pos, fdt_size = 0x800, int.from_bytes(d[0xd8:0xdc], "big")
ker_pos, ker_size = int.from_bytes(d[0x1b4:0x1b8], "big"), int.from_bytes(d[0x1a4:0x1a8], "big")
print("orig: fdt pos=0x%x size=%d, kernel pos=0x%x size=%d" % (fdt_pos, fdt_size, ker_pos, ker_size))
assert fdt_pos == 0x800 and ker_pos == 0xfa00 and ker_size == 0x9f5008

kernel = d[ker_pos:ker_pos + ker_size]
head = bytearray(d[:0x600])

new_size = len(dtb)
new_pos = (fdt_pos + new_size + 0x1ff) & ~0x1ff   # 512 对齐
print("new: fdt pos=0x%x size=%d, kernel pos=0x%x" % (fdt_pos, new_size, new_pos))

# patch header cells (same-length 4-byte / 32-byte props)
head[0xd8:0xdc] = struct.pack(">I", new_size)          # /images/fdt data-size
head[0x150:0x170] = hashlib.sha256(dtb).digest()       # /images/fdt/hash value
head[0x1b4:0x1b8] = struct.pack(">I", new_pos)         # /images/kernel data-position

total = len(d)
out = bytearray(total)
out[0:0x600] = head
out[fdt_pos:fdt_pos + new_size] = dtb
out[new_pos:new_pos + ker_size] = kernel

outp = os.path.join(BOOT, "boot_b_new.img")
open(outp, "wb").write(out)
print("written", outp, len(out), "md5", hashlib.md5(out).hexdigest())
