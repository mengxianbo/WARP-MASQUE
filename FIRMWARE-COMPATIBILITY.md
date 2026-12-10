# WARP-MASQUE 2.3.5 Universal：七固件 × 三架构兼容矩阵

本矩阵用于通用版原生构建。正式资产必须以同一 Release 的 `BUILD-MATRIX-REPORT.md`、软件包元数据和 SHA256 校验清单为准。

## 1. 固件来源

| 固件 | 构建仓库 / 分支 |
|---|---|
| OpenWrt 24.10 | openwrt/openwrt / openwrt-24.10 |
| OpenWrt 25.12 | openwrt/openwrt / openwrt-25.12 |
| ImmortalWrt | immortalwrt/immortalwrt / openwrt-25.12 |
| LEDE | coolsnowwolf/lede / master |
| iStoreOS | istoreos/istoreos / istoreos-25.12 |
| KWRT | kiddin9/Kwrt 配置来源；使用对应工作流指定的 OpenWrt buildroot |
| X-WRT | x-wrt/x-wrt / master |

KWRT 配置仓库与实际 buildroot 需在构建元数据中分别记录，不将配置仓库误称为独立 buildroot。

## 2. 架构矩阵

每个固件分别构建：

| 资产架构 | CPU | build target |
|---|---|---|
| x86_64 | x86_64 | x86/64 |
| arm64 | ARM64 | armsr/armv8 |
| arm32 | ARMv7 | armsr/armv7 |

理论矩阵为 7 × 3 = 21 个原生软件包。包格式由对应 buildroot 决定，不能仅根据固件名称推断；以构建元数据中的 Package manager / Native package 为准。

## 3. 资产命名

通用矩阵的资产命名规则：

```text
warp-masque-x86_64-<firmware>.<ipk|apk>
warp-masque-arm64-<firmware>.<ipk|apk>
warp-masque-arm32-<firmware>.<ipk|apk>
```

固件标识：`openwrt-24.10`、`openwrt-25.12`、`immortalwrt`、`lede`、`istoreos`、`kwrt`、`x-wrt`。

官方 OpenWrt 其他 target 的专用包采用独立 target 文件名；请参照 [ARM-COMPATIBILITY.md](ARM-COMPATIBILITY.md) 及 Release 构建报告，不要自行猜测文件名。

## 4. 包格式规则

- OpenWrt 24.10 系列通常为 IPK / opkg。
- OpenWrt 25.12 系列使用 APK v3 / apk-tools。
- ImmortalWrt、LEDE、iStoreOS、KWRT、X-WRT 以每个构建任务实际输出为准。
- IPK 与 APK v3 不可互换。
- 包必须由目标固件 buildroot 原生生成；禁止把单一 x86_64 包改名后宣称通用。

## 5. 正式发布门禁

正式发布至少要求：

1. 所有计划内固件/架构任务成功。
2. 每个产物的包格式、Architecture、依赖和文件清单检查通过。
3. `usque` ELF Machine 与目标 CPU 一致。
4. init、runner、PassWall guard 的 shell 语法检查通过。
5. LuCI controller/model Lua 语法检查通过。
6. 每个资产生成 SHA256，汇总清单再次校验。
7. 构建报告记录源码提交、target、架构、包管理器、资产文件名和工作流链接。
8. 任一任务失败、缺包、重复资产名或校验失败，停止正式发布。

## 6. 功能边界与设备验收

- WARP MASQUE / usque v1.5.0。
- SOCKS5-only：`127.0.0.1:32500`。
- 不使用 TUN，不接管默认路由。
- 不自动修改 PassWall 节点。
- 外层 socket 使用 `SO_MARK=0x4f52`，保留 PassWall guard。
- 注册必须由用户在 LuCI 页面主动确认；服务默认关闭。

CI 构建成功不等于实体设备验收。每种固件至少需要验证安装、升级、卸载、LuCI 菜单、procd 服务、端口监听和代理连通性。PassWall 外层连接防回环须结合真实 WAN 环境独立实测。
