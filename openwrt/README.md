# OpenWrt native package integration

This directory contains the native package integration used by the WARP-MASQUE 2.3.4 Universal build workflows.

- Build each `usque` executable for the selected CPU architecture (amd64, arm64, ARMv7).
- Use the firmware's own SDK/buildroot and package manager; do not hard-code `PKGARCH`.
- IPK/opkg and APK v3/apk-tools are separate native package formats.
- The fixed local proxy is SOCKS5 at `127.0.0.1:32500`; HTTP CONNECT is not built or started.
- No TUN device is created and no default route is changed.
- PassWall configuration is not read or modified; marked outer sockets use SO_MARK `0x4f52` and the dedicated PassWall bypass guard.
- IPv4 and IPv6 outer UDP, DNS, and policy-route paths are covered by automated tests.
- The init service does not register a WARP device. Registration must first be explicitly initiated by the user from LuCI.
- Device credentials are stored in `/etc/warp-masque/config.json`; protect this file and never commit it.

The package installs the service init script, management CLI, PassWall guard, runner, LuCI controller and LuCI CBI page. The service remains disabled after installation until the user enables it in LuCI.

The universal installer detects firmware family, CPU architecture and package manager, downloads the matching native asset, verifies SHA256, installs dependencies and installs the package. If the target architecture or package manager does not match, it stops without force-installing.

See the root `README.md`, `INSTALL.md`, `ARM-COMPATIBILITY.md` and `FIRMWARE-COMPATIBILITY.md` for the synchronized installation, upgrade, uninstall and compatibility instructions.

The repository integration is GPL-3.0-only. The separately built upstream `usque` executable remains under its MIT license; see `THIRD_PARTY_NOTICES.md`.
