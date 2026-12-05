import os
import struct

PATH = r"<HOME>/Downloads/DictPen_X7_work_20261113.zip"

import zipfile

zf = zipfile.ZipFile(PATH)
# stream-parse: find RKAF offset by scanning first 4MB for b'RKAF'
with zf.open("./fw_4.8.6.img") as f:
    head = f.read(4 << 20)

idx = head.find(b"RKAF")
print("RKAF at:", idx)

base = idx
length = struct.unpack_from("<I", head, base + 4)[0]
print("rkaf section length:", length, "-> end:", base + length)
num = struct.unpack_from("<I", head, base + 0x88)[0]
print("num parts:", num)

ENTRY = 0x70
HEADER = 0x8C
entries = []
for i in range(num):
    off = base + HEADER + i * ENTRY
    raw = head[off:off + ENTRY]
    name = raw[0:32].split(b"\x00")[0].decode("latin1")
    fname = raw[32:92].split(b"\x00")[0].decode("latin1")
    nums = struct.unpack_from("<IIIII", raw, 92)
    entries.append((name, fname, nums))
    print("%2d %-10s %-18s %s" % (i, name, fname, nums))

# locate install.img
for name, fname, nums in entries:
    if name == "install":
        nand_size, pos, nand_addr, padded, size = nums
        print("install.img: pos=%d padded=%d size=%d file_off=%d" % (pos, padded, size, base + pos))
