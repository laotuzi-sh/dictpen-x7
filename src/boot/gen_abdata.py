import struct, zlib, sys

A_free = len(sys.argv) > 1 and sys.argv[1] == "a"

def slot(priority, tries, successful):
    return bytes([priority & 0xF, tries & 0xF, 1 if successful else 0, 0])

data = bytearray()
data += b"AVB0"
data += bytes([1, 0])          # version 1.0
data += b"\x00\x00"            # reserved1
if A_free:
    # 回退到 A：A 优先且 successful
    data += slot(15, 3, 1)
    data += slot(14, 0, 0)
else:
    # 一次性启动 B，失败回退 A
    data += slot(14, 0, 1)     # A: 低优先、successful、无 tries
    data += slot(15, 1, 0)     # B: 高优先、1 次机会
data += b"\x00" * 16           # reserved2
data += b"\x00" * 4            # crc32 placeholder
data += b"\x00" * 28           # reserved3
assert len(data) == 64, len(data)

crc = zlib.crc32(bytes(data)) & 0xFFFFFFFF
data[36:40] = struct.pack("<I", crc)

out = r"<PROJECT_ROOT>\boot\ab_data.bin"
open(out, "wb").write(data)
print("crc32=0x%08x size=%d" % (crc, len(data)))
print(data.hex())
