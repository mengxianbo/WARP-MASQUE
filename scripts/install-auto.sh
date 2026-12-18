#!/bin/sh
# WARP-MASQUE 3.0.1 Universal default installer
# Installs only a native asset matching firmware family, CPU architecture and package manager.
set -eu

# Default installation source: the official mengxianbo/WARP-MASQUE repository.
RELEASE="v3.0.1"
BASE="https://github.com/mengxianbo/WARP-MASQUE/releases/download/$RELEASE"
TMP="/tmp/warp-masque-install"
fail() { echo "错误：$*" >&2; exit 1; }

[ -r /etc/openwrt_release ] || fail "未检测到 OpenWrt release 信息。"
# shellcheck disable=SC1091
. /etc/openwrt_release

ID="${DISTRIB_ID:-}"
DESC="${DISTRIB_DESCRIPTION:-}"
VER="${DISTRIB_RELEASE:-}"
if [ -n "${WARP_MASQUE_FIRMWARE:-}" ]; then
  case "$WARP_MASQUE_FIRMWARE" in
    openwrt-24.10|openwrt-25.12|immortalwrt|lede|istoreos|kwrt|x-wrt)
      FIRMWARE="$WARP_MASQUE_FIRMWARE" ;;
    *) fail "无效的 WARP_MASQUE_FIRMWARE：$WARP_MASQUE_FIRMWARE" ;;
  esac
else
  case "$ID $DESC" in
    *ImmortalWrt*|*immortalwrt*) FIRMWARE="immortalwrt" ;;
    *iStoreOS*|*istoreos*) FIRMWARE="istoreos" ;;
    *X-WRT*|*XWRT*|*x-wrt*) FIRMWARE="x-wrt" ;;
    *KWRT*|*Kwrt*|*kwrt*) FIRMWARE="kwrt" ;;
    *LEDE*|*lede*) FIRMWARE="lede" ;;
    *OpenWrt*|*openwrt*)
      case "$VER" in
        24.10*) FIRMWARE="openwrt-24.10" ;;
        25.12*) FIRMWARE="openwrt-25.12" ;;
        *) fail "当前 OpenWrt 版本 $VER 没有对应的通用构建资产。" ;;
      esac
      ;;
    *) fail "无法识别固件来源：$ID / $DESC。拒绝猜测安装包。" ;;
  esac
fi

case "$(uname -m)" in
  x86_64) ARCH="x86_64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  armv7l|armv7*) ARCH="arm32" ;;
  *) fail "暂不支持 CPU 架构：$(uname -m)。" ;;
esac

if command -v opkg >/dev/null 2>&1; then
  PM="opkg"; EXT="ipk"
elif command -v apk >/dev/null 2>&1; then
  PM="apk"; EXT="apk"
else
  fail "未检测到 opkg 或 apk 包管理器。"
fi

FILE="warp-masque-$ARCH-$FIRMWARE.$EXT"
mkdir -p "$TMP"
cd "$TMP"
command -v wget >/dev/null 2>&1 || fail "缺少 wget。"
command -v sha256sum >/dev/null 2>&1 || fail "缺少 sha256sum。"

echo "默认仓库：mengxianbo/WARP-MASQUE"
echo "固件：$FIRMWARE"
echo "架构：$ARCH"
echo "包管理器：$PM"
echo "安装资产：$FILE"
echo "版本：$RELEASE"

wget -q -O SHA256SUMS.txt "$BASE/SHA256SUMS.txt" || fail "下载校验清单失败；请检查网络或正式版 Release。"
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
  opkg install "./$FILE"
else
  apk update
  apk add ca-bundle ip-full luci-base
  apk add --allow-untrusted "./$FILE"
fi

echo "WARP-MASQUE 3.0.1 Universal 安装完成。"
echo "入口：LuCI → 服务 → WARP MASQUE"
echo "安装不会自动注册设备；服务默认关闭。请在 LuCI 页面主动注册并手动开启服务。"
