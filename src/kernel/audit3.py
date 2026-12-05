p = r"<PROJECT_ROOT>\kernel\boot_a.img"
d = open(p,'rb').read()
def ctx(off, n=110):
    print(hex(off), repr(d[off-16:off+n]))
print("--- string contexts ---")
for off in [0x697e40, 0x698040, 0x699050, 0x699f10, 0x59fa18, 0x59fb80, 0x6b1ab0, 0x6be150]:
    ctx(off)
print("--- FDT magic occurrences ---")
idx=[]; s=0
while True:
    i=d.find(b'\xd0\x0d\xfe\xed', s)
    if i<0: break
    idx.append(hex(i)); s=i+1
    if len(idx)>=20: break
print(idx)
print("--- cpio magic ---")
print("cpio_newc", [hex(i) for i in [d.find(b'070701')] if i>=0])
print("xz all", end=' ')
idx=[]; s=0
while True:
    i=d.find(b'\xfd7zXZ\x00', s)
    if i<0: break
    idx.append(hex(i)); s=i+1
print(idx)
