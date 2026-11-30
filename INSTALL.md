# WARP-MASQUE 1.2.0 多架构安装、升级与卸载说明

仓库：<https://github.com/mengxianbo/WARP-MASQUE>
正式版：<https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v1.2.0>

## 1. 一键自动识别、下载、校验并安装（推荐）

如果希望路由器自己选择兼容版本，不必手动查文件名，SSH 执行：

```sh
wget -O /tmp/warp-masque-install.sh https://raw.githubusercontent.com/mengxianbo/WARP-MASQUE/main/scripts/install-auto.sh
sh /tmp/warp-masque-install.sh
```

脚本固定使用 v1.2.0 Release，自动识别：
- `/etc/openwrt_release` 中的 `DISTRIB_TARGET`（必须精确匹配 target/subtarget）；
- `uname -m` 返回的 CPU 架构，交叉或冲突时拒绝安装；
- 系统实际可用的包管理器：`opkg` 对应 IPK，`apk` 对应 APK v3；
- Release 中匹配文件的 SHA256，校验不通过就停止。

支持 target：`x86/64`、`armsr/armv8`、`bcm27xx/bcm2712`、`rockchip/armv8`、`mediatek/filogic`、`mediatek/mt7622`、`armsr/armv7`、`bcm27xx/bcm2710`、`sunxi/cortexa7`、`mediatek/mt7629`、`ipq40xx/generic`。未列入清单的 target、ARMv5/ARMv6、无法识别的包管理器均会安全退出。

脚本会执行包安装，但**不会自动注册 WARP、接受服务条款、启动代理或修改 PassWall/默认路由**。首次注册仍须用户进入 LuCI 主动确认。

## 2. 手动识别设备（自动脚本不适用时）

SSH 登录 OpenWrt：

```sh
ubus call system board
cat /etc/openwrt_release
uname -m
command -v apk || true
command -v opkg || true
opkg print-architecture 2>/dev/null || true
```

必须同时确认：
1. 设备的 target/subtarget 与下载文件名中的 target 完全一致。
2. 处理器架构匹配：x86_64、ARM64 或 ARMv7。
3. 包管理器匹配：OpenWrt 24.10.8 使用 IPK/opkg；OpenWrt 25.12.6 使用 APK v3/apk。
4. 不得跨 target、跨架构或跨包管理器安装。

**注意：APK 是 OpenWrt 系统软件包，不是 Android 手机 APK。**

## 2. 正式版下载文件选择

### x86_64

| 固件包管理器 | 文件 |
|---|---|
| OpenWrt 24.10.8 / opkg | `warp-masque_1.2.0-1_x86_64.ipk` |
| OpenWrt 25.12.6 / apk | `warp-masque_1.2.0-1_x86_64.apk` |

### ARM64

| OpenWrt target/subtarget | 24.10.8 IPK 文件 | 25.12.6 APK 文件 |
|---|---|---|
| armsr/armv8 | `warp-masque-arm64-armsr-armv8.ipk` | `warp-masque-arm64-armsr-armv8.apk` |
| bcm27xx/bcm2712 | `warp-masque-arm64-bcm27xx-bcm2712.ipk` | `warp-masque-arm64-bcm27xx-bcm2712.apk` |
| rockchip/armv8 | `warp-masque-arm64-rockchip-armv8.ipk` | `warp-masque-arm64-rockchip-armv8.apk` |
| mediatek/filogic | `warp-masque-arm64-mediatek-filogic.ipk` | `warp-masque-arm64-mediatek-filogic.apk` |
| mediatek/mt7622 | `warp-masque-arm64-mediatek-mt7622.ipk` | `warp-masque-arm64-mediatek-mt7622.apk` |

### ARMv7 32 位

| OpenWrt target/subtarget | 24.10.8 IPK 文件 | 25.12.6 APK 文件 |
|---|---|---|
| armsr/armv7 | `warp-masque-arm32-armsr-armv7.ipk` | `warp-masque-arm32-armsr-armv7.apk` |
| bcm27xx/bcm2710 | `warp-masque-arm32-bcm27xx-bcm2710.ipk` | `warp-masque-arm32-bcm27xx-bcm2710.apk` |
| sunxi/cortexa7 | `warp-masque-arm32-sunxi-cortexa7.ipk` | `warp-masque-arm32-sunxi-cortexa7.apk` |
| mediatek/mt7629 | `warp-masque-arm32-mediatek-mt7629.ipk` | `warp-masque-arm32-mediatek-mt7629.apk` |
| ipq40xx/generic | `warp-masque-arm32-ipq40xx-generic.ipk` | `warp-masque-arm32-ipq40xx-generic.apk` |

ARMv5、ARMv6 不在本次支持范围。目标表是本轮 SDK 构建目标，不代表所有相同 CPU 名称的第三方固件都兼容。

## 3. 下载与校验

在 GitHub Release 页面下载**与你的 target 和包管理器完全匹配**的软件包，以及 `SHA256SUMS.txt`：

<https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v1.2.0>

将软件包和校验文件上传到路由器的 `/tmp` 目录。然后：

```sh
cd /tmp
sha256sum -c SHA256SUMS.txt
```

校验文件包含统一 Release 中所有 IPK/APK 文件。如果只下载了单个软件包，sha256sum 可能提示其他文件缺失；此时可仅校验对应条目：

```sh
grep '你的完整软件包文件名' SHA256SUMS.txt | sha256sum -c -
```

必须显示 `OK) 才继续安装。

## 4. 安装命令

### A. OpenWrt 24.10.8：IPK / opkg

先更新软件源并确保 LuCI 基础依赖可用：

```sh
opkg update
opkg install ca-bundle
opkg install luci-base
```

安装本地包（将文件名替换为第 2 节中与你的设备完全匹配的 IPK）：

```sh
cd /tmp
opkg install ./warp-masque-arm64-armsr-armv8.ipk
```

上面只是 ARM64 armsr 示例。其他设备必须替换为自己的文件名。x86_64 设备使用：

```sh
opkg install ./warp-masque_1.2.0-1_x86_64.ipk
```

### B. OpenWrt 25.12.6：APK v3 / apk

先更新软件源：

```sh
apk update
```

安装本地包（示例为 ARM64 armsr）：

```sh
cd /tmp
apk add --allow-untrusted ./warp-masque-arm64-armsr-armv8.apk
```

x86_64 设备使用：

```sh
apk add --allow-untrusted ./warp-masque_1.2.0-1_x86_64.apk
```

其余 ARM target 按第 2 节替换为对应 APK 文件名。不要把 IPK 改名为 APK，也不要把 APK 改名为 IPK。

## 5. 安装后检查

opkg 系统：

```sh
opkg list-installed | grep -i warp-masque
```

apk 系统：

```sh
apk info | grep -i warp-masque
```

检查文件：

```sh
ls -l /usr/bin/usque
ls -l /usr/libexec/warp-masque
ls -l /etc/init.d/warp-masque
ls -l /etc/config/warp-masque
```

LuCI 页面入口：**服务 → WARP MASQUE**。若菜单未显示，重新登录 LuCI，必要时执行：

```sh
/etc/init.d/rpcd restart
logread | grep -i luci
```

## 6. 首次注册 WARP 设备

1. 打开 LuCI：**服务 → WARP MASQUE**。
2. 阅读条款说明。
3. 用户主动点击 **「同意条款并注册」**。
4. 等待注册任务完成并刷新状态。
5. 注册配置保存在 `/etc/warp-masque/config.json`。

注册由插件在用户明确授权后执行：

```sh
/usr/bin/usque -c /etc/warp-masque/config.json register --accept-tos --name "OpenWrt-WARP-MASQUE"
```

配置文件包含私钥和访问令牌，不要上传到公开仓库或发送给他人：

```sh
chmod 700 /etc/warp-masque
chmod 600 /etc/warp-masque/config.json
```

查看注册日志：

```sh
tail -n 60 /var/run/warp-masque/register.log
logread -e warp-masque
```

已经注册过的设备不要为了重复注册而直接删除配置文件。

## 7. 启动、停止和开机启动

注册成功后，可在 LuCI 页面启动代理，也可执行：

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

禁止开机启动：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

默认本机监听地址：

| 类型 | 地址 | 端口 |
|---|---|---:|
| SOCKS5 | 127.0.0.1 | 32500 |
| HTTP CONNECT | 127.0.0.1 | 32511 |

检查进程、端口和日志：

```sh
ps | grep '[u]sque'
netstat -lntp 2>/dev/null | grep -E '32500|32511'
logread -e warp-masque
```

## 8. 代理连通性测试

SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

HTTP CONNECT：

```sh
curl -v -x http://127.0.0.1:32511 https://www.cloudflare.com/cdn-cgi/trace
```

测试成功仅说明路由器本机代理可用，不代表 PassWall 外层连接已经防回环。

## 9. 升级方式

先备份 OpenWrt 配置：

```sh
sysupgrade -b /tmp/openwrt-backup.tar.gz
```

下载与设备 target、架构、包管理器匹配的新包并校验 SHA256。然后直接用对应包管理器升级：

opkg：

```sh
opkg install /tmp/对应设备的warp-masque.ipk
```

apk：

```sh
apk add --allow-untrusted --upgrade /tmp/对应设备的warp-masque.apk
```

升级后检查服务和 LuCI 页面。不要跨架构、跨 target 升级。

## 10. 完整卸载命令

先停止服务并取消开机启动：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
```

### OpenWrt 24.10.8 / IPK / opkg

```sh
opkg remove warp-masque
```

### OpenWrt 25.12.6 / APK v3 / apk

```sh
apk del warp-masque
```

检查是否卸载：

```sh
opkg list-installed 2>/dev/null | grep -i warp-masque || true
apk info 2>/dev/null | grep -i warp-masque || true
test ! -e /etc/init.d/warp-masque && echo "服务脚本已卸载"
```

### 可选：删除本机注册配置（不可恢复）

卸载软件包通常不会自动删除用户的 WARP 注册密钥。只有确定不再需要该设备身份时，才执行：

```sh
rm -rf /etc/warp-masque
rm -rf /var/run/warp-masque
```

如果曾手动把 SOCKS5/HTTP 代理添加到 PassWall，请自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall。

## 11. 功能边界与安全说明

- 本项目使用 WARP MASQUE，不使用 TUN，不接管 LAN 默认路由。
- 默认代理仅监听 127.0.0.1。
- PassWall 节点由用户手动添加，不自动暂停或修改 PassWall。
- PassWall 可能捕获 usque 发出的 MASQUE 外层连接；专用绕行与防回环仍需独立实机验证。验证完成前，不要将其作为全网正式出口。
- 构建矩阵成功表示对应 SDK 构建和包文件检查通过，不等于所有实体路由器都已完成安装、升级、卸载和网络实测。
