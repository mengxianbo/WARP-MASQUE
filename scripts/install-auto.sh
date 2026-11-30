#!/bin/sh
# WARP-MASQUE v1.3.0 safe automatic installer
# Supports the official OpenWrt target-specific packages and the seven-firmware matrix assets.
set -eu

RELEASE="v1.3.0"
BASE="https://github.com/mengxianbo/WARP-MASQUE/releases/download/${RELEASE}"
TMP="/tmp/warp-masque-install"
mkdir -p "$TMP"

fail() { echo "错误：$*" >&2; exit 1; }
command -v wget >/dev/null 2>&1 || fail "缺少 wget，请先安装 wget-ssl 或提供 wget。"
command -v sha256sum >/dev/null 2>&1 || fail "缺少 sha256sum，无法校验安装包；为安全起见停止安装。"
[ -r /etc/openwrt_release ] || fail "未检测到 /etc/openwrt_release；本脚本只适用于 OpenWrt 系列固件。"

. /etc/openwrt_release
TARGET="${DISTRIB_TARGET:-}"
MACHINE="$(uname -m 2>/dev/null || true)"
[ -n "$MACHINE" ] || fail "无法识别 CPU 架构。"

# Read the device model from common OpenWrt/Linux locations.
DEVICE_MODEL=""
for MODEL_FILE in /tmp/sysinfo/model /proc/device-tree/model /sys/firmware/devicetree/base/model; do
  if [ -r "$MODEL_FILE" ]; then
    DEVICE_MODEL="$(tr -d '\000' < "$MODEL_FILE" | sed 's/[[:space:]]*$//')"
    [ -n "$DEVICE_MODEL" ] && break
  fi
done
BOARD_NAME=""
[ ! -r /tmp/sysinfo/board_name ] || BOARD_NAME="$(cat /tmp/sysinfo/board_name 2>/dev/null || true)"
[ -n "$DEVICE_MODEL" ] || DEVICE_MODEL="\${BOARD_NAME:-未知设备}"

case "$MACHINE" in
  x86_64|amd64) ARCH_SLUG="x86_64" ;;
  aarch64|arm64) ARCH_SLUG="arm64" ;;
  armv7l|armv7*|armhf) ARCH_SLUG="arm32" ;;
  *) fail "不支持 CPU 架构 '$MACHINE'；本版本只提供 x86_64、ARM64、ARMv7。"
esac

# Detect firmware from both OpenWrt metadata and standard os-release fields.
# Derivatives often omit DISTRIB_ID or put their brand only in PRETTY_NAME/ID_LIKE.
FIRMWARE="$(printf '%s' "${WARP_MASQUE_FIRMWARE:-}" | tr '[:upper:]' '[:lower:]')"
if [ -z "$FIRMWARE" ]; then
  OS_ID=""
  OS_ID_LIKE=""
  OS_PRETTY=""
  if [ -r /etc/os-release ]; then
    . /etc/os-release
    OS_ID="${ID:-}"
    OS_ID_LIKE="${ID_LIKE:-}"
    OS_PRETTY="${PRETTY_NAME:-}"
  fi
  ID_TEXT="$(printf '%s %s %s %s %s %s %s' \
    "${DISTRIB_ID:-}" "${DISTRIB_DESCRIPTION:-}" "${DISTRIB_REVISION:-}" \
    "${DISTRIB_CODENAME:-}" "$OS_ID" "$OS_ID_LIKE" "$OS_PRETTY" | tr '[:upper:]' '[:lower:]')"
  case "$ID_TEXT" in
    *immortalwrt*) FIRMWARE="immortalwrt" ;;
    *istoreos*|*istore*) FIRMWARE="istoreos" ;;
    *lede*) FIRMWARE="lede" ;;
    *kwrt*) FIRMWARE="kwrt" ;;
    *x-wrt*|*xwrt*) FIRMWARE="x-wrt" ;;
    *openwrt*) FIRMWARE="openwrt" ;;
    *)
      # A valid OpenWrt release file plus a supported package manager is
      # sufficient to identify an OpenWrt-compatible system when branding is absent.
      if [ -r /etc/openwrt_release ] && { command -v opkg >/dev/null 2>&1 || command -v apk >/dev/null 2>&1; }; then
        FIRMWARE="openwrt"
      else
        fail "无法识别固件类型。已检测 CPU=$MACHINE、ID='${DISTRIB_ID:-unknown}'、OS_ID='${OS_ID:-unknown}'；请检查 /etc/openwrt_release 和 /etc/os-release。"
      fi
      ;;
  esac
fi

case "$FIRMWARE" in
  openwrt)
    case "${DISTRIB_RELEASE:-}" in
      24.10*) FORMAT="ipk"; PM="opkg" ;;
      25.12*) FORMAT="apk"; PM="apk" ;;
      *) fail "官方 OpenWrt 仅对 24.10.x/IPK 和 25.12.x/APK 构建了本版安装包；当前版本为 '${DISTRIB_RELEASE:-unknown}'。" ;;
    esac
    [ -n "$TARGET" ] || fail "无法读取 DISTRIB_TARGET。"
    case "$TARGET" in
      x86/64|x86_64)
        [ "$ARCH_SLUG" = "x86_64" ] || fail "固件 target 是 x86/64，但 CPU 架构为 $MACHINE。"
        ASSET="warp-masque_1.3.0-1_x86_64"
        ;;
      armsr/armv8)
        [ "$ARCH_SLUG" = "arm64" ] || fail "固件 target 是 armsr/armv8，但 CPU 架构为 $MACHINE。"
        ASSET="warp-masque-arm64-armsr-armv8"
        ;;
      bcm27xx/bcm2712)
        [ "$ARCH_SLUG" = "arm64" ] || fail "固件 target 是 bcm27xx/bcm2712，但 CPU 架构为 $MACHINE。"
        ASSET="warp-masque-arm64-bcm27xx-bcm2712"
        ;;
      rockchip/armv8)
        [ "$ARCH_SLUG" = "arm64" ] || fail "固件 target 是 rockchip/armv8，但 CPU 架构为 $MACHINE."
        ASSET="warp-masque-arm64-rockchip-armv8"
        ;;
      mediatek/filogic)
        [ "$ARCH_SLUG" = "arm64" ] || fail "固件 target 是 mediatek/filogic，但 CPU 架构为 $MACHINE。"
        ASSET="warp-masque-arm64-mediatek-filogic"
        ;;
      mediatek/mt7622)
        [ "$ARCH_SLUG" = "arm64" ] || fail "固件 target 是 mediatek/mt7622，但 CPU 架构为 $MACHINE。"
        ASSET="warp-masque-arm64-mediatek-mt7622"
        ;;
      armsr/armv7)
        [ "$ARCH_SLUG" = "arm32" ] || fail "固件 target 是 armsr/armv7，但 CPU 架构为 $MACHINE。"
        ASSET="warp-masque-arm32-armsr-armv7"
        ;;
      bcm27xx/bcm2710)
        [ "$ARCH_SLUG" = "arm32" ] || fail "固件 target 是 bcm27xx/bcm2710，但 CPU 架构为 $MACHINE。"
        ASSET="warp-masque-arm32-bcm27xx-bcm2710"
        ;;
      sunxi/cortexa7)
        [ "$ARCH_SLUG" = "arm32" ] || fail "固件 target 是 sunxi/cortexa7，但 CPU 架构为 $MACHINE。"
        ASSET="warp-masque-arm32-sunxi-cortexa7"
        ;;
      mediatek/mt7629)
        [ "$ARCH_SLUG" = "arm32" ] || fail "固件 target 是 mediatek/mt7629，但 CPU 架构为 $MACHINE。"
        ASSET="warp-masque-arm32-mediatek-mt7629"
        ;;
      ipq40xx/generic)
        [ "$ARCH_SLUG" = "arm32" ] || fail "固件 target 是 ipq40xx/generic，但 CPU 架构为 $MACHINE。"
        ASSET="warp-masque-arm32-ipq40xx-generic"
        ;;
      *) fail "官方 OpenWrt target '$TARGET' 不在 v1.3.0 已构建清单中；不会猜测近似包。" ;;
    esac
    ;;
  immortalwrt|lede|istoreos|kwrt|x-wrt)
    case "$FIRMWARE" in
      immortalwrt) FIRMWARE_SLUG="immortalwrt" ;;
      lede) FIRMWARE_SLUG="lede" ;;
      istoreos) FIRMWARE_SLUG="istoreos" ;;
      kwrt) FIRMWARE_SLUG="kwrt" ;;
      x-wrt) FIRMWARE_SLUG="x-wrt" ;;
    esac
    if command -v apk >/dev/null 2>&1 && { [ -d /etc/apk ] || ! command -v opkg >/dev/null 2>&1; }; then
      FORMAT="apk"; PM="apk"
    elif command -v opkg >/dev/null 2>&1; then
      FORMAT="ipk"; PM="opkg"
    else
      fail "没有找到可用的 apk 或 opkg 包管理器。"
    fi
    # The v1.3.0 release uses the official OpenWrt x86_64 package name
    # for x86/64 derivatives too; do not invent a "-lede" asset suffix.
    case "${TARGET:-}" in
      x86/64|x86_64)
        [ "$ARCH_SLUG" = "x86_64" ] || fail "固件 target 是 x86/64，但 CPU 架构为 $MACHINE。"
        ASSET="warp-masque_1.3.0-1_x86_64"
        ;;
      *)
        ASSET="warp-masque-${ARCH_SLUG}-${FIRMWARE_SLUG}"
        ;;
    esac
    ;;
  *)
    fail "未知固件标识 '$FIRMWARE'。"
    ;;
esac

command -v "$PM" >/dev/null 2>&1 || fail "固件识别为 $FIRMWARE，但缺少对应包管理器 $PM。"
FILE="${ASSET}.${FORMAT}"

echo "设备识别结果："
echo "  固件：${DISTRIB_ID:-unknown} ${DISTRIB_RELEASE:-unknown} ($FIRMWARE)"
echo "  设备型号：$DEVICE_MODEL"
echo "  board_name：\${BOARD_NAME:-未知}"
echo "  target/subtarget：\${TARGET:-未提供}"
echo "  CPU：$MACHINE（归一化：$ARCH_SLUG）"
if [ "$PM" = "opkg" ]; then
  echo "  软件包架构：$(opkg print-architecture 2>/dev/null | awk 'NR>1 {printf "%s%s", sep, $2; sep=","}' || true)"
else
  echo "  软件包架构：$(apk --print-arch 2>/dev/null || true)"
fi
echo "  包管理器：$PM"
echo "  固定正式版：$RELEASE"
echo "  匹配安装包：$FILE"
echo
echo "说明：脚本只按 v1.3.0 正式版下载，不会猜测其他 target，也不会自动注册设备或启动代理。"

cd "$TMP"
# SHA256SUMS is the authoritative index of files actually published in this release.
wget -O SHA256SUMS.txt "$BASE/SHA256SUMS.txt" || fail "下载 SHA256SUMS.txt 失败，无法确认正式版资产清单。"
CANDIDATES="$FILE"
if [ "$FORMAT" = "apk" ] && [ "$FIRMWARE" != "openwrt" ] && [ "$ARCH_SLUG" = "x86_64" ]; then
  CANDIDATES="$FILE warp-masque_1.3.0-1_x86_64.apk"
fi
SELECTED=""
for CANDIDATE in $CANDIDATES; do
  if awk -v f="$CANDIDATE" '$2==f || $2=="*"f {found=1} END {exit !found}' SHA256SUMS.txt; then
    SELECTED="$CANDIDATE"
    break
  fi
done
[ -n "$SELECTED" ] || fail "正式版 $RELEASE 的资产清单中没有适配本设备的包：固件=$FIRMWARE，target=$TARGET，CPU=$ARCH_SLUG，格式=$FORMAT。候选：$CANDIDATES。设备已识别，但尚无已发布的匹配包，不会强行安装。"
FILE="$SELECTED"
echo "最终匹配资产：$FILE"
wget -O "$FILE" "$BASE/$FILE" || fail "正式版资产下载失败：$FILE。"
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
