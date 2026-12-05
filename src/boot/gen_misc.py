import zlib, struct, hashlib, os

BOOT = r"<PROJECT_ROOT>\boot"
cur = open(os.path.join(BOOT, "misc_now4k.bin"), "rb").read()
base = bytearray(cur)

def make_ab(a_prio, b_prio, tries=3, last_boot=0):
    rec = bytearray(32)
    rec[0:4] = b"\x00AB0"
    rec[4] = 1
    rec[5] = 0
    rec[8:12] = bytes([a_prio, tries, 0, 0])
    rec[12:16] = bytes([b_prio, tries, 0, 0])
    rec[16] = last_boot
    rec[28:32] = struct.pack(">I", zlib.crc32(bytes(rec[:28])) & 0xffffffff)
    return rec

base[0:64] = b"\x00" * 64          # 清除早前写到 offset 0 的 AVB0 实验数据
base[0x800:0x820] = make_ab(14, 15)  # slot B 优先
open(os.path.join(BOOT, "misc_slotb.bin"), "wb").write(base)
print("misc_slotb md5", hashlib.md5(base).hexdigest(), "record", base[0x800:0x820].hex())

full = bytearray(cur)
full[0x800:0x820] = make_ab(15, 14)
open(os.path.join(BOOT, "misc_slota.bin"), "wb").write(full)
print("misc_slota md5", hashlib.md5(full).hexdigest())
