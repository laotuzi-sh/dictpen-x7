import struct

PATH = r"<HOME>/WorkBuddy/2026-11-13-20-44-09/dictpen_analysis/fw_full_4.8.6_diag_no_write.img"
RKAF = 363046
HEADER = 0x8C
ENTRY = 0x70
COUNT = 7

fsize = __import__("os").path.getsize(PATH)

with open(PATH, "rb") as f:
    for i in range(COUNT):
        base = RKAF + HEADER + i * ENTRY
        f.seek(base)
        raw = f.read(ENTRY)
        name = raw[0:32].split(b"\x00")[0].decode("latin1")
        fname = raw[32:92].split(b"\x00")[0].decode("latin1")
        nums = struct.unpack_from("<IIIII", raw, 92)
        print("== [%d] name=%-12s file=%-20s fields=%s" % (i, name, fname, nums))
        for v in nums:
            if 0 < v < fsize - RKAF:
                f.seek(RKAF + v)
                magic = f.read(24)
                printable = "".join(chr(b) if 32 <= b < 127 else "." for b in magic)
                print("     pos? %-12d magic=%s | %s" % (v, magic.hex(), printable))
