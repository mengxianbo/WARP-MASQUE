# WARP-MASQUE 1.3.0 官方 OpenWrt SDK ARM64 / ARMv7 兼容表

正式版：<https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v1.3.0>

官方 SDK 矩阵包含 22 个包：x86_64 2 个格式、ARM64 5 个 target × 2 格式、ARMv7 5 个 target × 2 格式。七固件额外构建包见 [FIRMWARE-COMPATIBILITY.md](FIRMWARE-COMPATIBILITY.md)。

## 1. 支持架构

| CPU | GO 构建目标 | 支持范围 |
|---|---|---|
| x86_64 | linux/amd64 | 支持 |
| ARM64 | linux/arm64 | 支持 |
| ARMv7 32 位 | linux/arm，GOARM=7 | 支持 |
| ARMv6 / ARMv5 | 不构建 | 不支持 |

## 2. ARM64 target

| target/subtarget | IPK 文件 | APK v3 文件 |
|---|---|---|
| armsr/armv8 | warp-masque-arm64-armsr-armv8.ipk | warp-masque-arm64-armsr-armv8.apk |
| bcm27xx/bcm2712 | warp-masque-arm64-bcm27xx-bcm2712.ipk | warp-masque-arm64-bcm27xx-bcm2712.apk |
| rockchip/armv8 | warp-masque-arm64-rockchip-armv8.ipk | warp-masque-arm64-rockchip-armv8.apk |
| mediatek/filogic | warp-masque-arm64-mediatek-filogic.ipk | warp-masque-arm64-mediatek-filogic.apk |
| mediatek/mt7622 | warp-masque-arm64-mediatek-mt7622.ipk | warp-masque-arm64-mediatek-mt7622.apk |

## 3. ARMv7 target

| target/subtarget | IPK 文件 | APK v3 文件 |
|---|---|---|
| armsr/armv7 | warp-masque-arm32-armsr-armv7.ipk | warp-masque-arm32-armsr-armv7.apk |
| bcm27xx/bcm2710 | warp-masque-arm32-bcm27xx-bcm2710.ipk | warp-masque-arm32-bcm27xx-bcm2710.apk |
| sunxi/cortexa7 | warp-masque-arm32-sunxi-cortexa7.ipk | warp-masque-arm32-sunxi-cortexa7.apk |
| mediatek/mt7629 | warp-masque-arm32-mediatek-mt7629.ipk | warp-masque-arm32-mediatek-mt7629.apk |
| ipq40xx/generic | warp-masque-arm32-ipq40xx-generic.ipk | warp-masque-arm32-ipq40xx-generic.apk |

x86_64 文件名沿用 v1.2.0 命名习惯：
- warp-masque_1.3.0-1_x86_64.ipk
- warp-masque_1.3.0-1_x86_64.apk

## 4. 包格式

| 固件分支 | 包管理器 | 格式 |
|---|---|---|
| OpenWrt 24.10.x | opkg | IPK |
| OpenWrt 25.12.x | apk-tools 3.x | APK v3 |

IPK 与 APK v3 不可互换。APK v3 是 OpenWrt 系统软件包，不是 Android APK。

## 5. 设备识别和安装

```sh
ubus call system board
cat /etc/openwrt_release
uname -m
opkg print-architecture 2>/dev/null || true
command -v opkg || true
command -v apk || true
```

必须同时匹配 target/subtarget、CPU 架构和包管理器。下载对应包及 SHA256SUMS.txt 后执行：

```sh
cd /tmp
grep '完整文件名' SHA256SUMS.txt | sha256sum -c -
```

IPK：

```sh
opkg update
opkg install ca-bundle
opkg install luci-base
opkg install ./对应ARM包.ipk
```

APK：

```sh
apk update
apk add --allow-untrusted ./对应ARM包.apk
```

## 6. 安装后检查、启动和卸载

```sh
ls -l /usr/bin/usque /usr/libexec/warp-masque /etc/init.d/warp-masque
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

卸载前停止服务：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
```

IPK：

```sh
opkg remove warp-masque
```

APK：

```sh
apk del warp-masque
```

## 7. 验收边界

官方 ARM SDK 矩阵必须 22 个任务全部通过构建、包格式、文件内容、ELF 架构和 SHA256 检查。构建成功只证明对应 SDK 产物正确，不代表所有树莓派、Rockchip、联发科或 Qualcomm 设备都已完成实机安装、升级、卸载和网络测试。请以设备实际 board 信息和包管理器检查为准。
