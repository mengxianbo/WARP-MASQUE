# WARP-MASQUE 1.3.0 多架构七固件统一正式版

**目标正式版：v1.3.0。** 下载入口：<https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v1.3.0>

若 v1.3.0 Release 尚未出现，表示构建门禁尚未全部通过；请继续使用历史正式版 v1.2.0：<https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v1.2.0>。不会用失败或未验证产物冒充正式包。

- 安装、升级、卸载：[INSTALL.md](INSTALL.md)
- ARM64 / ARMv7 文件表：[ARM-COMPATIBILITY.md](ARM-COMPATIBILITY.md)
- 七固件兼容矩阵：[FIRMWARE-COMPATIBILITY.md](FIRMWARE-COMPATIBILITY.md)
- 发布门禁：[RELEASE-PLAN-v1.3.0.md](RELEASE-PLAN-v1.3.0.md)

基于上游 [Diniboy1123/usque](https://github.com/Diniboy1123/usque) v1.5.0，为 OpenWrt 系列固件提供 Cloudflare WARP MASQUE SOCKS5、HTTP CONNECT 代理和中文 LuCI 管理页面。本项目不是 Cloudflare 官方软件。

## 功能边界

- 使用 WARP MASQUE；不使用 TUN，不创建 TUN 网卡。
- 不接管 LAN 默认路由，不修改系统默认路由。
- 默认仅监听路由器本机：SOCKS5 127.0.0.1:32500，HTTP CONNECT 127.0.0.1:32511。
- 不自动添加、删除或修改 PassWall 节点，不自动暂停 PassWall。
- 注册必须由用户在 LuCI 页面主动点击“同意条款并注册”触发。
- PassWall 外层连接防回环仍须独立实机验证；本机代理连通不代表防回环完成。

## v1.3.0 正式包构成

正式 Release 通过双矩阵门禁后发布，包含 **43 个软件包**：

| 构建来源 | 数量 | 覆盖范围 |
|---|---:|---|
| OpenWrt 官方 SDK | 22 | x86_64 2 个格式；ARM64 5 个 target × 2 格式；ARMv7 5 个 target × 2 格式 |
| 七固件构建矩阵 | 21 | 7 个固件 × x86_64、ARM64、ARMv7 |
| 合计 | 43 | IPK / APK v3，按对应构建环境生成 |

另包含 SHA256SUMS.txt、BUILD-MATRIX-REPORT.md、中文安装说明、兼容矩阵、许可证、第三方声明和自动安装脚本。

### 官方 OpenWrt target

- x86_64：x86/64
- ARM64：armsr/armv8、bcm27xx/bcm2712、rockchip/armv8、mediatek/filogic、mediatek/mt7622
- ARMv7：armsr/armv7、bcm27xx/bcm2710、sunxi/cortexa7、mediatek/mt7629、ipq40xx/generic
- OpenWrt 24.10 系列生成 IPK；25.12 系列生成 APK v3。两种格式不可互换。

### 七固件资产前缀

| 固件 | x86_64 | ARM64 | ARMv7 |
|---|---|---|---|
| OpenWrt 24.10 | warp-masque-x86_64-openwrt-24.10 | warp-masque-arm64-openwrt-24.10 | warp-masque-arm32-openwrt-24.10 |
| OpenWrt 25.12 | warp-masque-x86_64-openwrt-25.12 | warp-masque-arm64-openwrt-25.12 | warp-masque-arm32-openwrt-25.12 |
| ImmortalWrt | warp-masque-x86_64-immortalwrt | warp-masque-arm64-immortalwrt | warp-masque-arm32-immortalwrt |
| LEDE | warp-masque-x86_64-lede | warp-masque-arm64-lede | warp-masque-arm32-lede |
| iStoreOS | warp-masque-x86_64-istoreos | warp-masque-arm64-istoreos | warp-masque-arm32-istoreos |
| KWRT | warp-masque-x86_64-kwrt | warp-masque-arm64-kwrt | warp-masque-arm32-kwrt |
| X-WRT | warp-masque-x86_64-x-wrt | warp-masque-arm64-x-wrt | warp-masque-arm32-x-wrt |

上表是文件名前缀。扩展名以同一 Release 的 BUILD-MATRIX-REPORT.md 中该任务的 Package manager / Native package 字段为准。

## 自动安装

```sh
rm -f /tmp/warp-masque-install.sh
wget -O /tmp/warp-masque-install.sh https://raw.githubusercontent.com/mengxianbo/WARP-MASQUE/990dff9f35528a53ca4a58c5c7d34fcd7068bc58/scripts/install-auto.sh
chmod 755 /tmp/warp-masque-install.sh
grep -E '设备型号|软件包架构|SHA256SUMS|最终匹配资产' /tmp/warp-masque-install.sh
sh /tmp/warp-masque-install.sh
```

脚本识别固件来源、target、CPU 架构和包管理器，下载固定版本并校验 SHA256。识别不明确时停止，不猜测近似包。衍生固件可在确认来源后指定 WARP_MASQUE_FIRMWARE=openwrt|immortalwrt|lede|istoreos|kwrt|x-wrt。

构建成功代表 CI 包构建与静态校验通过，不等于所有实体路由器都完成安装、升级、卸载和网络实测。PassWall 外层连接防回环必须单独验证；未通过前不要作为全网正式出口。

## 许可证

本仓库原创 LuCI、服务脚本和工作流采用 GPL-3.0-only；上游 usque v1.5.0 保留 MIT 许可证。详见 [LICENSE](LICENSE) 和 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
