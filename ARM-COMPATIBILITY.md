# ARM64 / ARM32 构建与安装说明

本文对应 ARM 架构新增构建流程。当前正式 Release 中原有 x86_64 资产保持不变；ARM 包只有在对应 Actions 构建、架构识别、包校验全部成功后才进入统一正式版。

## 构建矩阵

| 架构 | OpenWrt target/subtarget | Go 编译目标 | 24.10.8 | 25.12.6 |
|---|---|---|---|---|
| ARM64 | armsr/armv8 | linux/arm64 | IPK | APK v3 |
| ARM64 | bcm27xx/bcm2712 | linux/arm64 | IPK | APK v3 |
| ARM64 | rockchip/armv8 | linux/arm64 | IPK | APK v3 |
| ARM64 | mediatek/filogic | linux/arm64 | IPK | APK v3 |
| ARM64 | mediatek/mt7622 | linux/arm64 | IPK | APK v3 |
| ARM 32 位 | armsr/armv7 | linux/arm, GOARM=7 | IPK | APK v3 |
| ARM 32 位 | bcm27xx/bcm2710 | linux/arm, GOARM=7 | IPK | APK v3 |
| ARM 32 位 | sunxi/cortexa7 | linux/arm, GOARM=7 | IPK | APK v3 |
| ARM 32 位 | mediatek/mt7629 | linux/arm, GOARM=7 | IPK | APK v3 |
| ARM 32 位 | ipq40xx/generic | linux/arm, GOARM=7 | IPK | APK v3 |

每个构建任务使用对应官方 OpenWrt SDK，并从该 SDK 发布目录下载 SHA256 清单校验 SDK。IPK 使用 OpenWrt 24.10.8（opkg）SDK；APK v3 使用 OpenWrt 25.12.6（apk-tools 3.x）SDK。包的内部 Architecture 字段由目标 SDK 原生生成，不通过重命名其他架构的软件包伪装。

## 支持边界

- ARM64 与 ARMv7 32 位分别构建，不共用二进制。
- ARM32 当前只纳入 ARMv7 / Cortex-A7 类目标；ARMv5、ARMv6 不在本轮范围内。
- 表格列出的是本轮自动构建目标，不代表所有 ARM 路由器均兼容。设备必须匹配对应 target/subtarget、包管理器和软件源 ABI。
- APK 是 OpenWrt 25.12 的系统软件包格式，不是 Android APK。
- 不同 target/subtarget 的包不能互换；不得把一个 target 的 IPK/APK 改名后安装到另一个 target。
- 本轮仅构建软件包，不代表已经完成所有实体设备安装、升级、卸载及代理连通性验证。

## 获取构建产物

构建期间请进入仓库 GitHub Actions，打开 `Build WARP-MASQUE ARM packages` 工作流。每个 target 和包格式会单独上传一个 artifact，名称包含架构、target 和格式。只有对应任务显示成功，且 artifact 中的 `SHA256SUMS.txt` 校验通过，才可用于该 target 的测试。

## 安装前识别设备

SSH 登录 OpenWrt 后执行：

```sh
ubus call system board
cat /etc/openwrt_release
uname -m
opkg print-architecture 2>/dev/null || true
command -v opkg || true
command -v apk || true
```

先确认设备 target/subtarget 与下载包的构建 target 完全一致，再确认包管理器：

### OpenWrt 24.10.x：IPK

```sh
cd /tmp
# 将对应 target 的 .ipk 上传到 /tmp 后执行
sha256sum -c SHA256SUMS.txt
opkg update
opkg install ca-bundle
opkg install luci-base
opkg install ./warp-masque-对应架构和target.ipk
```

### OpenWrt 25.12.x：APK v3

```sh
cd /tmp
# 将对应 target 的 .apk 与 SHA256SUMS.txt 上传到 /tmp 后执行
sha256sum -c SHA256SUMS.txt
apk update
apk add --allow-untrusted ./warp-masque-对应架构和target.apk
```

上面的文件名是说明性占位文本，必须替换为 Actions artifact 中的实际文件名。不要将尚未通过构建和校验的包安装到路由器。

## 发布验收

1. 本矩阵中的每个 ARM64 / ARMv7 target 的 IPK 和 APK 对应任务全部成功。
2. SDK SHA256、Go ELF Machine、包文件格式和软件包 SHA256 校验通过。
3. 检查包内部架构、依赖和文件清单；不能只检查文件存在。
4. 目标固件安装、LuCI 菜单、服务启停、端口监听和卸载测试通过后，才可将该 target 标记为设备验证通过。
5. 所有计划发布的 ARM 资产完成验收后，再与现有 x86_64 正式资产组装统一 Release。现有 x86_64 Release 不提前覆盖。

## 功能保持

ARM 构建继续使用 usque v1.5.0，保留原有无 TUN、无默认路由接管、默认仅监听 127.0.0.1、SOCKS5 32500、HTTP CONNECT 32511、中文 LuCI 和用户主动注册机制。此构建不改变 PassWall 行为，也不代表 PassWall 外层连接防回环已经验证。
