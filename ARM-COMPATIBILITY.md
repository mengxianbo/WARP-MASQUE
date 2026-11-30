# ARM64 / ARMv7 32 位构建与安装说明

本文件对应 WARP-MASQUE 1.2.0 多架构统一正式版。下载入口：

<https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v1.2.0>

## 一键自动安装（推荐）

在路由器 SSH 执行以下命令，自动识别 target/subtarget、CPU 架构和包管理器，下载 v1.2.0 对应包并校验 SHA256：

```sh
wget -O /tmp/warp-masque-install.sh https://raw.githubusercontent.com/mengxianbo/WARP-MASQUE/main/scripts/install-auto.sh
sh /tmp/warp-masque-install.sh
```

无法精确匹配目标或校验失败时会停止，不会安装相近 target 的包。脚本只安装软件包，不自动注册设备或启动代理。

## 1. ARM 构建矩阵

| 架构 | OpenWrt target/subtarget | 24.10.8 | 25.12.6 |
|---|---|---|---|
| ARM64 | armsr/armv8 | IPK | APK v3 |
| ARM64 | bcm27xx/bcm2712 | IPK | APK v3 |
| ARM64 | rockchip/armv8 | IPK | APK v3 |
| ARM64 | mediatek/filogic | IPK | APK v3 |
| ARM64 | mediatek/mt7622 | IPK | APK v3 |
| ARMv7 32 位 | armsr/armv7 | IPK | APK v3 |
| ARMv7 32 位 | bcm27xx/bcm2710 | IPK | APK v3 |
| ARMv7 32 位 | sunxi/cortexa7 | IPK | APK v3 |
| ARMv7 32 位 | mediatek/mt7629 | IPK | APK v3 |
| ARMv7 32 位 | ipq40xx/generic | IPK | APK v3 |

每个目标分别使用 OpenWrt 官方 SDK 构建。24.10.8 对应 IPK/opkg；25.12.6 对应 APK v3/apk-tools。ARM64 使用 linux/arm64；ARM32 使用 linux/arm GOARM=7。

## 2. 支持边界

- ARM32 仅包含 ARMv7；ARMv5、ARMv6 不在本轮范围。
- 必须同时匹配 target/subtarget、CPU 架构和包管理器。
- APK 是 OpenWrt 系统软件包，不是 Android APK。
- 不同 target 的安装包不可互换，不能通过重命名软件包实现兼容。
- 本轮 Actions 矩阵的 20 个 ARM 构建任务均已成功，包含 SDK 下载校验、编译、文件校验和 artifact 上传。
- 构建成功不等于所有真实路由器都已完成实体安装、升级、卸载、LuCI 和网络连通性测试。请按设备实际固件验证。

## 3. 设备识别命令

SSH 登录路由器执行：

```sh
ubus call system board
cat /etc/openwrt_release
uname -m
opkg print-architecture 2>/dev/null || true
command -v opkg || true
command -v apk || true
```

以 `ubus call system board` 返回的 board/target 信息为准。不要仅凭 CPU 型号猜测 target。

## 4. 下载文件名

### ARM64

| target | IPK 文件 | APK 文件 |
|---|---|---|
| armsr/armv8 | `warp-masque-arm64-armsr-armv8.ipk` | `warp-masque-arm64-armsr-armv8.apk` |
| bcm27xx/bcm2712 | `warp-masque-arm64-bcm27xx-bcm2712.ipk` | `warp-masque-arm64-bcm27xx-bcm2712.apk` |
| rockchip/armv8 | `warp-masque-arm64-rockchip-armv8.ipk` | `warp-masque-arm64-rockchip-armv8.apk` |
| mediatek/filogic | `warp-masque-arm64-mediatek-filogic.ipk` | `warp-masque-arm64-mediatek-filogic.apk` |
| mediatek/mt7622 | `warp-masque-arm64-mediatek-mt7622.ipk` | `warp-masque-arm64-mediatek-mt7622.apk` |

### ARMv7 32 位

| target | IPK 文件 | APK 文件 |
|---|---|---|
| armsr/armv7 | `warp-masque-arm32-armsr-armv7.ipk` | `warp-masque-arm32-armsr-armv7.apk` |
| bcm27xx/bcm2710 | `warp-masque-arm32-bcm27xx-bcm2710.ipk` | `warp-masque-arm32-bcm27xx-bcm2710.apk` |
| sunxi/cortexa7 | `warp-masque-arm32-sunxi-cortexa7.ipk` | `warp-masque-arm32-sunxi-cortexa7.apk` |
| mediatek/mt7629 | `warp-masque-arm32-mediatek-mt7629.ipk` | `warp-masque-arm32-mediatek-mt7629.apk` |
| ipq40xx/generic | `warp-masque-arm32-ipq40xx-generic.ipk` | `warp-masque-arm32-ipq40xx-generic.apk` |

## 5. 安装命令

先将 Release 中对应的安装包和 `SHA256SUMS.txt` 上传到路由器 `/tmp`，执行：

```sh
cd /tmp
grep '你的完整软件包文件名' SHA256SUMS.txt | sha256sum -c -
```

校验输出必须为 OK。之后按系统包管理器执行。

### OpenWrt 24.10.8：IPK

```sh
opkg update
opkg install ca-bundle
opkg install luci-base
opkg install ./你的ARM对应文件名.ipk
```

例如 ARM64 armsr：

```sh
opkg install ./warp-masque-arm64-armsr-armv8.ipk
```

### OpenWrt 25.12.6：APK v3

```sh
apk update
apk add --allow-untrusted ./你的ARM对应文件名.apk
```

例如 ARM64 armsr：

```sh
apk add --allow-untrusted ./warp-masque-arm64-armsr-armv8.apk
```

## 6. 安装后检查

IPK 系统：

```sh
opkg list-installed | grep -i warp-masque
```

APK 系统：

```sh
apk info | grep -i warp-masque
```

通用文件检查：

```sh
ls -l /usr/bin/usque /usr/libexec/warp-masque /etc/init.d/warp-masque /etc/config/warp-masque
```

LuCI 菜单：**服务 → WARP MASQUE**。

## 7. 启动与停止

首次使用需在 LuCI 页面阅读条款并主动点击「同意条款并注册」。注册成功后：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

默认代理监听：SOCKS5 `127.0.0.1:32500`；HTTP CONNECT `127.0.0.1:32511`。

## 8. 卸载命令

先停止服务并禁用开机启动：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
```

OpenWrt 24.10.8 / IPK：

```sh
opkg remove warp-masque
```

OpenWrt 25.12.6 / APK：

```sh
apk del warp-masque
```

检查卸载结果：

```sh
opkg list-installed 2>/dev/null | grep -i warp-masque || true
apk info 2>/dev/null | grep -i warp-masque || true
```

如确定不再需要已注册设备身份，再手动删除本地密钥和运行目录（不可恢复）：

```sh
rm -rf /etc/warp-masque
rm -rf /var/run/warp-masque
```

卸载不会自动删除用户手动添加到 PassWall 的代理节点。

## 9. 功能与安全边界

本项目无 TUN、不接管默认路由，默认只监听 127.0.0.1。PassWall 节点仍由用户手动配置。PassWall 对 usque 外层 MASQUE 连接的捕获和代理回环尚未完成专用实机验证；验证完成前不要将此代理作为全网正式出口。
