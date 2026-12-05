import struct
import sys

PATH = r"<HOME>/WorkBuddy/2026-11-13-20-44-09/dictpen_analysis/fw_full_4.8.6_diag_no_write.img"
RKAF = 363046

with open(PATH, "rb") as f:
    f.seek(RKAF)
    head = f.read(0x100)
    print("magic:", head[:4])
    length = struct.unpack_from("<I", head, 4)[0]
    model = head[8:8 + 34].split(b"\x00")[0].decode("latin1")
    rkid = head[42:42 + 30].split(b"\x00")[0].decode("latin1")
    maker = head[72:72 + 56].split(b"\x00")[0].decode("latin1")
    ver = head[128:128 + 4]
    num = struct.unpack_from("<I", head, 132)[0]
    print("header_len:", length, "model:", model, "id:", rkid, "maker:", maker, "ver:", ver, "parts:", num)

    ENTRY = 136
    base = RKAF + 0x200
    data_start = RKAF + length
    print("data_start:", data_start)
    total = 0
    for i in range(num):
        f.seek(base + i * ENTRY)
        raw = f.read(ENTRY)
        name = raw[0:32].split(b"\x00")[0].decode("latin1")
        fname = raw[32:92].split(b"\x00")[0].decode("latin1")
        nand_size, pos, nand_addr, padded, size = struct.unpack_from("<IIIII", raw, 92)
        offset = data_start + pos
        f.seek(offset)
        magic = f.read(16)
        total += padded
        print(
            "%-10s file=%-28s pos=%-11d padded=%-11d size=%-11d off=%-11d magic=%s"
            % (name, fname, pos, padded, size, offset, magic.hex())
        )
    print("sum_padded:", total)
