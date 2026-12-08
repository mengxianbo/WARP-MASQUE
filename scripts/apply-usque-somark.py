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

# Re-check the route while each QUIC tunnel is alive. A WAN change closes the
# UDP socket so upstream MaintainTunnel reconnects using the newly detected WAN.
masque_source = masque.read_text(encoding="utf-8")
monitor_anchor = "\\treturn udpConn, tr, ipConn, rsp, nil\\n"
if masque_source.count(monitor_anchor) != 1:
    raise SystemExit("refusing to patch: expected exactly one successful ConnectTunnel return")
masque.write_text(masque_source.replace(monitor_anchor, "\\tgo monitorMarkedEgress(ctx, endpoint, udpConn)\\n" + monitor_anchor, 1), encoding="utf-8")

# Cloudflare registration and key enrollment are outer TCP requests. Replace
# both default-client calls with a dedicated marked TCP + bootstrap-DNS client.
cloudflare = root / "api" / "cloudflare.go"
cf_source = cloudflare.read_text(encoding="utf-8")
expected = 2
if cf_source.count("resp, err := http.DefaultClient.Do(req)") != expected:
    raise SystemExit(
        "refusing to patch: expected exactly two Cloudflare API default-client calls; "
        f"found {cf_source.count('resp, err := http.DefaultClient.Do(req)')}"
    )
replacement = """client, err := newMarkedHTTPClient()
	if err != nil {
		return models.AccountData{}, fmt.Errorf("create marked Cloudflare API transport: %w", err)
	}
	resp, err := client.Do(req)"""
cf_source = cf_source.replace("resp, err := http.DefaultClient.Do(req)", replacement, 1)
replacement_enroll = """client, err := newMarkedHTTPClient()
	if err != nil {
		return models.AccountData{}, nil, fmt.Errorf("create marked Cloudflare API transport: %w", err)
	}
	resp, err := client.Do(req)"""
cf_source = cf_source.replace("resp, err := http.DefaultClient.Do(req)", replacement_enroll, 1)
cloudflare.write_text(cf_source, encoding="utf-8")

for relative in ("api/socket_mark_linux.go", "api/socket_mark_linux_test.go"):
    src = Path(__file__).resolve().parents[1] / "patches" / "usque-v1.5.0" / relative
    dst = root / relative
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(src, dst)

# Normalize injected Go sources before the pinned upstream build.
import subprocess
subprocess.run(["gofmt", "-w", str(root / "api" / "socket_mark_linux.go"), str(root / "api" / "socket_mark_linux_test.go")], check=True)

print("Applied pinned usque v1.5.0 socket-mark, direct-WAN route verification and integration tests.")
