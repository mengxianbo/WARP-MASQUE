# WARP-MASQUE 1.3.0-r1（OpenWrt 24.10.8 x86/64）

**当前开发目标：OpenWrt 24.10.8 r29233-443ec4032a，x86_64，IPK。**

本分支：`feature/openrung-production-logic`。当前开发聚焦单一固件目标，不提供 ARM、多固件矩阵或 OpenWrt 25.12 包。没有经过成功构建和校验的产物，不会冒充正式 Release。

- 上游核心：[Diniboy1123/usque v1.5.0](https://github.com/Diniboy1123/usque/tree/v1.5.0)
- 本项目：[mengxianbo/WARP-MASQUE](https://github.com/mengxianbo/WARP-MASQUE)
- 当前构建工作流：[OpenWrt 24.10.8 x86_64 Actions](https://github.com/mengxianbo/WARP-MASQUE/actions/workflows/build.yml)
- 安装、升级、卸载说明：本 README 下方“安装与使用”
- 许可证：[LICENSE](LICENSE)；第三方声明：[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)

> **构建状态说明：** 此分支此前已有一次 x86_64 IPK 构建成功记录（[Run #48042854237](https://github.com/mengxianbo/WARP-MASQUE/actions/runs/48042854237)）。后续加入 WAN 出口路由核验和运行时 WAN 变化监控后，最新构建为 [Run #48048433788](https://github.com/mengxianbo/WARP-MASQUE/actions/runs/48048433788)，其中 Go 与 PassWall 回归测试已通过，SDK/IPK 阶段仍须以该 Actions 最终结果为准。旧构建成功不等于最新提交已构建成功，也不等于实体路由器验收完成。

## 1. 功能说明

WARP-MASQUE 基于 usque v1.5.0，为 OpenWrt 提供 Cloudflare WARP MASQUE 代理，并保留中文 LuCI 管理界面。

- SOCKS5 代理：默认监听 `127.0.0.1:32500`
- HTTP CONNECT 代理：默认监听 `127.0.0.1:32511`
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
| 启动代理 | 启动 SOCKS5 与 HTTP CONNECT 两个本机代理进程 |
| 停止服务 | 停止代理服务 |
| 开机启用代理 | 控制是否在路由器启动时运行代理；默认关闭 |
| 网络出口模式 / WAN 逻辑接口名称 | 兼容保留的配置项；当前外层出口实际由内核路由自动识别，不能把手工填写的接口名称当作已强制绑定的证明 |
| 代理监听地址 | 默认 `127.0.0.1`，建议保持仅本机访问 |
| SOCKS5 端口 | 默认 `32500` |
| HTTP CONNECT 端口 | 默认 `32511` |
| 外层独立 DNS | Cloudflare 注册与密钥 API 使用的引导 DNS，默认 `1.1.1.1 8.8.8.8` |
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
| 包名 | `warp-masque_1.3.0-1_x86_64.ipk` |
| 运行依赖 | `ca-bundle`、`ip-full`、`luci-base` |

本项目当前分支不生成 ARM、APK v3、OpenWrt 25.12 或其他衍生固件包。不要将本 IPK 安装到不同 CPU 架构或不同包管理器的固件。

## 5. 下载构建产物

当对应 GitHub Actions 运行显示 **成功（绿色 Success）** 后：

1. 打开本仓库 Actions 页面。
2. 进入名称为 **Build WARP-MASQUE - OpenWrt 24.10.8 x86_64** 的成功运行。
3. 在页面底部 Artifacts 下载 `warp-masque-openwrt-24.10.8-r29233-x86_64`。
4. 解压 ZIP，取得 `warp-masque_1.3.0-1_x86_64.ipk` 和 `SHA256SUMS.txt`。
5. 不要使用仍在运行、失败或已取消的构建产物。

Actions 页面：[查看构建记录](https://github.com/mengxianbo/WARP-MASQUE/actions/workflows/build.yml)。

## 6. 安装命令

先把下载并解压后的 IPK 上传到路由器 `/tmp/`。可用 SCP 上传，例如在电脑终端执行：

```sh
scp warp-masque_1.3.0-1_x86_64.ipk root@路由器IP:/tmp/
scp SHA256SUMS.txt root@路由器IP:/tmp/
```

SSH 登录路由器后，核对固件和架构：

```sh
cat /etc/openwrt_release
uname -m
opkg print-architecture
```

确认是 OpenWrt 24.10.8 x86/64、`uname -m` 为 `x86_64` 后，执行校验与安装：

```sh
cd /tmp
grep 'warp-masque_1.3.0-1_x86_64.ipk' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_1.3.0-1_x86_64.ipk
```

校验结果必须为 `OK`。如果没有匹配的 SHA256 记录或校验失败，停止安装并重新下载。

## 7. 首次使用

1. 登录 LuCI。
2. 打开 **服务 → WARP MASQUE**。
3. 点击 **同意条款并注册**，主动完成 Cloudflare 设备注册。
4. 等待注册结束，刷新页面确认设备状态为已注册。
5. 确认监听地址为 `127.0.0.1`，端口为 SOCKS5 `32500`、HTTP CONNECT `32511`。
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

测试 HTTP CONNECT：

```sh
curl -v -x http://127.0.0.1:32511 https://www.cloudflare.com/cdn-cgi/trace
```

这两项只检查本机代理是否可用，不能单独证明外层连接已从预期 WAN 直连，也不能证明 PassWall 防回环实机验收完成。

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

升级前备份注册配置并停止服务：

```sh
cp -a /etc/config/warp-masque /tmp/warp-masque.uci.backup
cp -a /etc/warp-masque /tmp/warp-masque.data.backup
/etc/init.d/warp-masque stop
```

上传并校验新 IPK 后升级：

```sh
cd /tmp
grep 'warp-masque_1.3.0-1_x86_64.ipk' SHA256SUMS.txt | sha256sum -c -
opkg install ./warp-masque_1.3.0-1_x86_64.ipk
```

不要删除 `/etc/warp-masque/config.json`，否则可能丢失设备注册凭据。

## 12. 卸载

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
opkg remove warp-masque
```

卸载软件包默认不要求删除注册数据。只有在确认以后不再需要该设备配置时，才手动删除：

```sh
rm -rf /etc/warp-masque
rm -rf /var/run/warp-masque
```

如果用户曾手动把 SOCKS5/HTTP 节点添加到 PassWall，需自行在 PassWall 页面移除；本插件不会自动修改 PassWall 节点。

## 13. 安全与项目边界

- 不提供 Cloudflare 官方支持；本项目使用上游 usque，保留其 MIT 许可证。
- 本项目 LuCI、OpenWrt 服务脚本及工作流采用 GPL-3.0-only。
- 不要公开分享 `/etc/warp-masque/config.json`、私钥、令牌或完整敏感日志。
- 不要把 CI 成功、代理连通或单次路由查询当成完整实机验收。
- 当前目标仅为 OpenWrt 24.10.8 x86/64；其他固件和架构不在本分支本轮构建范围内。
