#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Read-only preflight. This script does not install packages or change system state.
set -eu

fail() { echo "错误：$*" >&2; exit 1; }

[ "$(uname -m)" = "x86_64" ] || fail "当前仅支持 x86_64；检测到 $(uname -m)。"

[ -r /etc/openwrt_release ] || fail "未找到 /etc/openwrt_release，无法确认固件身份。"
# shellcheck disable=SC1091
. /etc/openwrt_release

desc="${DISTRIB_DESCRIPTION:-unknown}"
id="${DISTRIB_ID:-unknown}"
version="${DISTRIB_RELEASE:-unknown}"

if command -v apk >/dev/null 2>&1; then
    manager="apk"
elif command -v opkg >/dev/null 2>&1; then
    manager="opkg"
else
    fail "未检测到 apk 或 opkg；拒绝猜测安装方式。"
fi

case "$id $desc" in
    *ImmortalWrt*) family="ImmortalWrt" ;;
    *iStoreOS*|*istoreos*) family="iStoreOS" ;;
    *X-WRT*|*XWRT*|*x-wrt*) family="X-WRT" ;;
    *KWRT*|*Kwrt*|*kwrt*) family="KWRT" ;;
    *LEDE*|*lede*) family="LEDE" ;;
    *OpenWrt*|*openwrt*) family="OpenWrt/衍生固件（需核对发行版）" ;;
    *) family="$id（需人工核对）" ;;
esac

echo "架构：x86_64"
echo "发行版识别：$family"
echo "系统标识：$id"
echo "系统版本：$version"
echo "系统描述：$desc"
echo "包管理器：$manager"
echo
echo "预检通过仅表示架构与包管理器可识别，不代表该固件已通过 WARP-MASQUE 兼容性验证。"
echo "请仅安装针对该发行版、该版本和该包管理器构建并通过验证的资产。"
