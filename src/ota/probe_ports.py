import socket
import subprocess
import time

ADB = (
    r"<HOME>\AppData\Local\Microsoft\WinGet\Packages"
    r"\Google.PlatformTools_Microsoft.Winget.Source_8wekyb3d8bbwe\platform-tools\adb.exe"
)

PORTS = [22, 23, 80, 443, 5555, 7681, 8000, 8080, 8443, 8888, 9000, 9090, 14514, 5037]


def probe(device_port, local_port):
    subprocess.run(
        [ADB, "forward", "tcp:%d" % local_port, "tcp:%d" % device_port],
        capture_output=True,
        text=True,
    )
    result = {"port": device_port, "state": "closed", "banner": b""}
    sock = socket.socket()
    sock.settimeout(2.5)
    try:
        sock.connect(("127.0.0.1", local_port))
        if device_port in (80, 8000, 8080, 8888, 9000, 9090, 14514, 443, 8443):
            sock.sendall(b"GET / HTTP/1.0\r\nHost: 127.0.0.1\r\n\r\n")
        try:
            data = sock.recv(256)
        except socket.timeout:
            data = b""
        if data:
            result["state"] = "OPEN"
            result["banner"] = data
        else:
            result["state"] = "silent"
    except ConnectionResetError:
        result["state"] = "reset"
    except Exception as exc:
        result["state"] = "error:%s" % type(exc).__name__
    finally:
        sock.close()
        subprocess.run(
            [ADB, "forward", "--remove", "tcp:%d" % local_port],
            capture_output=True,
            text=True,
        )
    return result


def main():
    subprocess.run([ADB, "start-server"], capture_output=True, text=True)
    base = 26000
    for i, port in enumerate(PORTS):
        res = probe(port, base + i)
        banner = res["banner"]
        printable = "".join(chr(b) if 32 <= b < 127 else "." for b in banner)
        print("%-6d %-12s %s" % (res["port"], res["state"], printable))
        time.sleep(0.1)


if __name__ == "__main__":
    main()
