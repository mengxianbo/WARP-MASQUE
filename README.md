# WARP-MASQUE 2.3.2（OpenWrt 24.10.8 x86/64）

**当前开发目标：OpenWrt 24.10.8 r29233-443ec4032a，x86_64，IPK。**

本分支：`feature/openrung-production-logic`。当前开发聚焦单一固件目标，不提供 ARM、多固件矩阵或 OpenWrt 25.12 包。没有经过成功构建和校验的产物，不会冒充正式 Release。

- 上游核心：[Diniboy1123/usque v1.5.0](https://github.com/Diniboy1123/usque/tree/v1.5.0)
- 本项目：[mengxianbo/WARP-MASQUE](https://github.com/mengxianbo/WARP-MASQUE)
- 当前构建工作流：[OpenWrt 24.10.8 x86_64 Actions](https://github.com/mengxianbo/WARP-MASQUE/actions/workflows/build.yml)
- 安装、升级、卸载说明：本 README 下方“安装与使用”
- 许可证：[LICENSE](LICENSE)；第三方声明：[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)

> **构建与发布状态：** OpenWrt 24.10.8 x86_64 构建已通过：[Run #48049630683](https://github.com/mengxianbo/WARP-MASQUE/actions/runs/48049630683)。正式版本 [v2.3.2](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2) 已发布，Release 附件包含核心 IPK。CI 成功不等于实体路由器 WAN 出口与 PassWall 隔离已完成实机验收。

## 1. 功能说明

WARP-MASQUE 基于 usque v1.5.0，为 OpenWrt 提供 Cloudflare WARP MASQUE 代理，并保留中文 LuCI 管理界面。

- 仅提供 SOCKS5 代理：固定监听 `127.0.0.1:32500`，不可修改。
- 不提供 HTTP CONNECT 服务。
- 使用进程内网络栈和 MASQUE/QUIC；不创建 TUN 网卡。
- 不接管 LAN 默认路由，不修改系统默认路由、DHCP、LAN 网关或用户网络拓扑。
- 不自动添加、删除或修改 PassWall 节点，不自动暂停 PassWall。
- 不自动注册、不自动接受 Cloudflare 条款、不自动启动代理。
- 设备注册必须由用户进入 LuCI 后主动点击“同意条款并注册”。

## 2. 中文 LuCI 管理界面

安装后进入：**LuCI → 服务 → WARP MASQUE**。

界面及主要项目为中文：

| 页面项目 | 功能说明 |
|---|---|
| 当前状态 | 显示设备注册状态、代理服务状态及可用的最近注册日志 |
| 设备注册 | 点击“同意条款并注册”，由用户主动发起 Cloudflare 注册 |
| 代理服务开关 | 即时启动或停止唯一的 SOCKS5 代理 |
| 开机自动启动 | 独立控制路由器启动时是否运行代理；默认关闭 |
| SOCKS5 监听地址 | 固定 `127.0.0.1:32500`，只读，不可修改 |
| 主 DNS / 备用 DNS | WARP 外层注册与密钥 API 使用的引导 DNS，默认 `1.1.1.1` / `8.8.8.8`；支持 IPv4/IPv6 |
| 网络出口 | 自动查询内核 IPv4/IPv6 标记路由并验证 WAN 路径，无需手动选择主路由或旁路由模式 |
| 日志等级 | debug / info / warn / error |

**注册安全：** 点击注册即表示用户同意注册时适用的 Cloudflare 服务条款。程序使用 usque v1.5.0 的 `--accept-tos` 参数执行非交互注册。若已有设备配置，程序拒绝重复覆盖，以保护现有密钥和账户信息。

注册配置位于 `/etc/warp-masque/config.json`，包含敏感凭据，请勿公开上传或粘贴到公共日志。

## 3. OpenRung 生产隔离逻辑移植

本项目保留 usque 的 MASQUE 传输方式，将 OpenRung 的外层连接隔离思路移植到 WARP-MASQUE：

### 3.1 外层 socket 标记

- 固定使用 `SO_MARK=0x4f52`。
- 对外层 TCP、UDP/QUIC 和独立 DNS socket 设置标记。
- 设置后读取真实内核 socket 的 `SO_MARK`；设置失败、读取失败或数值不匹配时拒绝连接。
- 不允许在标记失败后回退为普通未标记连接。

### 3.2 自动识别并验证 WAN 出口

- 对目标地址查询内核的标记路由：`ip route get <目标地址> mark 0x4f52`。
- 同时查询相同目标的普通系统路由。
- 比较两条路由的出口设备、网关和源地址；路径不一致或无法查询时拒绝建立连接。
- 检查识别出的网络接口存在且处于 UP 状态。
- 外层 socket 绑定到已识别的设备，并读取内核 `SO_BINDTODEVICE` 值进行验证。
- QUIC 隧道运行期间持续检查出口路径；检测到 WAN 路由变化或无法验证时关闭旧 QUIC socket，由隧道重连流程重新识别出口。

### 3.3 PassWall 防回环

- 使用固定标记 `0x4f52` 识别 WARP-MASQUE 外层流量。
- 在受支持的 fw4 `inet passwall` OUTPUT 链中维护标记放行规则。
- 规则带有本项目专属 comment，重复执行保持幂等；停止服务时只清理本项目创建的规则。
- PassWall 已启用但必要表/链不存在、规则无法安装或验证失败时，拒绝启动或终止受保护代理进程。

**重要边界：** CI 回归测试通过不等于实体设备 WAN 抓包验收完成。必须在目标 OpenWrt 设备上验证实际 WAN 接口、网关、源地址、出口 IP，以及 PassWall 开启时外层流量没有被再次代理。未完成设备验收前，不应将其作为全网正式出口。

## 4. 适用固件与软件包

| 项目 | 固定目标 |
|---|---|
| 固件 | OpenWrt 24.10.8 |
| 版本标识 | r29233-443ec4032a |
| Target | x86/64 |
| CPU 架构 | x86_64 |
| 包格式 | IPK / opkg |
| 包名 | `warp-masque_2.3.2-1_x86_64.ipk` |
| 运行依赖 | `ca-bundle`、`ip-full`、`luci-base` |

本项目当前分支不生成 ARM、APK v3、OpenWrt 25.12 或其他衍生固件包。不要将本 IPK 安装到不同 CPU 架构或不同包管理器的固件。

## 5. 正式版下载

正式版：**v2.3.2**（OpenWrt 24.10.8 r29233-443ec4032a / x86_64）。

- Release 页面：[WARP-MASQUE v2.3.2](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)
- 核心安装包：[`warp-masque_2.3.2-1_x86_64.ipk`](https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk)
- SHA256：`请使用 Release 中的 SHA256SUMS.txt 校验（命令见下方）`

当前正式版的中文 LuCI 管理界面已经直接包含在核心 IPK 中，不需要另装中文语言包。此版本只适用于指定的 OpenWrt 24.10.8 x86_64 固件，不适用于 ARM 或其他架构。

## 6. 安装命令

### 6.1 检查设备

SSH 登录 OpenWrt，先确认固件版本与 CPU 架构：

```sh
cat /etc/openwrt_release
uname -m
opkg print-architecture
```

目标应为 OpenWrt **24.10.8**、x86/64，且 `uname -m` 输出 `x86_64`。如果版本或架构不符，请不要继续安装。

### 6.2 下载并校验安装包

在路由器 SSH 终端直接执行：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
 SHA256SUMS.txt | sha256sum -c -
```

校验结果必须显示 `OK`。如果下载失败或校验不通过，请停止安装，从 [Release 页面](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.2)重新下载，不要安装损坏或来源不明的 IPK。

### 6.3 安装依赖与插件

```sh
opkg update
opkg install ca-bundle ip-full luci-base
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

安装完成后，确认服务脚本和主程序存在：

```sh
test -x /etc/init.d/warp-masque && echo "服务脚本正常"
test -x /usr/libexec/warp-masque && echo "管理程序正常"
test -x /usr/bin/usque && echo "usque 程序正常"
```

安装只部署程序和 LuCI 页面，不会自动注册 Cloudflare 设备，也不会自动启动代理或修改系统默认路由。

### 6.4 通过电脑上传安装（可选）

如果路由器不能直接下载 GitHub Release，可先在电脑下载 IPK，再通过 SCP 上传：

```sh
scp warp-masque_2.3.2-1_x86_64.ipk root@路由器IP:/tmp/
```

随后在路由器 SSH 中执行：

```sh
cd /tmp
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.2-1_x86_64.ipk
```

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认 SOCKS5 监听地址固定为 `127.0.0.1:32500`。
6. 用户确认后再点击 **启动代理**。

注册成功不会自动启动代理；安装完成也不会自动注册或启动。

## 8. 启动、停止与开机启动

启动并设置开机启动：

```sh
/etc/init.d/warp-masque enable
uci set warp-masque.main.enabled='1'
uci commit warp-masque
/etc/init.d/warp-masque start
```

停止代理：

```sh
/etc/init.d/warp-masque stop
```

取消开机启动并关闭配置开关：

```sh
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0'
uci commit warp-masque
```

## 9. 代理测试

在路由器上测试 SOCKS5：

```sh
curl -v -x socks5h://127.0.0.1:32500 https://www.cloudflare.com/cdn-cgi/trace
```

此测试只检查本机 SOCKS5 是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

## 10. 状态与日志排查

```sh
/usr/libexec/warp-masque status
/etc/init.d/warp-masque status
ps | grep '[u]sque'
logread -e warp-masque
logread -e warp-masque-passwall-guard
```

检查内核对某个目标地址的普通路由和标记路由：

```sh
ip -4 route get 1.1.1.1
ip -4 route get 1.1.1.1 mark 0x4f52
ip -6 route get 2606:4700:4700::1111
ip -6 route get 2606:4700:4700::1111 mark 0x4f52
```

目标地址应替换为实际 WARP 外层连接的远端地址。两种查询结果应指向预期的同一出口路径；实际设备还应结合接口抓包和 WAN 出口 IP 验证。

常见问题：

- **LuCI 菜单没有出现：** 检查 `luci-base` 是否安装，刷新页面或重启 rpcd。
- **设备尚未注册：** 在 LuCI 页面主动点击注册，检查页面状态和注册日志。
- **服务启动失败：** 检查设备配置文件、`logread -e warp-masque` 和 PassWall guard 日志。
- **PassWall 隔离失败：** 检查 fw4 nft 表/链是否存在、PassWall 版本及 guard 日志；程序应 fail closed，不要手工删除用户现有规则。
- **WAN 路径不一致：** 检查默认路由、策略路由、接口状态和目标地址路由；程序不会擅自改写系统默认路由来“修复”路径。
- **代理可连接但出口不符合预期：** 不要继续作为正式出口使用；应检查实际 socket 标记、接口绑定和 WAN 抓包。

## 11. 升级

升级到后续正式版本前，建议先备份配置与设备注册数据。以下备份命令会将文件复制到 `/tmp`：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

从对应版本的 GitHub Release 下载与当前固件架构匹配的 IPK，先核对该版本 Release 页面公布的 SHA256，再安装新包。例如升级到 v2.3.2：

```sh
cd /tmp
wget -O warp-masque_2.3.2-1_x86_64.ipk \
  https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/warp-masque_2.3.2-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.2/SHA256SUMS.txt
grep 'warp-masque_2.3.2-1_x86_64.ipk$' SHA256SUMS.txt | sha256sum -c -
opkg install /tmp/warp-masque_2.3.2-1_x86_64.ipk
```

升级时不要先删除 `/etc/warp-masque/config.json`，该文件保存设备注册凭据。升级完成后进入 LuCI 检查状态，再由用户决定是否启动代理。

## 12. 卸载

先停止服务、取消开机启动，再卸载软件包：

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

卸载后检查软件包是否已移除：

```sh
opkg list-installed | grep '^warp-masque ' || echo "warp-masque 已卸载"
```

**默认保留设备注册数据和配置文件**，以免误删 Cloudflare 设备凭据。确认以后不再需要这些数据、并且希望彻底清理时，再执行：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5 代理添加到 PassWall，需自行在 PassWall 页面删除对应节点；本插件不会自动修改 PassWall 节点或规则。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。


## 14. IPv6、DNS 与固定代理端口

本版本只保留 SOCKS5 `127.0.0.1:32500`，不再启动 HTTP CONNECT。监听地址与端口在界面中只读固定。外层 UDP/QUIC、TCP 与 DNS 套接字均要求设置并读取验证 SO_MARK `0x4f52`；IPv6 UDP、TCP、DNS 以及 IPv6 策略路由差异已加入自动化回归测试。主 DNS 与备用 DNS 通过独立标记套接字访问，备用地址可留空。自动识别 WAN 出口时分别查询 IPv4/IPv6 的标记路由和普通路由，路径不一致或接口不可用时 fail closed。
