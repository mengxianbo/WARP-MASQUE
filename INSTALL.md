# WARP-MASQUE v2.3.4 安装、升级与卸载

**唯一正式安装源：** [mengxianbo/WARP-MASQUE](https://github.com/mengxianbo/WARP-MASQUE)  
**正式版：** [v2.3.4 Release](https://github.com/mengxianbo/WARP-MASQUE/releases/tag/v2.3.4)

本版本只提供 OpenWrt 24.10.8 x86/64 的 IPK。不要用于 ARM、OpenWrt 25.12/APK 或其他固件版本。

## 一键安装（推荐）

安装命令直接从本仓库下载安装脚本；脚本再从本仓库 v2.3.4 Release 下载 IPK 和 SHA256 清单，校验通过后安装：

```sh
wget -O /tmp/warp-masque-install.sh https://raw.githubusercontent.com/mengxianbo/WARP-MASQUE/main/scripts/install-auto.sh
chmod 755 /tmp/warp-masque-install.sh
sh /tmp/warp-masque-install.sh
```

## 手动安装

```sh
cd /tmp
wget -O warp-masque_2.3.4-1_x86_64.ipk https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.4/warp-masque_2.3.4-1_x86_64.ipk
wget -O SHA256SUMS.txt https://github.com/mengxianbo/WARP-MASQUE/releases/download/v2.3.4/SHA256SUMS.txt
awk '$2=="warp-masque_2.3.4-1_x86_64.ipk" || $2=="dist/warp-masque_2.3.4-1_x86_64.ipk" {print $1 "  warp-masque_2.3.4-1_x86_64.ipk"; found=1} END {if (!found) exit 1}' SHA256SUMS.txt | sha256sum -c -
opkg update
opkg install ca-bundle ip-full luci-base
opkg install ./warp-masque_2.3.4-1_x86_64.ipk
```

校验必须显示 `OK` 才能继续。

## 启动与停止

```sh
/usr/libexec/warp-masque start
/usr/libexec/warp-masque stop
```

安装后服务默认关闭，不会自动注册 Cloudflare 设备或启动代理。首次使用进入 **LuCI → 服务 → WARP MASQUE**，点击“同意条款并注册”；程序会通过 usque `--accept-tos` 自动确认 Cloudflare 条款，无需在终端输入 Y。点击按钮即代表用户授权同意适用条款。注册完成后，再通过页面的服务开关手动启动或停止代理。

## 升级

先备份配置和注册数据：

```sh
mkdir -p /tmp/warp-masque-backup
cp -a /etc/config/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
cp -a /etc/warp-masque /tmp/warp-masque-backup/ 2>/dev/null || true
/etc/init.d/warp-masque stop
```

然后执行上方一键安装命令，或下载并校验新 IPK 后执行：

```sh
opkg install /tmp/warp-masque_2.3.4-1_x86_64.ipk
```

不要在升级前删除 `/etc/warp-masque/config.json`。

## 卸载

```sh
/etc/init.d/warp-masque stop
/etc/init.d/warp-masque disable
uci set warp-masque.main.enabled='0' 2>/dev/null || true
uci commit warp-masque 2>/dev/null || true
opkg remove warp-masque
```

默认保留设备注册凭据。确认不再需要时才手动清理：

```sh
rm -rf /etc/warp-masque
rm -f /etc/config/warp-masque
rm -rf /var/run/warp-masque
```

如果曾手动将 SOCKS5 添加到 PassWall，请自行删除对应节点；插件不会自动修改 PassWall。
