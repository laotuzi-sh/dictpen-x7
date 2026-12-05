"""Verify a DictPen OTA image against its metadata (segment MD5 + whole MD5/SHA256).

Usage:
    python verify_segments.py                       # round-2 defaults
    python verify_segments.py --meta ota_diagnostic.json --image fw_full_4.8.6_diag_no_write.img

Note: in the vendor metadata, `segmentMd5` is a JSON *string* holding a serialized
array, not a native array. This script handles both forms.
"""

import argparse
import hashlib
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
CHUNK = 8 * 1024 * 1024


def load_segments(meta):
    version = meta["data"]["version"]
    raw = version["segmentMd5"]
    if isinstance(raw, str):
        raw = json.loads(raw)
    if not isinstance(raw, list):
        raise TypeError("segmentMd5 is neither list nor JSON string")
    return version, raw


def md5_region(stream, start, end):
    stream.seek(start)
    digest = hashlib.md5()
    remaining = end - start
    while remaining:
        data = stream.read(min(CHUNK, remaining))
        if not data:
            raise RuntimeError("unexpected EOF at %d" % stream.tell())
        digest.update(data)
        remaining -= len(data)
    return digest


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--meta", default=os.path.join(HERE, "ota_diag2.json"))
    parser.add_argument("--image", default=os.path.join(HERE, "fw_4.8.6_diag2.img"))
    args = parser.parse_args()

    with open(args.meta, "r", encoding="utf-8") as stream:
        meta = json.load(stream)
    version, segments = load_segments(meta)

    size = os.path.getsize(args.image)
    print("metadata   : %s" % os.path.basename(args.meta))
    print("image      : %s" % os.path.basename(args.image))
    print("fileSize   : meta=%s actual=%d match=%s" % (version.get("fileSize"), size, version.get("fileSize") == size))
    print("segments   : %d" % len(segments))
    print()

    all_ok = True
    previous_end = 0
    with open(args.image, "rb") as stream:
        for item in segments:
            start, end = item["startpos"], item["endpos"]
            if start != previous_end:
                print("  !! gap/overlap at %d (expected %d)" % (start, previous_end))
                all_ok = False
            digest = md5_region(stream, start, end)
            calc = digest.hexdigest()
            ok = calc == item["md5"]
            all_ok = all_ok and ok
            print("seg %2d  [%11d, %11d)  len=%9d  %s" % (item["num"], start, end, end - start, "OK" if ok else "MISMATCH"))
            if not ok:
                print("        meta=%s\n        calc=%s" % (item["md5"], calc))
            previous_end = end

    print()
    print("coverage   : last end=%d, image size=%d, complete=%s" % (previous_end, size, previous_end == size))

    whole_md5 = hashlib.md5()
    whole_sha = hashlib.sha256()
    with open(args.image, "rb") as stream:
        while True:
            data = stream.read(CHUNK)
            if not data:
                break
            whole_md5.update(data)
            whole_sha.update(data)
    md5_ok = whole_md5.hexdigest() == version.get("md5sum")
    sha_ok = whole_sha.hexdigest() == version.get("sha")
    print("md5sum     : meta=%s" % version.get("md5sum"))
    print("             calc=%s  %s" % (whole_md5.hexdigest(), "OK" if md5_ok else "MISMATCH"))
    print("sha256     : meta=%s" % version.get("sha"))
    print("             calc=%s  %s" % (whole_sha.hexdigest(), "OK" if sha_ok else "MISMATCH"))
    print()
    print("RESULT     : %s" % ("ALL OK" if (all_ok and md5_ok and sha_ok and previous_end == size) else "FAILED"))


if __name__ == "__main__":
    main()
