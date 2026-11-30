# WARP-MASQUE 1.3.0 七固件 × 三架构兼容矩阵

正式版：<https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v1.3.0>

本矩阵包含 7 个固件构建来源，每个来源分别构建 x86_64、ARM64、ARMv7，共 21 个独立任务。它与官方 OpenWrt SDK 的 22 个 target 专用包分开统计。

## 1. 固件构建来源

| 固件 | 构建来源/分支 | 说明 |
|---|---|---|
| OpenWrt 24.10 | openwrt/openwrt，openwrt-24.10 | 官方源码树 |
| OpenWrt 25.12 | openwrt/openwrt，openwrt-25.12 | 官方源码树 |
| ImmortalWrt | immortalwrt/immortalwrt，openwrt-25.12 | ImmortalWrt 源码树 |
| LEDE | coolsnowwolf/lede，master | LEDE 源码树 |
| iStoreOS | istoreos/istoreos，istoreos-25.12 | iStoreOS 源码树 |
| KWRT | KWRT 25.12 配置仓库 | 使用其公开构建流程所基于的 OpenWrt 25.12 buildroot；元数据区分配置来源和实际 buildroot |
| X-WRT | x-wrt/x-wrt，master | X-WRT 源码树 |

KWRT 仓库是设备配置/构建配置仓库，不是独立 buildroot。构建报告会分别记录 KWRT 配置来源与实际 OpenWrt 25.12 buildroot。

## 2. 21 个软件包资产前缀

最终扩展名由各固件 buildroot 自动决定。必须以同一 Release 的 BUILD-MATRIX-REPORT.md 对应任务中的 Package manager 和 Native package 字段为准。

| 固件 | x86_64 | ARM64 | ARMv7 |
|---|---|---|---|
| OpenWrt 24.10 | warp-masque-x86_64-openwrt-24.10 | warp-masque-arm64-openwrt-24.10 | warp-masque-arm32-openwrt-24.10 |
| OpenWrt 25.12 | warp-masque-x86_64-openwrt-25.12 | warp-masque-arm64-openwrt-25.12 | warp-masque-arm32-openwrt-25.12 |
| ImmortalWrt | warp-masque-x86_64-immortalwrt | warp-masque-arm64-immortalwrt | warp-masque-arm32-immortalwrt |
| LEDE | warp-masque-x86_64-lede | warp-masque-arm64-lede | warp-masque-arm32-lede |
| iStoreOS | warp-masque-x86_64-istoreos | warp-masque-arm64-istoreos | warp-masque-arm32-istoreos |
| KWRT | warp-masque-x86_64-kwrt | warp-masque-arm64-kwrt | warp-masque-arm32-kwrt |
| X-WRT | warp-masque-x86_64-x-wrt | warp-masque-arm64-x-wrt | warp-masque-arm32-x-wrt |

## 3. 文件选择规则

1. 确认固件来源，不要只看 LuCI 主题。
2. 用 uname -m 确认 x86_64、aarch64 或 armv7l。
3. 用 command -v apk / opkg 确认系统包管理器。
4. 在 BUILD-MATRIX-REPORT.md 找到对应固件和架构任务，核对 Target、Architecture、Package manager、Native package。
5. 下载对应资产，并使用 SHA256SUMS.txt 校验。
6. 若 opkg/apk 报架构不兼容，立即停止；不要使用 --force-depends 或忽略架构检查。

发行版标识不标准时，可在确认真实来源后使用 WARP_MASQUE_FIRMWARE=openwrt|immortalwrt|lede|istoreos|kwrt|x-wrt 覆盖值。

## 4. 包格式说明

- OpenWrt 24.10 系列通常使用 IPK / opkg。
- OpenWrt 25.12 系列使用 APK v3 / apk-tools。
- ImmortalWrt、LEDE、iStoreOS、KWRT、X-WRT 的格式必须以每个构建任务的元数据为准。
- IPK 与 APK v3 不可互相改名或混装。
- 七固件矩阵包按对应源码树和架构配置构建，不代表该固件的每个 target/subtarget 都已单独覆盖。

## 5. 构建门禁与自动恢复

正式 Release 要求：
- 官方 OpenWrt SDK 矩阵 22 个任务全部成功。
- 七固件矩阵 21 个任务全部成功。
- 合并两组 Actions artifacts，必须得到 43 个软件包。
- 逐项检查官方 target 包和 21 个固件/架构组合。
- 对 43 个包生成 SHA256SUMS.txt 并再次校验。
- 归档每个任务的 BUILD-METADATA 和构建工作流链接。
- 任一任务失败、缺包、重名、校验失败或源码差异超出允许的文档范围，均停止正式发布。

main 分支构建失败后会自动重跑失败任务一次；若再次失败，会自动创建 GitHub Issue，附上工作流链接和提交信息。该机制自动重试并跟踪问题，不会未经审核擅自改写源代码。

## 6. 功能与实机测试边界

- WARP MASQUE / usque v1.5.0。
- SOCKS5 默认 127.0.0.1:32500。
- HTTP CONNECT 默认 127.0.0.1:32511。
- 不使用 TUN，不接管默认路由。
- 不自动修改 PassWall 节点或暂停 PassWall。
- 注册须由用户在 LuCI 页面主动确认。

CI 构建成功不等于实体设备验证。每种固件仍应在目标设备验证安装、升级、卸载、LuCI 菜单、procd 服务、端口监听和代理连通性。PassWall 外层连接防回环须独立实测；未通过前不要把代理作为全网正式出口。
