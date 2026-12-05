import gzip, io, re
p = r"<PROJECT_ROOT>\kernel\boot_a.img"
d = open(p,'rb').read()
print("size", len(d))
magics = [(b'IKCFG_ST','IKCFG'),(b'\x1f\x8b\x08','gzip'),(b'\x04\x22\x4d\x18','lz4'),(b'\xfd7zXZ\x00','xz'),(b'\x28\xb5\x2f\xfd','zstd'),(b'ANDROID!','android_boot'),(b'RKFW','rkfw'),(b'\xd0\x0d\xfe\xed','fdt')]
for m,name in magics:
    idx=[]; s=0
    while len(idx)<6:
        i=d.find(m,s)
        if i<0: break
        idx.append(i); s=i+1
    print(name, [hex(x) for x in idx])
i=d.find(b'Linux version 5.10.160')
print("linuxver", hex(i) if i>=0 else None)
if i>=0: print(d[i:i+140])
j=d.find(b'IKCFG_ST'); k=d.find(b'IKCFG_ED', j) if j>=0 else -1
print("ikcfg", hex(j) if j>=0 else None, hex(k) if k>=0 else None)
if j>=0 and k>j:
    blob=d[j+8:k]
    open(r"<PROJECT_ROOT>\kernel\config.gz","wb").write(blob)
    try:
        cfg=gzip.decompress(blob).decode('utf-8','replace')
        open(r"<PROJECT_ROOT>\kernel\config.txt","w",encoding='utf-8').write(cfg)
        keys=['CONFIG_MODVERSIONS','CONFIG_MODULE_SIG','CONFIG_IKCONFIG','CONFIG_SCSI','CONFIG_BLK_DEV_SD','CONFIG_USB_STORAGE','CONFIG_USB_UAS','CONFIG_FAT_FS','CONFIG_VFAT_FS','CONFIG_EXFAT_FS','CONFIG_PREEMPT','CONFIG_SMP','CONFIG_MODULE_UNLOAD','CONFIG_LOCALVERSION','CONFIG_NLS_CODEPAGE_437','CONFIG_NLS_ISO8859_1']
        for line in cfg.splitlines():
            if any(line.startswith(x) for x in keys):
                print(line)
    except Exception as e:
        print("gunzip fail", e)
