-- Copyright (C) 2026 mengxianbo
-- SPDX-License-Identifier: GPL-3.0-only
-- This file is part of WARP-MASQUE for OpenWrt.

local sys = require "luci.sys"
local m = Map("warp-masque", translate("WARP MASQUE"),
	translate("Cloudflare WARP MASQUE 本机 SOCKS5 代理。仅使用进程内网络栈，不创建系统 TUN 网卡，也不接管 LAN 默认路由。") .. " — " .. translate("Copyright (C) 2026 mengxianbo。此项目按 GNU GPL-3.0-only 发布；可依该许可证复制、修改和再发布。软件不提供任何担保。许可证全文见项目仓库 LICENSE 文件。"))
local s = m:section(NamedSection, "main", "warp-masque", translate("设备与服务管理"))
s.addremove = false

local start_button_requested = false

local enabled = s:option(Flag, "enabled", translate("WARP-MASQUE 服务开关"))
enabled.rmempty = false
enabled.default = "0"
enabled.description = translate("勾选立即启动服务并启用开机自启；取消勾选立即停止服务并关闭开机自启。未注册设备时，开启后会等待完成注册。")

local start = s:option(Button, "_start", translate("启动代理"))
start.inputtitle = translate("启动代理")
start.inputstyle = "apply"
start.description = translate("保存启用状态、开启开机自启并立即启动 WARP-MASQUE。")
function start.write(self, section)
	start_button_requested = true
	sys.call("uci set warp-masque.main.enabled='1' && uci commit warp-masque")
	sys.call("/etc/init.d/warp-masque enable")
	sys.call("/etc/init.d/warp-masque start >/tmp/warp-masque-start.log 2>&1")
end

m.on_after_commit = function(self)
	if start_button_requested then return end
	local value = (sys.exec("uci -q get warp-masque.main.enabled 2>/dev/null") or ""):match("^%s*(.-)%s*$") or "0"
	if value == "1" then
		sys.call("/etc/init.d/warp-masque enable")
		if sys.call("test -s /etc/warp-masque/config.json") == 0 then
			sys.call("/etc/init.d/warp-masque start >/tmp/warp-masque-start.log 2>&1")
		end
	else
		sys.call("/etc/init.d/warp-masque stop >/tmp/warp-masque-stop.log 2>&1")
		sys.call("/etc/init.d/warp-masque disable")
	end
end

local state = s:option(DummyValue, "_state", translate("当前状态"))
state.rawhtml = false
function state.cfgvalue()
	return sys.exec("/usr/libexec/warp-masque status 2>/dev/null")
end

local reg = s:option(Button, "_register", translate("设备注册"))
reg.inputtitle = translate("同意条款并注册")
reg.inputstyle = "apply"
reg.description = translate("点击即表示你同意注册时适用的 Cloudflare 服务条款。程序调用 usque v1.5.0 的 --accept-tos 参数自动确认，无需在终端输入 Y。已有设备配置时拒绝覆盖。注册完成后，仅当服务开关已勾选时才自动启动。")
function reg.write(self, section)
	sys.call("/usr/libexec/warp-masque register >/tmp/warp-masque-register.log 2>&1")
end

local addr = s:option(DummyValue, "_listen", translate("SOCKS5 监听地址"))
function addr.cfgvalue()
	return "127.0.0.1:32500（固定，不可修改）"
end

local primary = s:option(Value, "bootstrap_dns_primary", translate("主 DNS"))
primary.datatype = "ipaddr"
primary.default = "1.1.1.1"
primary.rmempty = false
primary.description = translate("仅用于 WARP 外层注册与密钥 API 的引导解析；DNS 请求使用独立 SO_MARK 0x4f52 套接字。")

local backup = s:option(Value, "bootstrap_dns_backup", translate("备用 DNS"))
backup.datatype = "ipaddr"
backup.default = "8.8.8.8"
backup.rmempty = true
backup.description = translate("主 DNS 不可用时作为备用；留空表示只使用主 DNS。支持 IPv4 和 IPv6 地址。")

local log = s:option(ListValue, "log_level", translate("日志等级"))
log:value("debug", "debug"); log:value("info", "info"); log:value("warn", "warn"); log:value("error", "error")
log.default = "info"
return m
