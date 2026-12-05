import zlib, struct, sys
p = r"<PROJECT_ROOT>\boot\misc_backup.bin"
d = open(p, "rb").read()
rec = d[0x800:0x800+32]
print("record:", rec.hex())
print("magic:", rec[0:4])
print("version:", rec[4], rec[5])
s0 = struct.unpack("<BBBB", rec[8:12]); s1 = struct.unpack("<BBBB", rec[12:16])
print("slotA priority=%d tries=%d successful=%d" % s0[:3])
print("slotB priority=%d tries=%d successful=%d" % s1[:3])
print("last_boot:", rec[16])
stored = struct.unpack(">I", rec[28:32])[0]
calc = zlib.crc32(rec[:28]) & 0xffffffff
print("stored crc BE = 0x%08x, calc = 0x%08x, match=%s" % (stored, calc, stored == calc))
print("offset0..0x40:", d[:0x40].hex())
