#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

#安装和更新软件包
UPDATE_PACKAGE() {
	local PKG_NAME=$1
	local PKG_REPO=$2
	local PKG_BRANCH=$3
	local PKG_SPECIAL=$4
	local PKG_LIST=("$PKG_NAME" $5)  # 第5个参数为自定义名称列表
	local REPO_NAME=${PKG_REPO#*/}
	local REPO_PATH="./package/$REPO_NAME"

	echo " "

	# 删除本地可能存在的不同名称的软件包
	for NAME in "${PKG_LIST[@]}"; do
		# 查找匹配的目录
		echo "Search directory: $NAME"
		local FOUND_DIRS=$(find ./feeds/luci/ ./feeds/packages/ -maxdepth 3 -type d -iname "*$NAME*" 2>/dev/null)

		# 删除找到的目录
		if [ -n "$FOUND_DIRS" ]; then
			while read -r DIR; do
				rm -rf "$DIR"
				echo "Delete directory: $DIR"
			done <<< "$FOUND_DIRS"
		else
			echo "Not fonud directory: $NAME"
		fi
	done

	# 克隆 GitHub 仓库
	git clone --depth=1 --single-branch --branch $PKG_BRANCH "https://github.com/$PKG_REPO.git" $REPO_PATH

	# 处理克隆的仓库
	if [[ "$PKG_SPECIAL" == "pkg" ]]; then
		find $REPO_PATH/*/ -maxdepth 3 -type d -iname "*$PKG_NAME*" -prune -exec cp -rf {} ./package \;
		rm -rf $REPO_PATH
	fi
}

# 调用示例
# UPDATE_PACKAGE "OpenAppFilter" "destan19/OpenAppFilter" "master" "" "custom_name1 custom_name2"
# UPDATE_PACKAGE "open-app-filter" "destan19/OpenAppFilter" "master" "" "luci-app-appfilter oaf" 这样会把原有的open-app-filter，luci-app-appfilter，oaf相关组件删除，不会出现coremark错误。

# UPDATE_PACKAGE "包名" "项目地址" "项目分支" "pkg，可选，从大杂烩中单独提取包名插件"
UPDATE_PACKAGE "argon" "jerrykuku/luci-theme-argon" "master"
UPDATE_PACKAGE "aurora" "eamonxg/luci-theme-aurora" "master"
UPDATE_PACKAGE "aurora-config" "eamonxg/luci-app-aurora-config" "master"
UPDATE_PACKAGE "fluent" "LazuliKao/luci-theme-fluent" "main"
UPDATE_PACKAGE "footstrap" "VizzleTF/luci-theme-footstrap" "main"
UPDATE_PACKAGE "kucat" "sirpdboy/luci-theme-kucat" "master"
UPDATE_PACKAGE "kucat-config" "sirpdboy/luci-app-kucat-config" "master"
UPDATE_PACKAGE "shadcn" "eamonxg/luci-theme-shadcn" "main"
UPDATE_PACKAGE "vantage" "anothaDev/luci-theme-vantage" "main"

#集客 AC 控制器与风扇控制（仓库内含多个包，且包名与仓库名重合，UPDATE_PACKAGE 的 pkg 提取会因同名目录冲突丢包，改用临时目录中转）
UPDATE_PACKAGE "gecoosac" "canmy777/luci-app-gecoosac" "main"
#源码树自带旧版 fancontrol/luci-app-fancontrol，不删掉 git clone 会因目录已存在而失败，编进去的永远是自带旧版
rm -rf ./package/fancontrol ./package/luci-app-fancontrol
UPDATE_PACKAGE "fancontrol" "JiaY-shi/fancontrol" "main"

UPDATE_PACKAGE "momo" "nikkinikki-org/OpenWrt-momo" "main"
UPDATE_PACKAGE "nikki" "nikkinikki-org/OpenWrt-nikki" "main"
UPDATE_PACKAGE "openclash" "vernesong/OpenClash" "dev" "pkg"
UPDATE_PACKAGE "passwall" "Openwrt-Passwall/openwrt-passwall" "main" "pkg"
UPDATE_PACKAGE "passwall2" "Openwrt-Passwall/openwrt-passwall2" "main" "pkg"
# Hello World / SSR Plus：只提取 luci-app-ssr-plus；分支用 dev（main 停更在 2024-10，v188；dev 是 v198，持续更新）
UPDATE_PACKAGE "luci-app-ssr-plus" "fw876/helloworld" "dev" "pkg"
# luci-app-frpc-advanced (juzijia)：新版 frp 面板，原生生成 TOML 配置；immortalwrt 自带的 luci-app-frpc 写 INI，配新版 frpc 起不来，所以换这个
# 注意这个仓库根目录就是包本身，没有子目录，不能用 UPDATE_PACKAGE 的 pkg 提取，要整包拷过去
FRPC_ADV_TMP="$(mktemp -d)"
git clone --depth 1 --single-branch --branch main "https://github.com/juzijia/luci-app-frpc.git" "$FRPC_ADV_TMP"
rm -rf ./package/luci-app-frpc-advanced
mkdir -p ./package/luci-app-frpc-advanced
cp -rf "$FRPC_ADV_TMP/Makefile" "$FRPC_ADV_TMP/htdocs" "$FRPC_ADV_TMP/root" "$FRPC_ADV_TMP/po" "$FRPC_ADV_TMP/LICENSE" ./package/luci-app-frpc-advanced/
rm -rf "$FRPC_ADV_TMP"
# frpc store 默认开启：把 store 路径写进面板的默认 UCI 配置，刷机后 Store 直接能用，不用手动去 LuCI 里填
# 路径用 /etc/frpc_store.json（掉电不丢，/etc 目录本身就存在，不用再建目录）
printf "\toption store__path '/etc/frpc_store.json'\n" >> ./package/luci-app-frpc-advanced/root/etc/config/frpc-advanced
# frpc 二进制（预编译）：新版 frp 源码编不了（要 Go 1.26，feed 只有 1.23），直接下载官方 arm64 预编译包，解出 frpc 放进 files/，编译时打进固件（/usr/bin/frpc）
# 目标机 MT7981/MT7986 是 aarch64，用 linux_arm64 包
# 版本编译时拉取最新 release（跟随 releases/latest 跳转解析 tag，不走 API 免限流）；查不到回退到已核对 hash 的 0.72.1（0.72.0 有已知漏洞，不要回退到它）
FRPC_BIN_TMP="$(mktemp -d)"
FRPC_VER_FALLBACK="0.72.1"
FRPC_SHA256_FALLBACK="3e871c34999cc25a20078fe3ccd3e58c6bdd339abe7a07320c5431cb08f0ce2d"
FRPC_VER="$(curl -fsSLI --retry 3 -o /dev/null -w '%{url_effective}' "https://github.com/fatedier/frp/releases/latest" 2>/dev/null | sed -n 's|.*/releases/tag/v\([0-9][^/]*\)$|\1|p')"
[ -z "$FRPC_VER" ] && FRPC_VER="$FRPC_VER_FALLBACK"
echo "frpc version: $FRPC_VER"
curl -fsSL --retry 3 -o "$FRPC_BIN_TMP/frp.tar.gz" "https://github.com/fatedier/frp/releases/download/v${FRPC_VER}/frp_${FRPC_VER}_linux_arm64.tar.gz" || { echo "frpc download failed"; exit 1; }
if [ "$FRPC_VER" = "$FRPC_VER_FALLBACK" ]; then
	echo "${FRPC_SHA256_FALLBACK}  $FRPC_BIN_TMP/frp.tar.gz" | sha256sum -c - || { echo "frpc sha256 mismatch"; exit 1; }
else
	# 最新版没有预置 hash（官方 release 不提供校验文件），打印实际 sha256 留日志核对
	echo "frpc sha256: $(sha256sum "$FRPC_BIN_TMP/frp.tar.gz" | cut -d' ' -f1)"
fi
tar xzf "$FRPC_BIN_TMP/frp.tar.gz" -C "$FRPC_BIN_TMP"
mkdir -p ./files/usr/bin
cp -f "$FRPC_BIN_TMP/frp_${FRPC_VER}_linux_arm64/frpc" ./files/usr/bin/frpc
chmod 755 ./files/usr/bin/frpc
rm -rf "$FRPC_BIN_TMP"

UPDATE_PACKAGE "easytier" "EasyTier/luci-app-easytier" "main"
UPDATE_PACKAGE "qmodem" "FUjr/QModem" "main"

UPDATE_PACKAGE "diskman" "sbwml/luci-app-diskman" "main"
UPDATE_PACKAGE "mosdns" "sbwml/luci-app-mosdns" "v5" "" "v2dat"
UPDATE_PACKAGE "openlist2" "sbwml/luci-app-openlist2" "main"
UPDATE_PACKAGE "qbittorrent" "sbwml/luci-app-qbittorrent" "master" "" "qt6base qt6tools rblibtorrent"
UPDATE_PACKAGE "quickfile" "sbwml/luci-app-quickfile" "main"

UPDATE_PACKAGE "ddns-go" "sirpdboy/luci-app-ddns-go" "main"
UPDATE_PACKAGE "netspeedtest" "sirpdboy/netspeedtest" "main" "" "homebox ookla-speedtest"
UPDATE_PACKAGE "netwizard" "sirpdboy/luci-app-netwizard" "main"
UPDATE_PACKAGE "timecontrol" "sirpdboy/luci-app-timecontrol" "main"

UPDATE_PACKAGE "natmapt" "muink/openwrt-natmapt" "master"
UPDATE_PACKAGE "stuntman" "muink/openwrt-stuntman" "master"
UPDATE_PACKAGE "luci-app-natmapt" "muink/luci-app-natmapt" "master"

UPDATE_PACKAGE "airpi3000m-fancontrol" "LianXia233/luci-app-airpi3000m-fancontrol" "main"
UPDATE_PACKAGE "chfs" "LianXia233/luci-app-chfs" "main"
UPDATE_PACKAGE "fm350" "LianXia233/luci-app-fm350" "main"
UPDATE_PACKAGE "h5000m-netmode" "LianXia233/luci-app-h5000m-netmode" "main"
UPDATE_PACKAGE "mt5700" "LianXia233/luci-app-mt5700" "main"
UPDATE_PACKAGE "mt5700m" "LianXia233/luci-app-mt5700m" "main"
UPDATE_PACKAGE "netmonitor" "LianXia233/luci-app-netmonitor" "main"
UPDATE_PACKAGE "qmodem-generic" "LianXia233/luci-app-qmodem-generic" "main"

#指定网关：按设备分配固定 IPv4、网关和 DNS（仓库根目录即包本身）
UPDATE_PACKAGE "luci-app-device-gateway" "huladabang/luci-app-device-gateway" "main"

#更新软件包版本
UPDATE_VERSION() {
	local PKG_NAME=$1
	local PKG_MARK=${2:-false}
	local PKG_FILES=$(find ./package/ ./feeds/packages/ -maxdepth 3 -type f -wholename "*/$PKG_NAME/Makefile")

	if [ -z "$PKG_FILES" ]; then
		echo "$PKG_NAME not found!"
		return
	fi

	echo -e "\n$PKG_NAME version update has started!"

	for PKG_FILE in $PKG_FILES; do
		local PKG_REPO=$(grep -Po "PKG_SOURCE_URL:=https://.*github.com/\K[^/]+/[^/]+(?=.*)" $PKG_FILE)
		local PKG_TAG=$(curl -sL "https://api.github.com/repos/$PKG_REPO/releases" | jq -r "map(select(.prerelease == $PKG_MARK)) | first | .tag_name")

		local OLD_VER=$(grep -Po "PKG_VERSION:=\K.*" "$PKG_FILE")
		local OLD_URL=$(grep -Po "PKG_SOURCE_URL:=\K.*" "$PKG_FILE")
		local OLD_FILE=$(grep -Po "PKG_SOURCE:=\K.*" "$PKG_FILE")
		local OLD_HASH=$(grep -Po "PKG_HASH:=\K.*" "$PKG_FILE")

		local PKG_URL=$([[ "$OLD_URL" == *"releases"* ]] && echo "${OLD_URL%/}/$OLD_FILE" || echo "${OLD_URL%/}")

		local NEW_VER=$(echo $PKG_TAG | sed -E 's/[^0-9]+/\./g; s/^\.|\.$//g')
		local NEW_URL=$(echo $PKG_URL | sed "s/\$(PKG_VERSION)/$NEW_VER/g; s/\$(PKG_NAME)/$PKG_NAME/g")
		local NEW_HASH=$(curl -sL "$NEW_URL" | sha256sum | cut -d ' ' -f 1)

		echo "old version: $OLD_VER $OLD_HASH"
		echo "new version: $NEW_VER $NEW_HASH"

		if [[ "$NEW_VER" =~ ^[0-9].* ]] && dpkg --compare-versions "$OLD_VER" lt "$NEW_VER"; then
			sed -i "s/PKG_VERSION:=.*/PKG_VERSION:=$NEW_VER/g" "$PKG_FILE"
			sed -i "s/PKG_HASH:=.*/PKG_HASH:=$NEW_HASH/g" "$PKG_FILE"
			echo "$PKG_FILE version has been updated!"
		else
			echo "$PKG_FILE version is already the latest!"
		fi
	done
}

#UPDATE_VERSION "软件包名" "测试版，true，可选，默认为否"
#UPDATE_VERSION "sing-box"

#引入私有扩展脚本
if [ -f "$GITHUB_WORKSPACE/Scripts/PRIVATE.sh" ]; then
	source "$GITHUB_WORKSPACE/Scripts/PRIVATE.sh"
fi
