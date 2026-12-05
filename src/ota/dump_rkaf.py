PATH = r"<HOME>/WorkBuddy/2026-11-13-20-44-09/dictpen_analysis/fw_full_4.8.6_diag_no_write.img"
RKAF = 363046

with open(PATH, "rb") as f:
    f.seek(RKAF)
    blob = f.read(0x400)

for off in range(0, len(blob), 16):
    chunk = blob[off:off + 16]
    hexpart = " ".join("%02x" % b for b in chunk)
    ascii_part = "".join(chr(b) if 32 <= b < 127 else "." for b in chunk)
    print("%04x  %-47s  %s" % (off, hexpart, ascii_part))
