# WARP-MASQUE 2.3.4 Universal：官方 OpenWrt SDK 架构兼容说明

本文件只描述 WARP-MASQUE 2.3.4 Universal 的 CPU/target 选择规则。正式安装资产以对应 Release 的文件和 `BUILD-MATRIX-REPORT.md` 为准。

## 1. CPU 架构

| CPU | Go 编译目标 | 支持 |
|---|---|---|
| x86_64 | linux/amd64 | 是 |
| ARM64 | linux/arm64 | 是 |
| ARMv7 32 位 | linux/arm，GOARM=7 | 是 |
| ARMv6 / ARMv5 | 不构建 | 否 |

## 2. 官方 OpenWrt target 专用构建

| CPU | target/subtarget | 说明 |
|---|---|---|
| x86_64 | x86/64 | x86_64 generic |
| ARM64 | armsr/armv8 | ARM64 generic |
| ARM64 | bcm27xx/bcm2712 | Raspberry Pi 5 |
| ARM64 | rockchip/armv8 | Rockchip ARM64 |
| ARM64 | mediatek/filogic | MediaTek Filogic |
| ARM64 | mediatek/mt7622 | MediaTek MT7622 |
| ARMv7 | armsr/armv7 | ARMv7 generic |
| ARMv7 | bcm27xx/bcm2710 | Raspberry Pi 3 |
| ARMv7 | sunxi/cortexa7 | Allwinner Cortex-A7 |
| ARMv7 | mediatek/mt7629 | MediaTek MT7629 |
| ARMv7 | ipq40xx/generic | Qualcomm IPQ40xx |

每个 target 必须使用与固件版本匹配的 SDK/buildroot 构建。不得把一个 target 的 IPK/APK 仅因 CPU 名称相同就安装到另一个 target。

## 3. 设备识别

```sh
ubus call system board
cat /etc/openwrt_release
uname -m
opkg print-architecture 2>/dev/null || true
command -v opkg || true
command -v apk || true
```

必须同时核对固件版本、target/subtarget、CPU 架构和包管理器。opkg 使用 IPK，apk-tools 使用 APK v3。禁止互相改扩展名或强制忽略架构检查。

## 4. 安装前校验

从同一 Release 下载对应安装包和 `SHA256SUMS.txt`：

```sh
grep '完整安装包文件名' SHA256SUMS.txt | sha256sum -c -
```

IPK：

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./对应的安装包.ipk
```

APK v3：

```sh
apk update
apk add ca-bundle ip-full luci-base
apk add --allow-untrusted ./对应的安装包.apk
```

如果系统提示架构不兼容，立即停止。不要使用 `--force-depends`、`--force-architecture`。

## 5. 功能和验收边界

- SOCKS5-only，固定 `127.0.0.1:32500`。
- 不提供 HTTP CONNECT，不创建 TUN，不接管默认路由。
- IPv4/IPv6 外层 socket 保留 `SO_MARK=0x4f52` 和 PassWall 防回环 guard。
- 注册由用户在 LuCI 主动发起；服务安装后默认关闭。
- CI 只能验证构建产物、元数据、ELF 架构和脚本语法。每个设备仍需实测安装、升级、卸载、LuCI、procd、SOCKS5 连通性及 PassWall 外层出口。
