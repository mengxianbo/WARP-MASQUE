# WARP-MASQUE 1.3.0 安装、升级、卸载与文件选择说明

正式版：<https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v1.3.0>

若该 Release 尚未发布，说明构建门禁未全部通过；不要下载 Actions 临时产物冒充正式包。历史正式版 v1.2.0 保留在 <https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v1.2.0>。

## 1. Release 文件说明

| 文件 | 用途 |
|---|---|
| warp-masque_1.3.0-1_x86_64.ipk / .apk | 官方 OpenWrt x86_64，分别对应 IPK / APK v3 |
| warp-masque-arm64-目标名.ipk / .apk | 官方 OpenWrt ARM64 target 专用包 |
| warp-masque-arm32-目标名.ipk / .apk | 官方 OpenWrt ARMv7 target 专用包 |
| warp-masque-架构-固件名.ipk / .apk | 七固件矩阵包；固件名与架构必须同时匹配 |
| SHA256SUMS.txt | 43 个安装包的 SHA256 校验清单 |
| BUILD-MATRIX-REPORT.md | 每个包的固件来源、分支、target、架构、包管理器、原始包名和构建链接 |
| README.md / INSTALL.md | 项目总览与完整安装说明 |
| ARM-COMPATIBILITY.md | 官方 SDK ARM64 / ARMv7 target 文件表 |
| FIRMWARE-COMPATIBILITY.md | 七固件 × 三架构矩阵 |
| RELEASE-PLAN-v1.3.0.md | 发布门禁与验收规则 |
| install-auto.sh | 自动识别、下载、校验和安装脚本 |
| LICENSE / THIRD_PARTY_NOTICES.md | 项目许可证和第三方组件声明 |

选择文件不能只看 CPU。必须匹配固件来源、target/subtarget、CPU 架构和包管理器。

## 2. 自动识别并安装（推荐）

**最新版完整一键安装命令（固定提交版本，避免 raw main 缓存旧脚本）：**

```sh
rm -f /tmp/warp-masque-install.sh
wget -O /tmp/warp-masque-install.sh https://raw.githubusercontent.com/mengxianbo/WARP-MASQUE/990dff9f35528a53ca4a58c5c7d34fcd7068bc58/scripts/install-auto.sh
chmod 755 /tmp/warp-masque-install.sh
grep -E '设备型号|软件包架构|SHA256SUMS|最终匹配资产' /tmp/warp-masque-install.sh
sh /tmp/warp-masque-install.sh
```

说明：
- 使用固定提交 `990dff9f35528a53ca4a58c5c7d34fcd7068bc58`，确保下载的是已修复设备型号识别和 x86_64 包名映射的脚本，不依赖可能滞后的 `main` raw 缓存。
- 执行前会先删除旧脚本，再重新下载并赋予执行权限；`grep` 用于确认脚本包含设备型号、软件包架构、SHA256 清单和最终资产选择逻辑。
- 安装器会识别固件、设备型号、target/subtarget、CPU 架构及 apk/opkg 包管理器；然后从 v1.3.0 的 `SHA256SUMS.txt` 中确认真实发布资产，下载并校验后安装。
- 若正式版清单没有匹配资产、下载失败或校验失败，脚本会停止，不会猜包或强制安装。
- 本命令固定安装 v1.3.0，不会自动注册 WARP、启动代理或修改 PassWall。

脚本会读取 /etc/openwrt_release、DISTRIB_ID、DISTRIB_DESCRIPTION、DISTRIB_TARGET 和 uname -m，识别包管理器，下载固定 v1.3.0 资产并校验 SHA256。识别不明确、格式不匹配或校验失败时会停止。不会自动注册 WARP、启动代理或修改 PassWall。

衍生固件的标识不标准时，先核实来源，再指定小写覆盖值：

```sh
WARP_MASQUE_FIRMWARE=kwrt sh /tmp/warp-masque-install.sh
```

允许值：openwrt、immortalwrt、lede、istoreos、kwrt、x-wrt。不要为不明固件随意指定。

## 3. 安装前识别设备

```sh
ubus call system board
cat /etc/openwrt_release
uname -m
command -v apk || true
command -v opkg || true
opkg print-architecture 2>/dev/null || true
```

| uname -m | 资产架构 |
|---|---|
| x86_64 / amd64 | x86_64 |
| aarch64 / arm64 | ARM64 |
| armv7l / armv7* | ARMv7 |
| armv6l / armv5* | 不支持 |

建议先备份：

```sh
sysupgrade -b /tmp/openwrt-backup.tar.gz
```

## 4. 官方 OpenWrt SDK 文件选择

### x86_64

| 固件 | 包管理器 | 文件 |
|---|---|---|
| OpenWrt 24.10.x | opkg | warp-masque_1.3.0-1_x86_64.ipk |
| OpenWrt 25.12.x | apk-tools | warp-masque_1.3.0-1_x86_64.apk |

### ARM64

| target/subtarget | IPK 文件 | APK v3 文件 |
|---|---|---|
| armsr/armv8 | warp-masque-arm64-armsr-armv8.ipk | warp-masque-arm64-armsr-armv8.apk |
| bcm27xx/bcm2712 | warp-masque-arm64-bcm27xx-bcm2712.ipk | warp-masque-arm64-bcm27xx-bcm2712.apk |
| rockchip/armv8 | warp-masque-arm64-rockchip-armv8.ipk | warp-masque-arm64-rockchip-armv8.apk |
| mediatek/filogic | warp-masque-arm64-mediatek-filogic.ipk | warp-masque-arm64-mediatek-filogic.apk |
| mediatek/mt7622 | warp-masque-arm64-mediatek-mt7622.ipk | warp-masque-arm64-mediatek-mt7622.apk |

### ARMv7 32 位

| target/subtarget | IPK 文件 | APK v3 文件 |
|---|---|---|
| armsr/armv7 | warp-masque-arm32-armsr-armv7.ipk | warp-masque-arm32-armsr-armv7.apk |
| bcm27xx/bcm2710 | warp-masque-arm32-bcm27xx-bcm2710.ipk | warp-masque-arm32-bcm27xx-bcm2710.apk |
| sunxi/cortexa7 | warp-masque-arm32-sunxi-cortexa7.ipk | warp-masque-arm32-sunxi-cortexa7.apk |
| mediatek/mt7629 | warp-masque-arm32-mediatek-mt7629.ipk | warp-masque-arm32-mediatek-mt7629.apk |
| ipq40xx/generic | warp-masque-arm32-ipq40xx-generic.ipk | warp-masque-arm32-ipq40xx-generic.apk |

不同 target 的包不可互换。不要把一个 target 的包改名后安装到另一个 target。

## 5. 七固件矩阵文件选择

| 固件 | x86_64 前缀 | ARM64 前缀 | ARMv7 前缀 |
|---|---|---|---|
| OpenWrt 24.10 | warp-masque-x86_64-openwrt-24.10 | warp-masque-arm64-openwrt-24.10 | warp-masque-arm32-openwrt-24.10 |
| OpenWrt 25.12 | warp-masque-x86_64-openwrt-25.12 | warp-masque-arm64-openwrt-25.12 | warp-masque-arm32-openwrt-25.12 |
| ImmortalWrt | warp-masque-x86_64-immortalwrt | warp-masque-arm64-immortalwrt | warp-masque-arm32-immortalwrt |
| LEDE | warp-masque-x86_64-lede | warp-masque-arm64-lede | warp-masque-arm32-lede |
| iStoreOS | warp-masque-x86_64-istoreos | warp-masque-arm64-istoreos | warp-masque-arm32-istoreos |
| KWRT | warp-masque-x86_64-kwrt | warp-masque-arm64-kwrt | warp-masque-arm32-kwrt |
| X-WRT | warp-masque-x86_64-x-wrt | warp-masque-arm64-x-wrt | warp-masque-arm32-x-wrt |

以上是资产前缀，后缀为 .ipk 或 .apk。具体扩展名和 Native package 文件名必须以同一 Release 的 BUILD-MATRIX-REPORT.md 为准。

## 6. SHA256 校验

将软件包与 SHA256SUMS.txt 下载到路由器 /tmp：

```sh
cd /tmp
grep '完整的软件包文件名' SHA256SUMS.txt | sha256sum -c -
```

输出必须为 OK。找不到记录或校验失败时立即停止。

## 7. 手动安装

IPK / opkg：

```sh
opkg update
opkg install ca-bundle
opkg install luci-base
opkg install ./对应的软件包.ipk
```

APK v3 / apk-tools：

```sh
apk update
apk add --allow-untrusted ./对应的软件包.apk
```

APK 是 OpenWrt 系统包，不是 Android 应用 APK。IPK 和 APK 不能互相改扩展名或混装。

## 8. 安装后检查与首次注册

```sh
opkg list-installed 2>/dev/null | grep -i warp-masque || true
apk info 2>/dev/null | grep -i warp-masque || true
ls -l /usr/bin/usque /usr/libexec/warp-masque /etc/init.d/warp-masque /etc/config/warp-masque
```

LuCI 入口：**服务 → WARP MASQUE**。首次使用须阅读条款并主动点击“同意条款并注册”。配置保存在 /etc/warp-masque/config.json，含私钥和令牌，不要公开上传。

## 9. 启动、停止和端口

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

仅提供 SOCKS5：127.0.0.1:32500（固定，不可修改）。HTTP CONNECT 已取消。

查看：

```sh
ps | grep '[u]sque'
netstat -lntp 2>/dev/null | grep -F '32500'
logread -e warp-masque
```

## 10. 代理连通性测试

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

本机代理可用不代表 PassWall 外层连接防回环通过。

## 11. 从 v1.2.0 升级

```sh
cp -a /etc/config/warp-masque /tmp/warp-masque.uci.backup 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque.data.backup 2>/dev/null || true
/etc/init.d/warp-masque stop
```

校验新包后安装：

IPK：

```sh
opkg install /tmp/对应的软件包.ipk
```

APK：

```sh
apk add --allow-untrusted --upgrade /tmp/对应的软件包.apk
```

升级不得跨 target、架构或包管理器；不要删除 /etc/warp-masque 注册配置。

## 12. 完整卸载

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

确认不再需要 WARP 注册身份后，才手动删除本地配置（不可恢复）：

```sh
rm -rf /etc/warp-masque
rm -rf /var/run/warp-masque
```

PassWall 节点若曾由用户手动添加，须自行到 PassWall 页面删除。

## 13. 故障排查与安全边界

- 包格式错误：确认 opkg/IPK 或 apk/APK v3，不可混用。
- 架构错误：核对 uname -m 和构建报告 Architecture。
- target 不匹配：核对 ubus call system board，不要使用近似 target 包。
- SHA256 失败：重新下载，不要安装。
- LuCI 菜单缺失：确认 luci-base 已安装，重启 rpcd 并重新登录。
- 服务启动失败：检查注册配置、logread -e warp-masque 和 /var/run/warp-masque 日志。
- 构建成功不等于实体设备实测。PassWall 外层连接防回环未实测通过前，不要作为全网正式出口。


## 14. IPv6、DNS 与出口保护

LuCI 中的“主 DNS”和“备用 DNS”只用于 WARP 外层注册/密钥 API 引导解析。支持 IPv4 或 IPv6 地址；备用 DNS 可留空。DNS 套接字必须实际设置并读回 SO_MARK 0x4f52，失败时服务拒绝建立未保护的连接。

外层 WAN 出口由内核对目标地址分别执行 IPv4/IPv6 标记路由和普通路由查询自动识别，并验证两条路径一致、接口存在且处于 UP 状态。运行期间持续监控 QUIC 出口；路径变化或无法验证时会关闭隧道套接字并触发重连。自动化测试覆盖 IPv4/IPv6 路由差异、真实 UDP/DNS/TCP 套接字标记读回；实体路由器上的 IPv6 连通性仍需结合运营商 IPv6 和防火墙环境实测。
