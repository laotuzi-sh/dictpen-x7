import os
import subprocess
import time

ADB = (
    r"<HOME>\AppData\Local\Microsoft\WinGet\Packages"
    r"\Google.PlatformTools_Microsoft.Winget.Source_8wekyb3d8bbwe\platform-tools\adb.exe"
)
DIR = r"<HOME>/WorkBuddy/2026-11-13-20-44-09/dictpen_analysis"
LOG = os.path.join(DIR, "root_watch.log")
FLAG = os.path.join(DIR, "ROOT_AVAILABLE.txt")

DUMPS = [
    "id",
    "uname -a",
    "cat /proc/cmdline",
    "mount",
    "ls -l /dev/block/by-name",
    "df -h",
]


def sh(cmd, timeout=40):
    try:
        proc = subprocess.run(
            [ADB, "shell", cmd],
            capture_output=True,
            text=True,
            timeout=timeout,
            encoding="utf-8",
            errors="replace",
        )
        return ((proc.stdout or "") + (proc.stderr or "")).strip()
    except Exception as exc:
        return "EXC:%s" % type(exc).__name__


def log(text):
    with open(LOG, "a", encoding="utf-8") as stream:
        stream.write(text + "\n")


def main():
    if os.path.exists(FLAG):
        os.remove(FLAG)
    log("=== watcher start %s ===" % time.strftime("%Y-%m-%d %H:%M:%S"))
    deadline = time.time() + 3000
    last = None
    while time.time() < deadline:
        out = sh("id")
        stamp = time.strftime("%H:%M:%S")
        if out != last:
            log("%s | %s" % (stamp, out.replace("\n", " / ")))
            last = out
        if "uid=0" in out:
            log("=== ROOT DETECTED %s ===" % stamp)
            for cmd in DUMPS:
                log("### %s\n%s" % (cmd, sh(cmd)))
            with open(FLAG, "w", encoding="utf-8") as stream:
                stream.write("root at %s\n" % stamp)
            log("=== dump finished ===")
            return
        time.sleep(8)
    log("=== watcher timeout ===")


if __name__ == "__main__":
    main()
