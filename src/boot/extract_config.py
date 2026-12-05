import re, gzip, zlib
p = r"<PROJECT_ROOT>\boot\boot_a.img"
d = open(p, "rb").read()
start = d.find(b"IKCFG_ST")
end = d.find(b"IKCFG_ED")
print("IKCFG_ST at", hex(start) if start >= 0 else start, "IKCFG_ED at", hex(end) if end >= 0 else end)
if start >= 0 and end > start:
    blob = d[start + 8:end]
    print("blob len", len(blob))
    try:
        cfg = gzip.decompress(blob)
        out = r"<PROJECT_ROOT>\boot\running_config.txt"
        open(out, "wb").write(cfg)
        print("decompressed", len(cfg), "->", out)
        txt = cfg.decode("utf-8", "replace")
        for k in ["CONFIG_SECURITY=", "CONFIG_SECURITY_SELINUX", "CONFIG_FS_POSIX_ACL", "CONFIG_QUOTA", "CONFIG_IMA", "CONFIG_IKCONFIG", "CONFIG_TRACING", "CONFIG_DEBUG_MUTEXES", "CONFIG_DEBUG_LIST", "CONFIG_FORTIFY_SOURCE", "CONFIG_HARDENED_USERCOPY", "CONFIG_ROCKCHIP_OPP", "CONFIG_ROCKCHIP_IPA", "CONFIG_ANDROID_BINDERFS", "CONFIG_FSNOTIFY", "CONFIG_EPOLL", "CONFIG_COMPAT"]:
            hits = [l for l in txt.splitlines() if l.startswith(k)]
            print(k, hits[:3])
    except Exception as e:
        print("decompress failed:", e)
