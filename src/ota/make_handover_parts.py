"""Build the DictPen X7 handover package as several zips, each < 500 MB.

Layout (all under Downloads):
  DictPen_X7_handover_p1_docs_code_<date>.zip   docs, scripts, metadata, small images, logs
  DictPen_X7_handover_p2_img_part1_<date>.zip   fw_full_4.8.6_diag_no_write.img.part1
  DictPen_X7_handover_p3_img_part2_<date>.zip   fw_full_4.8.6_diag_no_write.img.part2
  DictPen_X7_handover_p4_round2_<date>.zip      fw_4.8.6_diag2.img

The round-1 image is 951,820,874 bytes and only compresses to ~0.88x, so it cannot
live inside a single 500 MB archive. It is therefore sliced into two halves, each
stored uncompressed in its own zip. P1 carries a .bat that concatenates them back.
"""

import os
import time
import zipfile

SRC = r"<HOME>/WorkBuddy/2026-11-13-20-44-09/dictpen_analysis"
DOWNLOADS = r"<HOME>/Downloads"
STAMP = time.strftime("%Y%m%d")
PREFIX = "DictPen_X7_handover_p"

BIG_IMAGE = "fw_full_4.8.6_diag_no_write.img"
BIG_SIZE = 951820874
BIG_MD5 = "f6bc698681ca11f559111a031db8d37d"
ROUND2_IMAGE = "fw_4.8.6_diag2.img"
PART1 = BIG_IMAGE + ".part1"
PART2 = BIG_IMAGE + ".part2"

OLD_ARCHIVES = ["DictPen_X7_handover_20261115_1548.zip"]

LIMIT = 500 * 1000 * 1000
CHUNK = 8 * 1024 * 1024
SKIP_DIRS = {"__pycache__"}
SKIP_EXT = {".pyc", ".pyo"}

MANIFEST_NAME = "分卷说明.md"
MERGE_BAT = "合并镜像.bat"


def fmt(n):
    return "%.2f MB" % (n / 1048576.0)


def write_helpers(src_dir):
    bat_lines = [
        "@echo off",
        "rem Rebuild the round-1 diagnostic image from its two parts.",
        "rem 1) Extract p1, p2 and p3 into the SAME folder.",
        "rem 2) Double-click this file.",
        "setlocal",
        'cd /d "%~dp0"',
        'copy /b "%s"+"%s" "%s"' % (PART1, PART2, BIG_IMAGE),
        "echo.",
        "echo Rebuilt: %s" % BIG_IMAGE,
        'certutil -hashfile "%s" MD5' % BIG_IMAGE,
        "echo Expected MD5: %s" % BIG_MD5,
        "pause",
    ]
    with open(os.path.join(src_dir, MERGE_BAT), "w", encoding="ascii", newline="\r\n") as stream:
        stream.write("\r\n".join(bat_lines) + "\r\n")

    note = """# 分卷说明（4 个压缩包）

本轮打包按「单个压缩包不超过 500 MB」拆分。**每个包都能单独打开**，不是连续分卷。

| 包 | 内容 | 大小 |
|---|---|---|
| `p1_docs_code` | 交接说明.md、全部分析/构建/服务脚本、OTA 元数据、小型镜像（install.img / boot_a / uboot_a / bootloader / system_a_head）、install_files/、运行日志 | 约 28 MB |
| `p2_img_part1` | round-1 诊断镜像的**前半段**：`{p1}` | 约 454 MiB |
| `p3_img_part2` | round-1 诊断镜像的**后半段**：`{p2}` | 约 454 MiB |
| `p4_round2` | round-2 诊断镜像：`{r2}`（完整，无需合并） | 约 226 MiB |

## round-1 镜像（951,820,874 字节）如何还原

它是本次实验最重要的产物，但压缩率只有约 0.88，塞不进 500 MB 的包，因此按字节一分为二。

1. 把 **p1、p2、p3** 都解压到**同一个文件夹**（会得到 `{p1}`、`{p2}`，以及 p1 里的 `{bat}`）
2. 双击 `{bat}`（或在该目录执行 `copy /b "{p1}"+"{p2}" "{img}"`）
3. 用 `certutil -hashfile "{img}" MD5` 校验，应为：

```
{md5}
```

> 不合并也能干活：`p4_round2` 里的 round-2 镜像完整可用，直接跑 `run_ota2.py` 即可继续实验。
> round-1 镜像只在需要复现第一轮结果或做差异比对时才需要还原。
"""
    text = note.format(
        p1=PART1,
        p2=PART2,
        r2=ROUND2_IMAGE,
        bat=MERGE_BAT,
        img=BIG_IMAGE,
        md5=BIG_MD5,
    )
    with open(os.path.join(src_dir, MANIFEST_NAME), "w", encoding="utf-8") as stream:
        stream.write(text)


def collect_small():
    items = []
    for root, dirs, names in os.walk(SRC):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for name in sorted(names):
            if os.path.splitext(name)[1].lower() in SKIP_EXT:
                continue
            path = os.path.join(root, name)
            rel = os.path.relpath(path, SRC).replace("\\", "/")
            if rel in (BIG_IMAGE, ROUND2_IMAGE):
                continue
            items.append((path, rel, os.path.getsize(path)))
    return items


def write_slice(zf, arcname, src, start, length):
    with zf.open(arcname, "w", force_zip64=True) as dst:
        with open(src, "rb") as stream:
            stream.seek(start)
            remaining = length
            while remaining:
                data = stream.read(min(CHUNK, remaining))
                if not data:
                    raise RuntimeError("unexpected EOF while slicing")
                dst.write(data)
                remaining -= len(data)


def verify(path):
    size = os.path.getsize(path)
    with zipfile.ZipFile(path) as zf:
        entries = len(zf.infolist())
        total = sum(i.file_size for i in zf.infolist())
        bad = zf.testzip()
    ok = bad is None and size < LIMIT
    print("  %-44s %10s  entries=%2d  raw=%9s  crc=%s  <500MB=%s"
          % (os.path.basename(path), fmt(size), entries, fmt(total),
             "OK" if bad is None else "BAD:" + str(bad), "YES" if size < LIMIT else "NO"))
    return ok


def main():
    for name in OLD_ARCHIVES:
        old = os.path.join(DOWNLOADS, name)
        if os.path.exists(old):
            old_size = os.path.getsize(old)
            os.remove(old)
            print("removed old archive: %s (%s)" % (name, fmt(old_size)))

    big = os.path.join(SRC, BIG_IMAGE)
    round2 = os.path.join(SRC, ROUND2_IMAGE)
    if os.path.getsize(big) != BIG_SIZE:
        raise RuntimeError("unexpected size of %s" % BIG_IMAGE)

    write_helpers(SRC)
    small = collect_small()
    print("p1 payload : %d files, %s" % (len(small), fmt(sum(x[2] for x in small))))

    half = BIG_SIZE // 2
    slices = [(PART1, 0, half), (PART2, half, BIG_SIZE - half)]

    p1 = os.path.join(DOWNLOADS, PREFIX + "1_docs_code_%s.zip" % STAMP)
    with zipfile.ZipFile(p1, "w", allowZip64=True) as zf:
        for path, rel, _ in small:
            zf.write(path, "DictPen_X7_handover/" + rel, compress_type=zipfile.ZIP_DEFLATED, compresslevel=6)
    print("[1/4] %s" % os.path.basename(p1))

    targets = []
    for idx, (arcname, start, length) in enumerate(slices, start=2):
        dest = os.path.join(DOWNLOADS, PREFIX + "%d_%s_%s.zip"
                            % (idx, "img_part1" if idx == 2 else "img_part2", STAMP))
        with zipfile.ZipFile(dest, "w", allowZip64=True) as zf:
            write_slice(zf, "DictPen_X7_handover/" + arcname, big, start, length)
        targets.append(dest)
        print("[%d/4] %s  (slice %d..%d)" % (idx, os.path.basename(dest), start, start + length - 1))

    p4 = os.path.join(DOWNLOADS, PREFIX + "4_round2_%s.zip" % STAMP)
    with zipfile.ZipFile(p4, "w", allowZip64=True) as zf:
        write_slice(zf, "DictPen_X7_handover/" + ROUND2_IMAGE, round2, 0, os.path.getsize(round2))
    print("[4/4] %s" % os.path.basename(p4))

    print()
    print("=== verify (CRC of every entry + size limit) ===")
    ok = True
    for path in [p1] + targets + [p4]:
        ok = verify(path) and ok
    print()
    print("RESULT: %s" % ("OK - 4 archives, all valid and each under 500 MB" if ok else "PROBLEM FOUND"))


if __name__ == "__main__":
    main()
