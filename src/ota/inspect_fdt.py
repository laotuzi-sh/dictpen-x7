import struct
import sys


FDT_BEGIN_NODE = 1
FDT_END_NODE = 2
FDT_PROP = 3
FDT_NOP = 4
FDT_END = 9


class Node:
    def __init__(self, name):
        self.name = name
        self.props = {}
        self.children = []

    def child(self, name):
        for node in self.children:
            if node.name == name:
                return node
        return None


class FDT:
    def __init__(self, data):
        self.data = data
        header = struct.unpack_from(">10I", data, 0)
        if header[0] != 0xD00DFEED:
            raise ValueError("Bad FDT magic")
        self.total_size = header[1]
        self.struct_offset = header[2]
        self.strings_offset = header[3]
        self.strings_size = header[8]
        self.root = self.parse()

    def property_name(self, offset):
        start = self.strings_offset + offset
        end = self.data.index(0, start)
        return self.data[start:end].decode("ascii", "replace")

    def parse(self):
        off = self.struct_offset
        stack = []
        root = None
        while off + 4 <= len(self.data):
            token = struct.unpack_from(">I", self.data, off)[0]
            off += 4
            if token == FDT_BEGIN_NODE:
                end = self.data.index(0, off)
                name = self.data[off:end].decode("utf-8", "replace")
                off = (end + 4) & ~3
                node = Node(name)
                if stack:
                    stack[-1].children.append(node)
                else:
                    root = node
                stack.append(node)
            elif token == FDT_END_NODE:
                stack.pop()
            elif token == FDT_PROP:
                length, name_offset = struct.unpack_from(">II", self.data, off)
                off += 8
                value = self.data[off:off + length]
                off = (off + length + 3) & ~3
                stack[-1].props[self.property_name(name_offset)] = value
            elif token == FDT_NOP:
                pass
            elif token == FDT_END:
                break
            else:
                raise ValueError("Unknown FDT token %d at %d" % (token, off - 4))
        return root


def format_value(name, value):
    string_props = {
        "description", "compatible", "type", "arch", "os", "compression",
        "algo", "key-name-hint", "sign-images", "required", "firmware",
        "loadables", "kernel", "fdt", "model", "status", "device_type",
    }
    integer_props = {
        "data-position", "data-size", "data-offset", "entry", "load",
        "timestamp", "totalsize", "rollback-index", "#address-cells",
        "#size-cells", "phandle", "linux,phandle",
    }
    if name in string_props:
        return repr(value.rstrip(b"\0").decode("utf-8", "replace"))
    if name in integer_props and len(value) % 4 == 0:
        values = struct.unpack(">%dI" % (len(value) // 4), value)
        return " ".join("0x%x" % x for x in values)
    if len(value) <= 32:
        return "0x" + value.hex()
    return "0x" + value[:32].hex() + "... (%d bytes)" % len(value)


def print_tree(node, prefix=""):
    path = prefix.rstrip("/") + "/" + node.name if node.name else "/"
    print(path)
    for name, value in node.props.items():
        print("  %s = %s" % (name, format_value(name, value)))
    for child in node.children:
        print_tree(child, path)


if __name__ == "__main__":
    data = open(sys.argv[1], "rb").read()
    offset = int(sys.argv[2], 0) if len(sys.argv) > 2 else 0
    fdt = FDT(data[offset:])
    print("FDT totalsize=%d" % fdt.total_size)
    print_tree(fdt.root)
