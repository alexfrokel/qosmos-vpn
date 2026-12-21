"""Run on a connected Mac with python3 -I -B MacVPN/tests/check_split.py /path/to/sing-box."""
import ipaddress
import json
import select
import socket
import struct
import subprocess
import sys
import tempfile
import time
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[1]
LOOPBACK = "127.0.0.1"
SHARED = "93.184.216.34"
IDN = "поддомен.пример.рф".encode("idna").decode()


def local_port(sock):
    sock.bind((LOOPBACK, 0))
    return sock.getsockname()[1]


def check_routes(engine, path, mode, direct, vpn):
    config = json.loads(path.read_text())
    # The listeners only record the selected exit, then close without a SOCKS handshake.
    config["log"] = {"level": "fatal"}
    # Replace both exits with loopback listeners. No packet can reach the test IPs.
    for i, outbound in enumerate(config["outbounds"]):
        tag = outbound["tag"]
        target = {"vps": vpn, "qosmos-direct": direct}[tag]
        config["outbounds"][i] = dict(type="socks", tag=tag, server=LOOPBACK, server_port=target.getsockname()[1])
    hosts = {"test.ru": SHARED, IDN: SHARED, "test.ru.example": SHARED, "private.ru": "10.0.0.1"}
    for i, server in enumerate(config["dns"]["servers"]):
        if server["type"] != "fakeip":
            config["dns"]["servers"][i] = dict(type="hosts", tag=server["tag"], predefined=hosts)
    if "experimental" in config:
        config["experimental"]["cache_file"]["path"] = str(path.with_suffix(".db"))
    with socket.socket() as tcp, socket.socket(type=socket.SOCK_DGRAM) as udp:
        proxy, dns = local_port(tcp), local_port(udp)
    config["inbounds"] = [
        dict(type="socks", listen=LOOPBACK, listen_port=proxy),
        dict(type="direct", listen=LOOPBACK, listen_port=dns, network="udp", override_port=53),
    ]
    path.write_text(json.dumps(config))

    def lookup(host):
        return subprocess.check_output(["/usr/bin/dig", "@127.0.0.1", "-p", str(dns), "+short",
                                        "+timeout=1", "+tries=1", host, "A"], text=True).strip()

    def route(address, expected, port=443, host=None):
        with socket.create_connection((LOOPBACK, proxy), timeout=3) as client:
            client.sendall(b"\x05\x01\x00")
            assert client.recv(2, socket.MSG_WAITALL) == b"\x05\x00"
            client.sendall(b"\x05\x01\x00\x01" + socket.inet_aton(address) + struct.pack("!H", port))
            if host:
                time.sleep(0.05)
                client.sendall(f"GET / HTTP/1.1\r\nHost: {host}\r\n\r\n".encode())
            ready = select.select([direct, vpn], [], [], 3)[0]
            assert ready == [expected], (mode, address, port, host,
                                         "expected direct" if expected == direct else "expected VPN")
            expected.accept()[0].close()

    with subprocess.Popen([engine, "run", "-c", path]) as process:
        try:
            for _ in range(50):
                try:
                    with socket.create_connection((LOOPBACK, proxy), timeout=0.1):
                        break
                except OSError:
                    time.sleep(0.05)
            else:
                raise RuntimeError("Test proxy did not start")
            if mode == "manual":
                assert lookup("test.ru") == SHARED
                route(SHARED, vpn, 80, "test.ru")
            elif mode == "only":
                route(lookup("test.ru"), vpn)
                route(lookup("test.ru.example"), direct)
            else:
                for name in ["test.ru", IDN]:
                    address = lookup(name)
                    assert ipaddress.ip_address(address) in ipaddress.ip_network("198.18.128.0/17")
                    route(address, direct)  # no Host or TLS SNI
                    route(address, vpn, 8443)
                    route(SHARED, direct, 80, name)
                route(lookup("private.ru"), vpn)
                assert lookup("test.ru.example") == SHARED
                route(SHARED, vpn, 80, "test.ru.example")
                route(SHARED, vpn)
            if mode in ("mixed", "manual"):
                route(lookup("manual.example"), direct, 80, "manual.example")
            print(mode, "OK")
        finally:
            process.terminate()


if __name__ == "__main__":
    engine = Path(sys.argv[1]).resolve()
    with tempfile.TemporaryDirectory() as temp, socket.socket() as direct, socket.socket() as vpn:
        for sock in [direct, vpn]:
            local_port(sock)
            sock.listen()
        runner = Path(temp) / "generate"
        subprocess.run(["xcrun", "swiftc", SOURCE / "SplitTunnel.swift", SOURCE / "tests/main.swift",
                        "-o", runner], check=True, cwd=temp)
        subprocess.run([runner, SOURCE], check=True, cwd=temp)
        for mode in ["automatic", "mixed", "manual", "only"]:
            path = Path(temp) / (mode + ".json")
            subprocess.run([engine, "check", "-c", path], check=True)
            check_routes(engine, path, mode, direct, vpn)
