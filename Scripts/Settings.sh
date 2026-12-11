#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

#移除luci-app-attendedsysupgrade
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "/attendedsysupgrade/d" {} +
#修改默认主题
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "s/luci-theme-bootstrap/luci-theme-$WRT_THEME/g" {} +
#修改immortalwrt.lan关联IP
find ./feeds/luci/modules/luci-mod-system/ -type f -name "flash.js" -exec sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" {} +
#添加编译日期标识
find ./feeds/luci/modules/luci-mod-status/ -type f -name "10_system.js" -exec sed -i "s/(\(luciversion || ''\))/(\1) + (' \/ $WRT_MARK-$WRT_DATE')/g" {} +

MTWIFI_SH="./package/mtk/applications/mtwifi-cfg/files/mtwifi.sh"
if [ -f "$MTWIFI_SH" ]; then
	#修改默认名称密码
	sed -i -E "s/ImmortalWrt-2\.4G/QWRT_2.4G/g; s/ImmortalWrt-5G/QWRT_5G/g; s/(.*)encryption=none/\1encryption=psk2+ccmp\n\1key=$WRT_WORD/" $MTWIFI_SH
	#固定信道和通道宽度：2.4G 信道 6 / HE40，5G 信道 36 / HE160（国家 CN 已在 mtwifi.sh 里写死）
	#2.4G 上游默认 channel="auto"，开机会自动挑，固定成 6；5G 的 36/HE160 和 2.4G 的 HE40 已是上游默认值，无需改
	sed -i 's/channel="auto"/channel="6"/' $MTWIFI_SH
fi

CFG_FILE="./package/base-files/files/bin/config_generate"
#修改默认IP地址
sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" $CFG_FILE
#修改默认主机名
sed -i "s/hostname='.*'/hostname='$WRT_NAME'/g" $CFG_FILE

#配置文件修改
echo "CONFIG_PACKAGE_luci=y" >> ./.config
echo "CONFIG_LUCI_LANG_zh_Hans=y" >> ./.config
echo "CONFIG_PACKAGE_luci-theme-$WRT_THEME=y" >> ./.config

#设置默认主题（开机即用）；Argon 登录页样式 centered、壁纸来源 Bing
mkdir -p ./files/etc/uci-defaults
cat > ./files/etc/uci-defaults/99-set-default-theme <<EOF
#!/bin/sh
uci set luci.main.mediaurlbase='/luci-static/$WRT_THEME'
uci commit luci
uci set argon.@global[0].login_style='centered'
uci set argon.@global[0].online_wallpaper='bing'
uci commit argon
exit 0
EOF
chmod +x ./files/etc/uci-defaults/99-set-default-theme

#开机默认启用 Vlmcsd KMS 服务器（含自动激活、允许互联网连接）
cat > ./files/etc/uci-defaults/98-enable-vlmcsd <<'EOF'
#!/bin/sh
uci set vlmcsd.config.enabled='1'
uci set vlmcsd.config.auto_activate='1'
uci set vlmcsd.config.internet_access='1'
uci commit vlmcsd
/etc/init.d/vlmcsd enable
/etc/init.d/vlmcsd start
exit 0
EOF
chmod +x ./files/etc/uci-defaults/98-enable-vlmcsd

#开机默认启用风扇控制（JiaY-shi/fancontrol，上游默认关闭；温度/PWM 路径自动探测）
cat > ./files/etc/uci-defaults/97-enable-fancontrol <<'EOF'
#!/bin/sh
uci set fancontrol.settings.enabled='1'
uci commit fancontrol
/etc/init.d/fancontrol enable
/etc/init.d/fancontrol start
exit 0
EOF
chmod +x ./files/etc/uci-defaults/97-enable-fancontrol

#添加 F50 上行接口（eth2：IPv4 DHCP + IPv6 DHCPv6，归入 wan 防火墙区域）
cat > ./files/etc/uci-defaults/96-f50-interfaces <<'EOF'
#!/bin/sh
uci set network.F50=interface
uci set network.F50.proto='dhcp'
uci set network.F50.device='eth2'
uci set network.F50V6=interface
uci set network.F50V6.proto='dhcpv6'
uci set network.F50V6.device='eth2'
uci set network.F50V6.reqaddress='try'
uci set network.F50V6.reqprefix='auto'
uci set network.F50V6.norelease='1'
uci set network.F50V6.ip6assign='64'
uci set network.lan.ip6assign='0'
uci commit network
uci set dhcp.F50V6=dhcp
uci set dhcp.F50V6.interface='F50V6'
uci set dhcp.F50V6.ignore='0'
uci set dhcp.F50V6.master='1'
uci set dhcp.F50V6.ra='relay'
uci set dhcp.F50V6.dhcpv6='relay'
uci set dhcp.F50V6.ndp='relay'
uci set dhcp.F50V6.ndproxy_routing='1'
uci set dhcp.lan.ra='relay'
uci set dhcp.lan.dhcpv6='relay'
uci set dhcp.lan.ndp='relay'
uci set dhcp.lan.ndproxy_routing='1'
uci commit dhcp
for z in $(uci show firewall | sed -n "s/^firewall\.\([^.]*\)=zone$/\1/p"); do
	[ "$(uci get firewall.$z.name 2>/dev/null)" = "wan" ] && {
		uci add_list firewall.$z.network='F50'
		uci add_list firewall.$z.network='F50V6'
	}
done
uci commit firewall
exit 0
EOF
chmod +x ./files/etc/uci-defaults/96-f50-interfaces

#引入私有扩展配置
if [ -f "$GITHUB_WORKSPACE/Config/PRIVATE.txt" ]; then
	echo "Applying private configurations from PRIVATE.txt..."
	cat $GITHUB_WORKSPACE/Config/PRIVATE.txt >> ./.config
fi

#手动调整的插件
if [ -n "$WRT_PACKAGE" ]; then
	echo -e "$WRT_PACKAGE" >> ./.config
fi
