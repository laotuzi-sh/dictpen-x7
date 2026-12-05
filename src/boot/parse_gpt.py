import struct
d = open(r"<PROJECT_ROOT>\boot\gpt.bin", "rb").read()
print("mbr sig", d[510:512].hex(), "gpt sig", d[512:520])
hdr = d[512:512+92]
sig, rev, hsz, crc, rsv, mylba, altlba, first, last, guid, ent_lba, nent, esz, ent_crc = struct.unpack("<8sIIIIQQQQ16sQIII", hdr[:92])
print("entries @LBA", ent_lba, "count", nent, "esz", esz)
off = ent_lba*512
for i in range(nent):
    e = d[off+i*esz: off+(i+1)*esz]
    if e[:16] == b"\x00"*16:
        continue
    first_lba, last_lba, attrs = struct.unpack("<QQQ", e[:24])
    name = e[56:128].decode("utf-16-le").rstrip("\x00")
    print("%2d %-12s start=%d (%dMB) size=%d blocks (%.1fMB) attr=0x%x" % (
        i+1, name, first_lba, first_lba//2048, last_lba-first_lba+1, (last_lba-first_lba+1)/2048, attrs))
