# WARP-MASQUE 2.3.4（OpenWrt 24.10.8 x86_64）

**正式版目标：OpenWrt 24.10.8 r29233-443ec4032a / x86_64 / IPK。**

- 上游核心：[Diniboy1123/usque v1.5.0](https://github.com/Diniboy1123/usque/tree/v1.5.0)
- 项目仓库：[mengxianbo/WARP-MASQUE](https://github.com/mengxianbo/WARP-MASQUE)
- 构建工作流：[GitHub Actions](https://github.com/mengxianbo/WARP-MASQUE/actions/workflows/build.yml)
- 正式版页面：[WARP-MASQUE v2.3.4](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.4)

> v2.3.4 是本轮 SOCKS5-only / IPv6 回归改造后的正式版本。旧版 v2.3.1 保留不覆盖。构建通过后将发布 IPK 安装包与 SHA256SUMS.txt 校验文件；发布完成前请勿使用下方 v2.3.4 下载链接。

## 1. 功能与边界

- 只提供 SOCKS5：固定监听 `127.0.0.1:32500`，界面只读，不可修改。
- 完全移除 HTTP CONNECT 监听。
- 使用进程内网络栈和 MASQUE/QUIC，不创建 TUN 网卡。
- 不接管 LAN 默认路由，不修改 DHCP、LAN 网关或用户网络拓扑。
- 不自动添加、删除或修改 PassWall 节点。
- 不自动注册 Cloudflare 设备、不自动接受条款；服务默认关闭，由用户通过 LuCI 开关手动控制运行和开机自启。
- 设备注册由用户在 LuCI 中主动点击“同意条款并注册”。

## 2. LuCI 管理界面

安装后进入 **LuCI → 服务 → WARP MASQUE**。

| 页面项目 | 功能 |
|---|---|
| 当前状态 | 显示注册状态和代理运行状态 |
| 设备注册 | 用户主动同意条款并注册 |
| WARP-MASQUE 服务开关 | 可点击勾选开启/取消勾选关闭；同步控制即时运行状态和开机自启 |
| SOCKS5 监听地址 | 固定 `127.0.0.1:32500` |
| 主 DNS / 备用 DNS | WARP 外层注册和密钥 API 的引导 DNS，支持 IPv4/IPv6 |
| 日志等级 | debug / info / warn / error |

注册配置保存在 `/etc/warp-masque/config.json`，包含敏感凭据，请勿公开分享。

## 3. IPv4/IPv6 与 PassWall 隔离

- 外层 TCP、UDP/QUIC 和 DNS socket 使用固定 `SO_MARK=0x4f52`。
- 设置后读取真实内核 socket 的 SO_MARK；设置或验证失败时拒绝连接，不回退到未标记连接。
- 自动比较普通路由与标记路由的出口设备、网关和源地址；路径不一致或无法验证时 fail closed。
- IPv6 UDP、TCP、DNS socket 标记和 IPv6 策略路由差异已加入自动化回归测试。
- 保留 PassWall 外层连接防回环逻辑；隔离规则异常时拒绝启动受保护代理进程。

**注意：** CI 成功不等于实体路由器 WAN 出口验收完成。仍需在目标设备验证实际 WAN 接口、网关、源地址、出口 IP，并确认 PassWall 开启时外层流量没有被再次代理。未完成实机验收前，不要把它作为全网默认出口。

## 4. 支持范围

| 项目 | 目标 |
|---|---|
| 固件 | OpenWrt 24.10.8 |
| 版本标识 | r29233-443ec4032a |
| Target | x86/64 |
| CPU | x86_64 |
| 包格式 | IPK / opkg |
| 安装包 | `warp-masque_2.3.4-1_x86_64.ipk` |
| 依赖 | `ca-bundle`、`ip-full`、`luci-base` |

不要将此 IPK 安装到 ARM、OpenWrt 25.12/APK 或其他架构/包管理器的固件。

## 5. 正式版下载

- Release：[v2.3.4 下载页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.4)
- IPK：[`warp-masque_2.3.4-1_x86_64.ipk`](https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.4/warp-masque_2.3.4-1_x86_64.ipk)
- 校验文件：[`SHA256SUMS.txt`](https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.4/SHA256SUMS.txt)

## 6. 安装命令

### 6.0 默认安装源（一键安装）

默认安装仓库固定为 **mengxianbo/WARP-MASQUE**。以下命令从该仓库 main 分支获取安装脚本；安装脚本固定下载本仓库 v2.3.4 Release 的 IPK，并先执行 SHA256 校验再安装：

```sh
wget -O /tmp/warp-masque-install.sh https://raw.githubusercontent.com/mengxianbo/WARP-MASQUE/main/scripts/install-auto.sh
chmod 755 /tmp/warp-masque-install.sh
sh /tmp/warp-masque-install.sh
```

脚本仅支持本文标明的 OpenWrt 24.10.8 x86/64 IPK 目标；固件版本、target、CPU 架构或包管理器不匹配时会停止，不会强制安装。

### 6.1 确认固件

SSH 登录路由器执行：

```sh
cat /etc/openwrt_release
uname -m
opkg print-architecture
```

确认固件为 OpenWrt 24.10.8 x86/64，且 `uname -m` 为 `x86_64`。

### 6.2 下载并校验

```sh
cd /tmp
wget -O warp-masque_2.3.4-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.4/warp-masque_2.3.4-1_x86_64.ipk
wget -O SHA256SUMS.txt \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.4/SHA256SUMS.txt
grep 'warp-masque_2.3.4-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
```

必须显示 `OK` 才能继续。

### 6.3 安装

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.4-1_x86_64.ipk
```

检查安装文件：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装不会自动注册设备，服务默认关闭；由 LuCI 服务开关控制运行和开机自启。

### 6.4 电脑下载后上传（可选）

电脑下载 IPK 后执行：

```sh
scp warp-masque_2.3.4-1_x86_64.ipk root@路由器IP:/tmp/
```

路由器 SSH 执行校验和安装：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.4/SHA256SUMS.txt
grep 'warp-masque_2.3.4-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.4-1_x86_64.ipk
```

## 7. 首次使用与服务控制

1. 登录 LuCI，打开 **服务 → WARP MASQUE**。
2. 点击“同意条款并注册”，主动完成 Cloudflare 设备注册。
3. 刷新页面确认设备已注册。
4. 勾选 LuCI 中的“WARP-MASQUE 服务开关”，启动代理并启用开机自启。
5. 不使用时取消勾选，服务立即停止且开机自启关闭。SOCKS5 地址固定为 `127.0.0.1:32500`。

命令行启动、停止和开机启动：

```sh
# 启动并设置开机启动
/etc/init.d/warp-masque enable
/etc/init.d/warp-masque start

# 停止服务
/etc/init.d/warp-masque stop

# 如需手动取消开机启动，可执行以下命令（默认不需要）
# /etc/init.d/warp-masque disable
```

## 8. 代理与路由检查

SOCKS5 连通性测试：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

查看状态和日志：

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

应使用实际 WARP 外层远端地址进行检查。单次 curl 成功不代表 WAN 路径和 PassWall 隔离已通过实机验收。

## 9. 升级命令

升级前备份 UCI 配置和设备注册数据：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

下载、校验并升级到 v2.3.4：

```sh
cd /tmp
wget -O warp-masque_2.3.4-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.4/warp-masque_2.3.4-1_x86_64.ipk
wget -O SHA256SUMS.txt \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.4/SHA256SUMS.txt
grep 'warp-masque_2.3.4-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.4-1_x86_64.ipk
```

不要在升级前删除 `/etc/warp-masque/config.json`，其中保存设备注册凭据。升级会保留现有服务开关配置；进入 LuCI 可随时勾选或取消勾选控制服务。

## 10. 卸载命令

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

确认软件包已卸载：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册凭据和配置文件。** 确认不再需要并希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果曾手动将 SOCKS5 添加到 PassWall，请在 PassWall 页面自行删除对应节点；本插件不会自动修改 PassWall 节点。

## 11. 安全与许可

- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 上游 usque 保留其 MIT 许可证。
- 许可证：[LICENSE](LICENSE)；第三方声明：[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
