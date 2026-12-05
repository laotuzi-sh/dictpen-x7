import hashlib
import json
import os
import struct
import time
import zipfile

from inspect_ext4 import Ext4


ZIP_PATH = r"<HOME>\Downloads\DictPen_X7_work_20261113.zip"
OUT_DIR = r"<HOME>\WorkBuddy\2026-11-13-20-44-09\dictpen_analysis"
OUTPUT = os.path.join(OUT_DIR, "fw_full_4.8.6_diag_no_write.img")
INSTALL_OUTPUT = os.path.join(OUT_DIR, "install_diagnostic.img")
METADATA_OUTPUT = os.path.join(OUT_DIR, "ota_diagnostic.json")
IMAGE_NAME = "fw_full_4.8.6.img"
IMAGE_SIZE = 951820874
RKAF_BASE = 363046
CRC_OFFSET = IMAGE_SIZE - 36
INSTALL_OFFSET = 733734
INSTALL_SIZE = 6291456
CHUNK = 8 * 1024 * 1024


def make_crc_table():
    table = []
    for i in range(256):
        value = i << 24
        for _ in range(8):
            value = ((value << 1) ^ 0x04C10DB7) & 0xFFFFFFFF if value & 0x80000000 else (value << 1) & 0xFFFFFFFF
        table.append(value)
    return table


CRC_TABLE = make_crc_table()


def rk_crc32(crc, data):
    table = CRC_TABLE
    for value in data:
        crc = ((crc << 8) & 0xFFFFFFFF) ^ table[((crc >> 24) ^ value) & 0xFF]
    return crc


def crc_file_region(path, start, end):
    crc = 0
    with open(path, "rb") as stream:
        stream.seek(start)
        remaining = end - start
        while remaining:
            data = stream.read(min(CHUNK, remaining))
            if not data:
                raise RuntimeError("Unexpected EOF while calculating CRC")
            remaining -= len(data)
            crc = rk_crc32(crc, data)
    return crc


def extract_and_check_original_crc():
    crc = 0
    position = 0
    started = time.time()
    with zipfile.ZipFile(ZIP_PATH) as archive, archive.open("./" + IMAGE_NAME) as source, open(OUTPUT, "wb") as target:
        remaining = IMAGE_SIZE
        while remaining:
            data = source.read(min(CHUNK, remaining))
            if not data:
                raise RuntimeError("Unexpected EOF in ZIP member")
            remaining -= len(data)
            target.write(data)
            begin = position
            end = position + len(data)
            left = max(begin, RKAF_BASE)
            right = min(end, CRC_OFFSET)
            if right > left:
                crc = rk_crc32(crc, data[left - begin:right - begin])
            position = end
    with open(OUTPUT, "rb") as stream:
        stream.seek(CRC_OFFSET)
        embedded = struct.unpack("<I", stream.read(4))[0]
    print("original_rkcrc=%08x embedded_crc=%08x match=%s" % (crc, embedded, crc == embedded), flush=True)
    print("extract_seconds=%.2f" % (time.time() - started), flush=True)
    return crc == embedded


def patch_install_script():
    fs = Ext4(INSTALL_SOURCE)
    inode = fs.find("/ydupdate_ab_ota.sh")
    if inode["size"] != 235:
        raise RuntimeError("Unexpected installer script size: %d" % inode["size"])
    original = fs.read(inode)
    if b"ydupdate_ab_ota" not in original:
        raise RuntimeError("Unexpected installer script content")
    payload = (
        b"#!/bin/sh\n"
        b"# Diagnostic only: do not invoke the OTA installer or write partitions.\n"
        b"touch /tmp/.adb_auth_verified\n"
        b"sleep 1800\n"
        b"exit 1\n"
    )
    remaining = inode["size"] - len(payload)
    if remaining < 2:
        raise RuntimeError("Diagnostic payload does not fit")
    payload += b"#" + b"D" * (remaining - 2) + b"\n"
    blocks = fs.block_map(inode)
    if sorted(blocks) != [0]:
        raise RuntimeError("Installer script unexpectedly spans multiple blocks")
    physical = blocks[0]
    patched = bytearray(fs.data)
    begin = physical * fs.block_size
    patched[begin:begin + inode["size"]] = payload
    with open(INSTALL_OUTPUT, "wb") as stream:
        stream.write(patched)
    with open(OUTPUT, "r+b") as stream:
        stream.seek(INSTALL_OFFSET)
        stream.write(patched)
    print("installer_script_patched offset=%d size=%d" % (INSTALL_OFFSET, len(patched)), flush=True)
    print("diagnostic_script:\n" + payload.decode("ascii"), flush=True)


def update_crc():
    crc = crc_file_region(OUTPUT, RKAF_BASE, CRC_OFFSET)
    with open(OUTPUT, "r+b") as stream:
        stream.seek(CRC_OFFSET)
        stream.write(struct.pack("<I", crc))
    print("patched_rkcrc=%08x" % crc, flush=True)


def hashes_and_metadata():
    with zipfile.ZipFile(ZIP_PATH) as archive:
        metadata = json.loads(archive.read("./ota_full_480.json").decode("utf-8"))
    segments = json.loads(metadata["data"]["version"]["segmentMd5"])
    whole_md5 = hashlib.md5()
    whole_sha256 = hashlib.sha256()
    with open(OUTPUT, "rb") as stream:
        for segment in segments:
            start = segment["startpos"]
            end = segment["endpos"]
            if stream.tell() != start:
                stream.seek(start)
            digest = hashlib.md5()
            remaining = end - start
            while remaining:
                data = stream.read(min(CHUNK, remaining))
                if not data:
                    raise RuntimeError("Unexpected EOF while hashing")
                remaining -= len(data)
                digest.update(data)
                whole_md5.update(data)
                whole_sha256.update(data)
            segment["md5"] = digest.hexdigest()
        if stream.tell() != IMAGE_SIZE:
            raise RuntimeError("OTA segments do not cover the complete image")
    version = metadata["data"]["version"]
    filename = os.path.basename(OUTPUT)
    url = "http://192.168.137.1:14514/" + filename
    version["segmentMd5"] = json.dumps(segments, separators=(",", ":"))
    version["md5sum"] = whole_md5.hexdigest()
    version["sha"] = whole_sha256.hexdigest()
    version["fileSize"] = IMAGE_SIZE
    version["versionName"] = "99.99.91"
    version["bakUrl"] = url
    version["deltaUrl"] = url
    metadata["data"]["releaseNotes"]["version"] = "99.99.91"
    with open(METADATA_OUTPUT, "w", encoding="utf-8") as stream:
        json.dump(metadata, stream, ensure_ascii=False, indent=2)
    print("full_md5=%s" % whole_md5.hexdigest(), flush=True)
    print("full_sha256=%s" % whole_sha256.hexdigest(), flush=True)
    print("metadata=%s" % METADATA_OUTPUT, flush=True)


if __name__ == "__main__":
    INSTALL_SOURCE = os.path.join(OUT_DIR, "install.img")
    crc_was_valid = extract_and_check_original_crc()
    patch_install_script()
    if crc_was_valid:
        update_crc()
    else:
        print("Original CRC was not a standard RKAF CRC; leaving the vendor trailer unchanged.", flush=True)
    hashes_and_metadata()
    print("output=%s size=%d" % (OUTPUT, os.path.getsize(OUTPUT)), flush=True)
