import os
import struct
import sys


class Ext4:
    def __init__(self, path):
        self.data = open(path, "rb").read()
        sb = self.data[1024:2048]
        if sb[56:58] != b"\x53\xef":
            raise ValueError("Not an ext2/3/4 image")
        self.blocks_count = self.u32(sb, 4)
        self.first_data_block = self.u32(sb, 20)
        self.block_size = 1024 << self.u32(sb, 24)
        self.blocks_per_group = self.u32(sb, 32)
        self.inodes_per_group = self.u32(sb, 40)
        self.inode_size = self.u16(sb, 88)
        self.feature_incompat = self.u32(sb, 96)
        self.desc_size = self.u16(sb, 254) if self.feature_incompat & 0x80 else 32
        self.desc_size = max(32, self.desc_size)
        if self.u32(sb, 336):
            self.blocks_count |= self.u32(sb, 336) << 32
        self.group_count = (self.blocks_count - self.first_data_block + self.blocks_per_group - 1) // self.blocks_per_group
        self.gdt_offset = (self.first_data_block + 1) * self.block_size
        print("block_size=%d blocks=%d groups=%d inodes/group=%d inode_size=%d desc_size=%d" % (
            self.block_size, self.blocks_count, self.group_count,
            self.inodes_per_group, self.inode_size, self.desc_size))

    @staticmethod
    def u16(buf, off):
        return struct.unpack_from("<H", buf, off)[0]

    @staticmethod
    def u32(buf, off):
        return struct.unpack_from("<I", buf, off)[0]

    def inode(self, number):
        group = (number - 1) // self.inodes_per_group
        index = (number - 1) % self.inodes_per_group
        desc = self.gdt_offset + group * self.desc_size
        table = self.u32(self.data, desc + 8)
        if self.desc_size >= 64:
            table |= self.u32(self.data, desc + 40) << 32
        off = table * self.block_size + index * self.inode_size
        raw = self.data[off:off + self.inode_size]
        mode = self.u16(raw, 0)
        size = self.u32(raw, 4)
        if mode & 0xF000 == 0x8000:
            size |= self.u32(raw, 108) << 32
        return {
            "number": number,
            "mode": mode,
            "size": size,
            "flags": self.u32(raw, 32),
            "raw": raw,
        }

    def extents(self, block):
        magic, entries, maximum, depth = struct.unpack_from("<HHHH", block, 0)
        if magic != 0xF30A:
            raise ValueError("Bad extent header")
        result = []
        if depth == 0:
            for i in range(entries):
                logical, length, start_hi, start_lo = struct.unpack_from("<IHHI", block, 12 + i * 12)
                physical = start_lo | (start_hi << 32)
                result.append((logical, length & 0x7FFF, physical))
        else:
            for i in range(entries):
                leaf_lo = self.u32(block, 12 + i * 12 + 4)
                leaf_hi = self.u16(block, 12 + i * 12 + 8)
                leaf = leaf_lo | (leaf_hi << 32)
                child = self.data[leaf * self.block_size:(leaf + 1) * self.block_size]
                result.extend(self.extents(child))
        return result

    def block_map(self, inode):
        raw = inode["raw"]
        result = {}
        if inode["flags"] & 0x80000:
            for logical, length, physical in self.extents(raw[40:100]):
                for i in range(length):
                    result[logical + i] = physical + i
        else:
            direct = struct.unpack_from("<15I", raw, 40)
            for logical, physical in enumerate(direct[:12]):
                if physical:
                    result[logical] = physical
        return result

    def read(self, inode):
        block_map = self.block_map(inode)
        block_count = (inode["size"] + self.block_size - 1) // self.block_size
        output = bytearray()
        zero = bytes(self.block_size)
        for logical in range(block_count):
            physical = block_map.get(logical)
            if physical:
                output.extend(self.data[physical * self.block_size:(physical + 1) * self.block_size])
            else:
                output.extend(zero)
        return bytes(output[:inode["size"]])

    def directory(self, inode):
        data = self.read(inode)
        entries = []
        for base in range(0, len(data), self.block_size):
            off = base
            end = min(base + self.block_size, len(data))
            while off + 8 <= end:
                number = self.u32(data, off)
                rec_len = self.u16(data, off + 4)
                name_len = data[off + 6]
                file_type = data[off + 7]
                if rec_len < 8 or rec_len % 4 or off + rec_len > end:
                    break
                name = data[off + 8:off + 8 + name_len].decode("utf-8", "replace")
                if number and name not in (".", ".."):
                    entries.append((name, number, file_type))
                off += rec_len
        return entries

    def walk(self, inode_number=2, path="/", depth=0, seen=None):
        if seen is None:
            seen = set()
        inode = self.inode(inode_number)
        is_dir = inode["mode"] & 0xF000 == 0x4000
        print("%s%s inode=%d mode=%o size=%d" % ("  " * depth, path, inode_number, inode["mode"], inode["size"]))
        if inode_number in seen or depth > 8:
            return
        seen.add(inode_number)
        if is_dir:
            for name, number, file_type in self.directory(inode):
                child_path = path.rstrip("/") + "/" + name
                self.walk(number, child_path, depth + 1, seen)

    def find(self, path):
        current = self.inode(2)
        for component in [x for x in path.split("/") if x]:
            matches = [x for x in self.directory(current) if x[0] == component]
            if not matches:
                raise KeyError(path)
            current = self.inode(matches[0][1])
        return current


if __name__ == "__main__":
    image = sys.argv[1]
    fs = Ext4(image)
    if len(sys.argv) == 2:
        fs.walk()
    else:
        output_dir = sys.argv[2]
        os.makedirs(output_dir, exist_ok=True)
        for path in sys.argv[3:]:
            inode = fs.find(path)
            data = fs.read(inode)
            output = os.path.join(output_dir, os.path.basename(path))
            open(output, "wb").write(data)
            print("extracted %s -> %s (%d bytes)" % (path, output, len(data)))
