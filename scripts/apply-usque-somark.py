#!/usr/bin/env python3
"""Apply the pinned WARP-MASQUE SO_MARK patch to upstream usque v1.5.0."""
from pathlib import Path
import shutil
import sys

if len(sys.argv) != 2:
    raise SystemExit("usage: apply-usque-somark.py <usque-v1.5.0-source-dir>")

root = Path(sys.argv[1]).resolve()
masque = root / "api" / "masque.go"
source = masque.read_text(encoding="utf-8")
old = """\tvar udpConn *net.UDPConn
\tvar err error
\tif endpoint.IP.To4() == nil {
\t\tudpConn, err = net.ListenUDP("udp", &net.UDPAddr{
\t\t\tIP:   net.IPv6zero,
\t\t\tPort: 0,
\t\t})
\t} else {
\t\tudpConn, err = net.ListenUDP("udp", &net.UDPAddr{
\t\t\tIP:   net.IPv4zero,
\t\t\tPort: 0,
\t\t})
\t}
\tif err != nil {
\t\treturn udpConn, nil, nil, nil, err
\t}
"""
new = """\t// Create and verify the outer QUIC UDP socket with the dedicated
\t// OpenRung-compatible mark before QUIC can emit any network packet.
\tudpConn, err := listenMarkedUDP(ctx, endpoint)
\tif err != nil {
\t\treturn nil, nil, nil, nil, err
\t}
"""
if source.count(old) != 1:
    raise SystemExit(
        "refusing to patch: expected exactly one upstream v1.5.0 UDP socket block; "
        f"found {source.count(old)}"
    )
masque.write_text(source.replace(old, new, 1), encoding="utf-8")

for relative in ("api/socket_mark_linux.go", "api/socket_mark_linux_test.go"):
    src = Path(__file__).resolve().parents[1] / "patches" / "usque-v1.5.0" / relative
    dst = root / relative
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(src, dst)

print("Applied pinned usque v1.5.0 SO_MARK patch and real-socket integration test.")
