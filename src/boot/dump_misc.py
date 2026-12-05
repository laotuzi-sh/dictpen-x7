import hashlib
BOOT = r"<PROJECT_ROOT>\boot"
cur = open(BOOT + r"\misc_now4k.bin", "rb").read()
bak = open(BOOT + r"\misc_backup.bin", "rb").read()
for name, b in (("now", cur), ("bak", bak)):
    print("==", name)
    for off in range(0x800, 0x900, 16):
        print("0x%03x  %s" % (off, b[off:off+16].hex(" ")))
