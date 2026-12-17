# WARP-MASQUE 2.3.5 Universal（OpenWrt 多固件 / 多架构版）

**核心基线：WARP-MASQUE v2.3.5。** 本分支将安装入口统一为按 CPU 架构和系统包管理器选择资产，不要求用户识别 OpenWrt 衍生固件品牌。IPK/APK 仍分别构建，设备包管理器负责最终校验架构与依赖；不支持强制安装。

- 上游核心：[Diniboy1123/usque v1.5.0](https://github.com/Diniboy1123/usque/tree/v1.5.0)
- 项目仓库：[mengxianbo/WARP-MASQUE](https://github.com/mengxianbo/WARP-MASQUE)
- 开发分支：`feature/universal-v2.3.4`
- 原单架构正式版：[v2.3.4](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.4)
- 通用版正式资产发布标签：`v2.3.5-universal-r2`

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

通用安装器不判断固件品牌，只识别 CPU 架构和 opkg/apk。通用资产按 CPU 架构和包格式命名；IPK 与 APK 不可互换。设备包管理器必须接受包架构及依赖检查，否则安装器停止。

| CPU 架构 | opkg / IPK | apk / APK v3 |
|---|---:|---:|
| x86_64 | ✓ | ✓ |
| ARM64 | ✓ | ✓ |
| ARMv7 | ✓ | ✓ |

- CPU 构建目标：x86_64 = `linux/amd64`；ARM64 = `linux/arm64`；ARMv7 = `linux/arm GOARM=7`。
- ARMv5/ARMv6 不在支持范围。
- 通用安装器不要求提供固件品牌或 target/subtarget；但不同衍生固件的包架构/ABI 可能不同，最终由 opkg/apk 严格校验。不兼容时必须停止，不能强制安装。

## 3. 一键安装

通用版正式发布后，推荐执行：

```sh
wget -O /tmp/warp-masque-install.sh https://raw.githubusercontent.com/mengxianbo/WARP-MASQUE/v2.3.5-universal-r2/scripts/install-auto.sh
chmod 755 /tmp/warp-masque-install.sh
sh /tmp/warp-masque-install.sh
```

安装脚本只识别 CPU 架构与 opkg/apk，选择对应通用资产，先校验 SHA256，再由原生包管理器检查架构和依赖。无需识别固件品牌。若当前固件的包架构/ABI 不兼容，安装会停止，不会使用强制参数。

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

从 `v2.3.5-universal-r2` Release 下载与 CPU 架构和包管理器匹配的文件，并下载 `SHA256SUMS.txt`。校验：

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
- 通用发布资产按 CPU 架构和包格式构建；另运行固件兼容性构建门禁，检查衍生固件的包架构/依赖兼容性。
- 检查 IPK/APK 格式、包控制元数据、二进制 ELF 架构、LuCI Lua 语法、init/runner/guard 脚本语法。
- 每个资产生成 SHA256，并在发布前再次校验。
- 任一架构、固件任务失败或产物缺失，不发布通用版正式 Release。

## 10. 许可与安全

- 本项目 LuCI、OpenWrt 服务脚本和构建集成采用 GPL-3.0-only。
- 上游 usque 保留 MIT 许可证。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 许可证：[LICENSE](LICENSE)；第三方声明：[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
