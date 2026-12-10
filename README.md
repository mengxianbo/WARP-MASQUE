# WARP-MASQUE 2.3.5 Universal（OpenWrt 多固件 / 多架构版）

**核心基线：WARP-MASQUE v2.3.5。** 本分支将原先仅面向 OpenWrt 24.10.8 x86_64 的单一 IPK，扩展为按固件来源、CPU 架构和系统包管理器分别原生构建的软件包。代理核心、LuCI 操作逻辑和网络隔离设计不因通用化而改变。

- 上游核心：[Diniboy1123/usque v1.5.0](https://github.com/Diniboy1123/usque/tree/v1.5.0)
- 项目仓库：[mengxianbo/WARP-MASQUE](https://github.com/mengxianbo/WARP-MASQUE)
- 开发分支：`feature/universal-v2.3.4`
- 原单架构正式版：[v2.3.4](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.4)
- 通用版正式资产发布标签：`v2.3.5-universal`

## 1. 功能保持不变

- SOCKS5-only，固定监听 `127.0.0.1:32500`；不提供 HTTP CONNECT。
- 使用 MASQUE/QUIC，不创建 TUN，不接管系统默认路由。
- 不修改 DHCP、LAN 网关、用户网络拓扑或 PassWall 节点。
- 外层 TCP、UDP/QUIC 和 DNS socket 使用 `SO_MARK=0x4f52`。
- SO_MARK 设置及真实内核 socket 标记验证失败时拒绝连接，不降级为未标记连接。
- 保留 PassWall 外层连接防回环 guard。
- IPv4/IPv6 路径保持原版行为。
- 设备注册仍由用户在 LuCI 主动点击“同意条款并注册”；安装不会自动注册。
- LuCI 服务开关保持手动控制；安装后默认关闭，开启/关闭同步控制服务运行和开机自启。

## 2. 通用构建支持矩阵

通用版按每个固件自己的 buildroot 和包管理器构建，不跨包格式改名或强制安装。

| 固件 | x86_64 | ARM64 | ARMv7 | 包格式 |
|---|---:|---:|---:|---|
| OpenWrt 24.10 | ✓ | ✓ | ✓ | IPK |
| OpenWrt 25.12 | ✓ | ✓ | ✓ | APK v3 |
| ImmortalWrt | ✓ | ✓ | ✓ | 以构建元数据为准 |
| LEDE | ✓ | ✓ | ✓ | 以构建元数据为准 |
| iStoreOS | ✓ | ✓ | ✓ | 以构建元数据为准 |
| KWRT | ✓ | ✓ | ✓ | 以构建元数据为准 |
| X-WRT | ✓ | ✓ | ✓ | 以构建元数据为准 |

- CPU 构建目标：x86_64 = `linux/amd64`；ARM64 = `linux/arm64`；ARMv7 = `linux/arm GOARM=7`。
- ARMv5/ARMv6 不在支持范围。
- 七固件通用矩阵以 x86/64、armsr/armv8、armsr/armv7 为原生构建目标；安装时仍须由 opkg/apk 核验软件包架构。不能匹配设备软件源架构的设备必须停止安装，不得使用强制参数。
- 额外官方 OpenWrt target 专用包见 [ARM-COMPATIBILITY.md](ARM-COMPATIBILITY.md)。必须按设备 target/subtarget 选择，不可仅凭 CPU 位数选择。

## 3. 一键安装

通用版正式发布后，推荐执行：

```sh
wget -O /tmp/warp-masque-install.sh https://raw.githubusercontent.com/mengxianbo/WARP-MASQUE/v2.3.5-universal/scripts/install-auto.sh
chmod 755 /tmp/warp-masque-install.sh
sh /tmp/warp-masque-install.sh
```

安装脚本自动识别固件来源、CPU 架构和 opkg/apk，选择对应资产，先校验 SHA256，再安装依赖和插件。无法识别或没有匹配资产时会停止，不会强制安装。

若衍生固件的发行版标识无法自动识别，可先确认真实固件来源，再显式指定系列，例如：

```sh
WARP_MASQUE_FIRMWARE=lede sh /tmp/warp-masque-install.sh
```

允许值：`openwrt-24.10`、`openwrt-25.12`、`immortalwrt`、`lede`、`istoreos`、`kwrt`、`x-wrt`。该参数只覆盖固件系列识别，不会跳过 CPU、包管理器或软件包架构检查。

**核心版本说明：** 本版随包提供的上游核心为 `usque v1.5.0`，不是上游最新版本。本文档与安装脚本固定使用 `v2.3.5-universal` Release 资产；原 `v2.3.4` 仍为独立的 x86_64 专用版本。

## 4. 手动安装

先查看设备信息：

```sh
cat /etc/openwrt_release
ubus call system board
uname -m
opkg print-architecture 2>/dev/null || true
command -v opkg || true
command -v apk || true
```

从 `v2.3.5-universal` Release 下载与固件、架构、包管理器完全匹配的文件，并下载 `SHA256SUMS.txt`。校验：

```sh
grep '完整安装包文件名' SHA256SUMS.txt | sha256sum -c -
```

IPK / opkg：

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./对应的安装包.ipk
```

APK v3 / apk-tools：

```sh
apk update
apk add ca-bundle ip-full luci-base
apk add --allow-untrusted ./对应的安装包.apk
```

只允许安装与当前系统包管理器匹配的格式。禁止用 `--force-depends`、`--force-architecture` 或将 IPK 改名为 APK。

## 5. 首次使用

1. 登录 LuCI，进入 **服务 → WARP MASQUE**。
2. 点击“同意条款并注册”，主动完成 Cloudflare 设备注册。
3. 刷新页面确认注册成功。
4. 勾选服务开关启动代理并启用开机自启。
5. 不使用时取消勾选，服务停止且开机自启关闭。

SOCKS5 固定地址：`127.0.0.1:32500`。

## 6. 检查代理

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
logread -e warp-masque
logread -e warp-masque-passwall-guard
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

检查标记路由：

```sh
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

CI 构建成功不等于实体设备 WAN 路径验收完成。PassWall 开启时仍须在目标设备验证实际出口和防回环。

## 7. 升级

升级前备份配置和设备注册数据：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

下载与当前固件、架构和包管理器匹配的新版本资产，校验 SHA256 后执行对应升级：

```sh
# IPK
opkg install ./对应的安装包.ipk

# APK v3
apk add --allow-untrusted ./对应的安装包.apk
```

不要删除 `/etc/warp-masque/config.json`，其中保存设备注册凭据。

## 8. 卸载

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

默认保留设备注册凭据。确认不再需要时才手动清理：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果曾手动将 SOCKS5 添加到 PassWall，请自行删除对应节点；插件不会自动修改 PassWall。

## 9. 构建与发布门禁

- 每个 CPU 架构独立交叉编译 usque。
- 每个固件使用自己的原生 buildroot/SDK 和包管理器。
- 检查 IPK/APK 格式、包控制元数据、二进制 ELF 架构、LuCI Lua 语法、init/runner/guard 脚本语法。
- 每个资产生成 SHA256，并在发布前再次校验。
- 任一架构、固件任务失败或产物缺失，不发布通用版正式 Release。

## 10. 许可与安全

- 本项目 LuCI、OpenWrt 服务脚本和构建集成采用 GPL-3.0-only。
- 上游 usque 保留 MIT 许可证。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 许可证：[LICENSE](LICENSE)；第三方声明：[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
