-- Copyright (C) 2026 mengxianbo
-- SPDX-License-Identifier: GPL-3.0-only
-- This file is part of WARP-MASQUE for OpenWrt.

local sys = require "luci.sys"
local m = Map("warp-masque", translate("WARP MASQUE"),
	translate("Cloudflare WARP MASQUE 本机 SOCKS5 代理。仅使用进程内网络栈，不创建系统 TUN 网卡，也不接管 LAN 默认路由。") .. " — " .. translate("Copyright (C) 2026 mengxianbo。此项目按 GNU GPL-3.0-only 发布；可依该许可证复制、修改和再发布。软件不提供任何担保。许可证全文见项目仓库 LICENSE 文件。"))
local s = m:section(NamedSection, "main", "warp-masque", translate("设备与服务管理"))
s.addremove = false


local service = s:option(Flag, "_service", translate("总服务开关"))
service.rmempty = false
service.enabled = "1"
service.disabled = "0"
service.description = translate("由你决定是否使用 WARP-MASQUE。开启后启动 SOCKS5 代理；关闭后立即停止代理进程。不会删除设备注册信息、修改 PassWall 配置或改变系统网络路由。")
function service.cfgvalue()
	local running = sys.call("ubus call service list '{\"name\":\"warp-masque\"}' 2>/dev/null | grep -q '\"running\": true'") == 0
	return running and "1" or "0"
end
function service.write(self, section, value)
	if value == "1" then
		sys.call("/etc/init.d/warp-masque start >/tmp/warp-masque-start.log 2>&1")
	else
		sys.call("/etc/init.d/warp-masque stop >/tmp/warp-masque-stop.log 2>&1")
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
reg.description = translate("点击即表示你同意注册时适用的 Cloudflare 服务条款。程序调用 usque v1.5.0 的 --accept-tos 参数自动确认，无需在终端输入 Y。已有设备配置时拒绝覆盖。")
function reg.write(self, section)
	sys.call("/usr/libexec/warp-masque register >/dev/null 2>&1")
end


local enabled = s:option(Flag, "enabled", translate("开机自动启动"))
enabled.rmempty = false
enabled.default = "0"
enabled.description = translate("仅控制开机启动；不改变上方代理服务开关的即时状态。")
function enabled.write(self, section, value)
	if value == "1" then
		sys.call("/etc/init.d/warp-masque enable")
	else
		sys.call("/etc/init.d/warp-masque disable")
	end
	self.map:set("main", "enabled", value)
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
