#!/bin/sh
# WARP-MASQUE v2.3.4 official installer
# Source of truth: https://github.com/mengxianbo/WARP-MASQUE
set -eu

RELEASE="v2.3.4"
BASE="https://github.com/mengxianbo/WARP-MASQUE/releases/download/${RELEASE}"
FILE="warp-masque_2.3.4-1_x86_64.ipk"
TMP="/tmp/warp-masque-install"
mkdir -p "$TMP"
fail() { echo "错误：$*" >&2; exit 1; }

[ -r /etc/openwrt_release ] || fail "未检测到 OpenWrt 固件。"
. /etc/openwrt_release
[ "${DISTRIB_RELEASE:-}" = "24.10.8" ] || fail "仅支持 OpenWrt 24.10.8；当前为 ${DISTRIB_RELEASE:-unknown}。"
case "${DISTRIB_TARGET:-}" in x86/64|x86_64) ;; *) fail "仅支持 x86/64 target；当前为 ${DISTRIB_TARGET:-unknown}。" ;; esac
[ "$(uname -m 2>/dev/null || true)" = "x86_64" ] || fail "仅支持 x86_64 CPU。"
command -v opkg >/dev/null 2>&1 || fail "未找到 opkg；本版本为 IPK 包，不适用于 APK 固件。"
command -v wget >/dev/null 2>&1 || fail "缺少 wget。"
command -v sha256sum >/dev/null 2>&1 || fail "缺少 sha256sum，拒绝跳过校验。"

cd "$TMP"
wget -O SHA256SUMS.txt "$BASE/SHA256SUMS.txt" || fail "下载正式版校验清单失败。"
wget -O "$FILE" "$BASE/$FILE" || fail "下载正式版 IPK 失败。"
EXPECTED="$(awk -v f="$FILE" '
  {
    matched = (index($0, f) > 0 || NF == 1)
    if (matched) {
      for (i = 1; i <= NF; i++) {
        token = $i
        gsub(/^[*()]+|[,:=]+$/, "", token)
        if (length(token) == 64 && token !~ /[^0-9a-fA-F]/) {
          print tolower(token)
          found = 1
          exit
        }
      }
    }
  }
  END { if (!found) exit 1 }
' SHA256SUMS.txt)" || fail "校验清单中没有该 IPK 的有效 SHA256 值。"
printf '%s  %s\n' "$EXPECTED" "$FILE" | sha256sum -c - || fail "SHA256 校验失败，拒绝安装。"

# Some optional feeds (for example kenzo/small) may be unavailable.
# Continue after a partial index refresh; dependency installation below
# remains mandatory and will fail safely if required packages are missing.
if ! opkg update; then
  echo "警告：部分软件源更新失败，继续检查并安装必需依赖。"
fi
opkg install ca-bundle ip-full luci-base
opkg install "./$FILE"

echo "WARP-MASQUE v2.3.4 安装完成。"
echo "LuCI 入口：服务 → WARP MASQUE"
echo "安装不会自动注册设备；服务默认关闭，请在 LuCI 中勾选服务开关启动。"
