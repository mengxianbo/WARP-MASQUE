# WARP-MASQUE 3.0.1 Universal（OpenWrt 多固件 / 多架构正式版）

**当前默认安装版本：`v3.0.1`。默认安装仓库：`mengxianbo/WARP-MASQUE`。**

本仓库是 WARP-MASQUE 官方安装与发行仓库。默认安装脚本从本仓库的 GitHub Releases 下载与设备固件系列、CPU 架构及包管理器匹配的原生安装包，并在安装前校验 SHA256。除非明确指定其他来源，否则请始终使用本仓库的安装脚本和正式版 Release。

- 正式版：[WARP-MASQUE 3.0.1 Universal](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v3.0.1)
- 默认安装仓库：[mengxianbo/WARP-MASQUE](https://github.com/mengxianbo/WARP-MASQUE)
- 安装脚本：[scripts/install-auto.sh](scripts/install-auto.sh)
- 安装包清单：[SHA256SUMS.txt（Release 附件）](https://github.com/mengxianbo/WARP-MASQUE/releases/download/v3.0.1/SHA256SUMS.txt)
- 上游核心：[Diniboy1123/usque](https://github.com/Diniboy1123/usque)

## 1. 功能与网络行为

- SOCKS5-only，固定监听地址：`127.0.0.1:32500`；不提供 HTTP CONNECT。
- 使用 MASQUE/QUIC，不创建 TUN，不接管系统默认路由。
- 不修改 DHCP、LAN 网关、用户网络拓扑或 PassWall 节点。
- 外层 TCP、UDP/QUIC 和 DNS socket 使用 `SO_MARK=0x4f52`。
- SO_MARK 设置及真实内核 socket 标记验证失败时拒绝连接，不降级为未标记连接。
- 保留 PassWall 外层连接防回环 guard。
- IPv4/IPv6 路径保持项目实现的原有行为。
- 设备注册由用户在 LuCI 主动点击“同意条款并注册”；安装不会自动注册。
- 安装后服务默认关闭；LuCI 服务开关控制运行状态及开机自启。

## 2. 正式版支持范围

3.0.1 Universal 本次正式 Release 共包含 **26 个安装包**：6 个官方 OpenWrt SDK 包，以及 20 个七固件原生构建包。

| 固件系列 | x86_64 | ARM64 | ARMv7 |
|---|---:|---:|---:|
| OpenWrt 24.10 | ✓ | ✓ | ✓ |
| OpenWrt 25.12 | ✓ | ✓ | ✓ |
| ImmortalWrt | ✓ | ✓ | ✓ |
| LEDE | ✓ | ✓ | ✓ |
| iStoreOS | ✓ | ✓ | ✓ |
| KWRT | ✓ | ✓ | ✓ |
| X-WRT | **本次未提供** | ✓ | ✓ |

**重要：X-WRT / x86_64 不包含在 3.0.1 本次正式版中。** X-WRT 的 ARM64、ARMv7 包已包含。不要尝试用其他固件的包替代。

此外，Release 提供 6 个官方 SDK 通用架构包（x86_64、ARM64、ARMv7 各 IPK/APK 一个）。具体包名请以 Release 附件列表为准。

- x86_64 对应 `linux/amd64`。
- ARM64 对应 `linux/arm64`。
- ARMv7 对应 `linux/arm GOARM=7`。
- ARMv5/ARMv6 不在支持范围。
- IPK 与 APK 不可互换；必须与设备实际包管理器匹配。
- 安装器会拒绝无法识别或没有匹配资产的设备，不使用强制架构或强制依赖参数。

## 3. 默认一键安装（推荐）

在 OpenWrt / ImmortalWrt 等目标设备 SSH 终端中，以 root 执行：

```sh
wget -O /tmp/warp-masque-install.sh https://raw.githubusercontent.com/mengxianbo/WARP-MASQUE/main/scripts/install-auto.sh
chmod 755 /tmp/warp-masque-install.sh
sh /tmp/warp-masque-install.sh
```

以上命令即为本项目的**默认安装方式**：脚本固定从 `mengxianbo/WARP-MASQUE` 仓库的 `v3.0.1` 正式 Release 获取安装包及 SHA256 清单。

安装脚本自动执行以下步骤：

1. 读取 `/etc/openwrt_release`，识别固件系列。
2. 使用 `uname -m` 识别 CPU 架构。
3. 检测系统使用 `opkg`（IPK）还是 `apk`（APK）。
4. 生成与固件、架构和包管理器匹配的资产文件名。
5. 从本仓库的 `v3.0.1` Release 下载 `SHA256SUMS.txt` 和对应安装包。
6. 对安装包执行 SHA256 校验；校验失败立即停止。
7. 更新软件包索引、安装所需依赖，再安装 WARP-MASQUE。
8. 输出 LuCI 入口及首次使用提示。

如果系统识别失败，脚本会停止，不会猜测固件类型，也不会强制安装。

### 衍生固件手动指定系列

如果衍生固件的系统标识无法自动识别，可在确认真实固件来源后指定系列：

```sh
WARP_MASQUE_FIRMWARE=lede sh /tmp/warp-masque-install.sh
```

支持值：

```text
openwrt-24.10
openwrt-25.12
immortalwrt
lede
istoreos
kwrt
x-wrt
```

该变量只覆盖固件系列识别，不会跳过 CPU 架构、包管理器、安装包存在性或 SHA256 检查。指定 `x-wrt` 的 x86_64 设备仍会因本次 Release 没有对应资产而停止安装。

## 4. 安装前检查设备信息

需要排查兼容性时执行：

```sh
cat /etc/openwrt_release
ubus call system board
uname -m
opkg print-architecture 2>/dev/null || true
command -v opkg || true
command -v apk || true
```

请确认固件系列、CPU 架构和包管理器。不要仅凭设备名称或 CPU 位数选择安装包。

## 5. 手动下载与安装

打开 [v3.0.1 Universal Release](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v3.0.1)，下载与设备匹配的安装包，同时下载 `SHA256SUMS.txt`。

在安装包和校验文件所在目录执行（将文件名替换为实际下载的完整文件名）：

```sh
sha256sum -c SHA256SUMS.txt
```

如果只想校验单个文件：

```sh
grep '完整安装包文件名' SHA256SUMS.txt | sha256sum -c -
```

IPK / opkg 设备：

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./对应的安装包.ipk
```

APK v3 / apk-tools 设备：

```sh
apk update
apk add ca-bundle ip-full luci-base
apk add --allow-untrusted ./对应的安装包.apk
```

不要在 APK 系统安装 IPK，也不要在 opkg 系统安装 APK。禁止使用 `--force-depends`、`--force-architecture`，禁止将 IPK 改名为 APK。

## 6. 首次使用

1. 登录 OpenWrt LuCI 管理页面。
2. 进入 **服务 → WARP MASQUE**。
3. 点击“同意条款并注册”，主动完成 Cloudflare 设备注册。
4. 刷新页面，确认注册状态正常。
5. 手动开启服务开关，启动代理并启用开机自启。
6. 不再使用时关闭服务开关；服务停止且开机自启关闭。

SOCKS5 固定地址：

```text
socks5h://127.0.0.1:32500
```

安装过程不会自动注册设备，也不会自动启用代理。

## 7. 运行状态与连通性检查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

通过 SOCKS5 测试访问：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

检查带标记的路由查询：

```sh
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

CI 构建成功不等于实体设备 WAN 路径验收完成。若与 PassWall 联动，请在目标设备验证实际出口、TCP/UDP 行为和防回环。

## 8. 升级

升级前备份配置和设备注册数据：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从 [正式 Release](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v3.0.1) 下载与设备匹配的新包，校验 SHA256 后执行：

```sh
# IPK
opkg install ./对应的安装包.ipk

# APK v3
apk add --allow-untrusted ./对应的安装包.apk
```

不要删除 `/etc/warp-masque/config.json`，其中保存设备注册凭据。

## 9. 卸载

IPK：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
opkg remove warp-masque
```

APK v3：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
apk del warp-masque
```

默认保留设备注册凭据。确认不再需要后才手动清理：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果曾手动将 SOCKS5 添加到 PassWall，请自行删除对应节点；插件不会自动修改 PassWall。

## 10. 正式版资产与校验

本次 3.0.1 Release 共 **32 个附件**：

- 26 个安装包：6 个官方 SDK 包 + 20 个固件原生包。
- 6 个文档/校验资产：构建矩阵报告、安装说明、许可证、README、SHA256 清单及第三方声明。

每个安装包均纳入 `SHA256SUMS.txt`。下载后应先校验，再安装。

- [GitHub Releases](https://github.com/mengxianbo/WARP-MASQUE/releases)
- [v3.0.1 下载页](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v3.0.1)
- [安装器源码](scripts/install-auto.sh)

## 11. 许可与安全

- 本项目 LuCI、OpenWrt 服务脚本和构建集成采用 GPL-3.0-only。
- 上游 usque 保留其 MIT 许可证。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 许可证：[LICENSE](LICENSE)；第三方声明：[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
