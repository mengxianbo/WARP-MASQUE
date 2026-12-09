# OpenWrt package

This directory contains the OpenWrt service integration and package-related
files used by the GitHub Actions build.

- The build workflow fetches and compiles the upstream \`usque\` v1.5.0 Go client.
- The only local proxy is SOCKS5 at \`127.0.0.1:32500\`; the address and port are fixed.
- HTTP CONNECT is not built or started.
- No TUN device is created and no default route is changed.
- PassWall configuration is never read or modified; marked outer sockets use
  SO_MARK \`0x4f52\` and the dedicated PassWall bypass guard.
- IPv4 and IPv6 outer UDP, DNS, and policy-route paths are verified by tests.
- The init service does **not** register a WARP device. Registration must first
  be explicitly initiated by the user from LuCI using the consent button.
- Device credentials are stored in \`/etc/warp-masque/config.json\`; protect
  this file and never commit it.

The LuCI page provides a runtime service toggle, a separate boot-start toggle,
a fixed SOCKS5 endpoint, and primary/backup bootstrap DNS fields. The WAN
egress interface is detected from kernel route lookups; no manual WAN-mode
selection is required.

After registration, enable the service:

\`\`\`sh
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque enable
/etc/init.d/warp-masque start
\`\`\`

The repository's own integration code and scripts are licensed under
GNU GPL-3.0-only; see the root \`LICENSE\`. The separately built upstream
\`usque\` executable remains under its MIT license; see
\`THIRD_PARTY_NOTICES.md\`.
