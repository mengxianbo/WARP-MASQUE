# WARP-MASQUE 2.3.4 Universal 安装、升级与卸载

**核心基线：** WARP-MASQUE v2.3.4  
**通用版 Release：** [v2.3.4-universal](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.4-universal)（正式版）  
**项目仓库：** <https://github.com/mengxianbo/WARP-MASQUE>

## 1. 支持范围

固件：OpenWrt 24.10、OpenWrt 25.12、ImmortalWrt、LEDE、iStoreOS、KWRT、X-WRT。  
CPU：x86_64、ARM64、ARMv7。ARMv5/ARMv6 不支持。

必须同时核对固件来源、CPU 架构、target/subtarget、包管理器和软件包 Architecture。通用构建使用 x86/64、armsr/armv8、armsr/armv7 原生目标；若设备的 opkg 架构列表不接受该包，立即停止，不得强制安装。其他 target 请使用 [ARM-COMPATIBILITY.md](ARM-COMPATIBILITY.md) 中明确列出的 target 专用资产。

## 2. 设备预检

```sh
cat /etc/openwrt_release
ubus call system board
uname -m
opkg print-architecture 2>/dev/null || true
command -v opkg || true
command -v apk || true
```

架构对应关系：

| `uname -m` | Release 资产架构 |
|---|---|
| x86_64 | x86_64 |
| aarch64 / arm64 | arm64 |
| armv7l / armv7* | arm32 |

包管理器必须匹配：opkg 使用 IPK；apk-tools 使用 APK v3。两者不可互换。

## 3. 一键安装（推荐）

通用版 Release 发布后，在路由器 SSH 中执行：

```sh
wget -O /tmp/warp-masque-install.sh https://raw.githubusercontent.com/mengxianbo/WARP-MASQUE/v2.3.4-universal/scripts/install-auto.sh
chmod 755 /tmp/warp-masque-install.sh
sh /tmp/warp-masque-install.sh
```

脚本会自动识别固件、架构和包管理器，从 `v2.3.4-universal` 选择原生资产，下载 `SHA256SUMS.txt` 和软件包，校验通过后安装依赖与插件。识别失败、没有对应资产或校验不通过时会退出，不会使用强制安装参数。

若衍生固件的发行版标识无法自动识别，可先确认真实固件来源，再显式指定系列，例如：

```sh
WARP_MASQUE_FIRMWARE=lede sh /tmp/warp-masque-install.sh
```

允许值：`openwrt-24.10`、`openwrt-25.12`、`immortalwrt`、`lede`、`istoreos`、`kwrt`、`x-wrt`。该参数只覆盖固件系列识别，不会跳过 CPU、包管理器或软件包架构检查。

**核心版本说明：** 本版上游核心为 `usque v1.5.0`，不是上游最新版本。`v2.3.4` 原始 Release 仍是 x86_64 专用包，不要用它安装其他架构。

## 4. 手动安装

从通用版 Release 下载与当前设备匹配的安装包及 `SHA256SUMS.txt`。先校验：

```sh
grep '完整安装包文件名' SHA256SUMS.txt | sha256sum -c -
```

校验必须显示 `OK`。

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

不得使用 `--force-depends` 或 `--force-architecture`。如果提示架构不匹配，停止安装并重新核对设备 target/subtarget。

## 5. 首次注册和服务控制

1. 登录 LuCI，打开 **服务 → WARP MASQUE**。
2. 点击“同意条款并注册”。该操作由用户主动发起，程序使用 usque `--accept-tos` 自动确认 Cloudflare 条款。
3. 确认设备注册成功。
4. 勾选服务开关，启动服务并启用开机自启。
5. 取消勾选即可停止服务并关闭开机自启。

固定 SOCKS5：`127.0.0.1:32500`。安装过程不会自动注册设备或自动启动服务。

命令行控制：

```sh
/etc/init.d/warp-masque start
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque enable
/etc/init.d/warp-masque disable
```

## 6. 检查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
logread -e warp-masque
logread -e warp-masque-passwall-guard
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

## 7. 升级

先备份配置和注册凭据：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

下载与设备完全匹配的新版本包，校验 SHA256 后执行：

```sh
opkg install ./对应的安装包.ipk
# 或
apk add --allow-untrusted ./对应的安装包.apk
```

不要在升级前删除 `/etc/warp-masque/config.json`。

## 8. 卸载

IPK：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
opkg remove warp-masque
```

APK：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
apk del warp-masque
```

默认保留设备注册凭据。确认不再需要时才清理：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果曾手动将 SOCKS5 添加到 PassWall，请自行删除对应节点；插件不会自动修改 PassWall 节点。
