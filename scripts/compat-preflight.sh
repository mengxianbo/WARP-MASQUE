#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Read-only preflight for WARP-MASQUE 2.3.4 Universal.
set -eu

fail() { echo "错误：$*" >&2; exit 1; }

[ -r /etc/openwrt_release ] || fail "未找到 /etc/openwrt_release，无法确认固件身份。"
# shellcheck disable=SC1091
. /etc/openwrt_release

machine="$(uname -m 2>/dev/null || true)"
case "$machine" in
  x86_64) arch="x86_64" ;;
  aarch64|arm64) arch="arm64" ;;
  armv7l|armv7*) arch="arm32" ;;
  *) fail "不支持的 CPU 架构：$machine（仅支持 x86_64、ARM64、ARMv7）。" ;;
esac

id="${DISTRIB_ID:-unknown}"
desc="${DISTRIB_DESCRIPTION:-unknown}"
version="${DISTRIB_RELEASE:-unknown}"
case "$id $desc" in
  *ImmortalWrt*|*immortalwrt*) family="immortalwrt" ;;
  *iStoreOS*|*istoreos*) family="istoreos" ;;
  *X-WRT*|*XWRT*|*x-wrt*) family="x-wrt" ;;
  *KWRT*|*Kwrt*|*kwrt*) family="kwrt" ;;
  *LEDE*|*lede*) family="lede" ;;
  *OpenWrt*|*openwrt*)
    case "$version" in
      24.10*) family="openwrt-24.10" ;;
      25.12*) family="openwrt-25.12" ;;
      *) fail "未配置该 OpenWrt 版本：$version" ;;
    esac
    ;;
  *) fail "无法识别固件来源：$id / $desc" ;;
esac

if command -v opkg >/dev/null 2>&1; then
  manager="opkg / IPK"
elif command -v apk >/dev/null 2>&1; then
  manager="apk-tools / APK v3"
else
  fail "未检测到 opkg 或 apk。"
fi

target="${DISTRIB_TARGET:-unknown}"
subtarget="${DISTRIB_ARCH:-unknown}"
if command -v jsonfilter >/dev/null 2>&1 && command -v ubus >/dev/null 2>&1; then
  board_target="$(ubus call system board 2>/dev/null | jsonfilter -e '@.release.target' 2>/dev/null || true)"
  [ -n "$board_target" ] && target="$board_target"
fi

echo "固件系列：$family"
echo "固件版本：$version"
echo "CPU：$machine ($arch)"
echo "Target：$target"
echo "架构信息：$subtarget"
echo "包管理器：$manager"
echo
echo "预检只识别固件和架构，不代表设备 target 已通过实机兼容验收。"
echo "安装前必须确认软件包 Architecture 与本机 opkg/apk 架构列表兼容；不兼容时停止，不得强制安装。"
