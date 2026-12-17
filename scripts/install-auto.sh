#!/bin/sh
# WARP-MASQUE 2.3.5 Universal installer
# Only installs a native asset whose firmware family, CPU architecture and package manager match.
set -eu

RELEASE="v2.3.5-universal"
BASE="https://github.com/mengxianbo/WARP-MASQUE/releases/download/$RELEASE"
TMP="/tmp/warp-masque-install"
fail() { echo "错误：$*" >&2; exit 1; }

[ -r /etc/openwrt_release ] || fail "未检测到 OpenWrt release 信息。"
# shellcheck disable=SC1091
. /etc/openwrt_release

# Universal selection deliberately does not depend on the firmware brand.
# The native package manager remains the final authority on package architecture
# and dependency compatibility; never force installation.
case "$(uname -m)" in
  x86_64|amd64) ARCH="x86_64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  armv7l|armv7*) ARCH="armv7" ;;
  *) fail "暂不支持 CPU 架构：$(uname -m)。" ;;
esac

if command -v opkg >/dev/null 2>&1; then
  PM="opkg"; EXT="ipk"
elif command -v apk >/dev/null 2>&1; then
  PM="apk"; EXT="apk"
else
  fail "未检测到 opkg 或 apk 包管理器。"
fi

FILE="warp-masque-$ARCH.$EXT"

mkdir -p "$TMP"
cd "$TMP"
command -v wget >/dev/null 2>&1 || fail "缺少 wget。"
command -v sha256sum >/dev/null 2>&1 || fail "缺少 sha256sum。"

echo "架构：$ARCH"
echo "包管理器：$PM"
echo "安装资产：$FILE"
echo "版本：$RELEASE"

wget -q -O SHA256SUMS.txt "$BASE/SHA256SUMS.txt" || fail "下载校验清单失败；通用版 Release 可能尚未发布。"
wget -O "$FILE" "$BASE/$FILE" || fail "没有找到匹配的原生安装包：$FILE"
EXPECTED="$(awk -v f="$FILE" '
  {
    name=$2; sub(/^\*/, "", name)
    if (name==f || name=="dist/" f) { print $1; found=1; exit }
  }
  END { if (!found) exit 1 }
' SHA256SUMS.txt)" || fail "校验清单中不存在 $FILE。"
printf '%s  %s\n' "$EXPECTED" "$FILE" | sha256sum -c - || fail "SHA256 校验失败，拒绝安装。"

if [ "$PM" = opkg ]; then
  opkg update
  opkg install ca-bundle ip-full luci-base
  opkg install "./$FILE" || fail "opkg 拒绝该架构或依赖不匹配的安装包；未使用强制安装。"
else
  apk update
  apk add ca-bundle ip-full luci-base
  apk add --allow-untrusted "./$FILE" || fail "apk 拒绝该架构或依赖不匹配的安装包；未使用强制安装。"
fi

echo "WARP-MASQUE 2.3.5 Universal 安装完成。"
echo "入口：LuCI → 服务 → WARP MASQUE"
echo "安装不会自动注册设备；服务默认关闭。请在 LuCI 页面主动注册并手动开启服务。"
