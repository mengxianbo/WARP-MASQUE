#!/bin/sh
# WARP-MASQUE v1.2.0 automatic compatible-package installer
set -eu

RELEASE="v1.2.0"
BASE="https://github.com/mengxianbo/WARP-MASQUE/releases/download/${RELEASE}"
TMP="/tmp/warp-masque-install"
mkdir -p "$TMP"

fail() { echo "错误：$*" >&2; exit 1; }
command -v wget >/dev/null 2>&1 || fail "缺少 wget，请先安装 wget-ssl 或提供 wget。"
command -v sha256sum >/dev/null 2>&1 || fail "缺少 sha256sum，无法校验安装包；为安全起见停止安装。"

[ -r /etc/openwrt_release ] || fail "未检测到 /etc/openwrt_release；本脚本只适用于 OpenWrt 系列固件。"
. /etc/openwrt_release

TARGET="${DISTRIB_TARGET:-}"
[ -n "$TARGET" ] || fail "无法读取 DISTRIB_TARGET。请运行 ubus call system board 并人工核对。"
MACHINE="$(uname -m 2>/dev/null || true)"
[ -n "$MACHINE" ] || fail "无法识别 CPU 架构。"

case "$TARGET" in
  x86/64|x86_64) ASSET="warp-masque_1.2.0-1_x86_64" ;;
  armsr/armv8) ASSET="warp-masque-arm64-armsr-armv8" ;;
  bcm27xx/bcm2712) ASSET="warp-masque-arm64-bcm27xx-bcm2712" ;;
  rockchip/armv8) ASSET="warp-masque-arm64-rockchip-armv8" ;;
  mediatek/filogic) ASSET="warp-masque-arm64-mediatek-filogic" ;;
  mediatek/mt7622) ASSET="warp-masque-arm64-mediatek-mt7622" ;;
  armsr/armv7) ASSET="warp-masque-arm32-armsr-armv7" ;;
  bcm27xx/bcm2710) ASSET="warp-masque-arm32-bcm27xx-bcm2710" ;;
  sunxi/cortexa7) ASSET="warp-masque-arm32-sunxi-cortexa7" ;;
  mediatek/mt7629) ASSET="warp-masque-arm32-mediatek-mt7629" ;;
  ipq40xx/generic) ASSET="warp-masque-arm32-ipq40xx-generic" ;;
  *) fail "当前 target '$TARGET' 不在 v1.2.0 已构建目标清单中；不会猜测或安装近似架构包。" ;;
esac

case "$ASSET" in
  warp-masque_1.2.0-1_x86_64)
    case "$MACHINE" in x86_64|amd64) ;; *) fail "固件 target 是 x86/64，但 uname -m='$MACHINE'，架构信息冲突。" ;; esac
    ;;
  *arm64*)
    case "$MACHINE" in aarch64|arm64) ;; *) fail "target 指向 ARM64，但 uname -m='$MACHINE'，架构信息冲突。" ;; esac
    ;;
  *arm32*)
    case "$MACHINE" in armv7l|armv7*) ;; *) fail "target 指向 ARMv7，但 uname -m='$MACHINE'；本包不支持 ARMv5/ARMv6。" ;; esac
    ;;
esac

# Prefer the package manager that actually owns this firmware's package database.
if command -v apk >/dev/null 2>&1 && { [ -d /etc/apk ] || ! command -v opkg >/dev/null 2>&1; }; then
  FORMAT="apk"
  PM="apk"
elif command -v opkg >/dev/null 2>&1; then
  FORMAT="ipk"
  PM="opkg"
else
  fail "未找到可用的 opkg 或 apk 包管理器。"
fi

FILE="${ASSET}.${FORMAT}"
echo "设备识别结果："
echo "  固件：${DISTRIB_ID:-OpenWrt} ${DISTRIB_RELEASE:-unknown}"
echo "  target/subtarget：$TARGET"
echo "  CPU：$MACHINE"
echo "  包管理器：$PM"
echo "  固定正式版：$RELEASE"
echo "  匹配安装包：$FILE"
echo
echo "注意：只按 v1.2.0 固定 Release 下载；若校验或安装失败，将停止，不会回退到其他版本。"

cd "$TMP"
wget -O "$FILE" "$BASE/$FILE" || fail "下载软件包失败，请检查 GitHub 网络连接。"
wget -O SHA256SUMS.txt "$BASE/SHA256SUMS.txt" || fail "下载 SHA256SUMS.txt 失败。"
EXPECTED="$(awk -v f="$FILE" '$2==f || $2=="*"f {print $1; exit}' SHA256SUMS.txt)"
[ -n "$EXPECTED" ] || fail "SHA256SUMS.txt 中没有 $FILE 对应的校验值。"
printf '%s  %s\n' "$EXPECTED" "$FILE" | sha256sum -c - || fail "SHA256 校验失败，拒绝安装。"

if [ "$FORMAT" = "ipk" ]; then
  opkg update
  opkg install ca-bundle
  opkg install luci-base
  opkg install "./$FILE"
else
  apk update
  apk add --allow-untrusted "./$FILE"
fi

echo
echo "安装命令已执行。请检查安装结果："
if [ "$FORMAT" = "ipk" ]; then
  opkg list-installed | grep -i warp-masque || true
else
  apk info | grep -i warp-masque || true
fi
echo "LuCI 入口：服务 → WARP MASQUE"
echo "首次使用须在 LuCI 页面阅读条款并主动点击“同意条款并注册”。"
