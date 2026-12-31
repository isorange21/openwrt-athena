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

#修改默认WIFI账号密码
WIFI_UC="./package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc"
ROUTER_TOOL="./package/emortal/luci-app-router-tool/root/etc/config/router-tool"
for file in "$ROUTER_TOOL" "$WIFI_UC"; do
	[ -f "$file" ] && sed -i "s/ssid '.*'/ssid '$WRT_SSID'/g; s/key '.*'/key '$WRT_WORD'/g" "$file"
done

CFG_FILE="./package/base-files/files/bin/config_generate"
#修改默认IP地址
sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" $CFG_FILE
#修改默认主机名
sed -i "s/hostname='.*'/hostname='$WRT_NAME'/g" $CFG_FILE

#配置文件修改
echo "CONFIG_PACKAGE_luci=y" >> ./.config
echo "CONFIG_LUCI_LANG_zh_Hans=y" >> ./.config
echo "CONFIG_PACKAGE_luci-theme-$WRT_THEME=y" >> ./.config
echo "CONFIG_PACKAGE_luci-app-$WRT_THEME=y" >> ./.config
echo "CONFIG_PACKAGE_luci-app-$WRT_THEME-config=y" >> ./.config
# 默认主题指向 $WRT_THEME（luci 初始 mediaurlbase）
find ./feeds/luci/modules/luci-base/ -type f -path "*etc/config/luci" -exec sed -i "s|/luci-static/bootstrap|/luci-static/$WRT_THEME|g" {} +

# Mihomo 最新正式版内核集成进固件（2026-12-28 用户定：编译时自动拉最新正式版，刷机即用）
# OpenClash 内核路径 /etc/openclash/core/clash_meta，经 files/ overlay 注入
MIHOMO_URL=$(curl -sL --retry 3 -H "Authorization: Bearer $GITHUB_TOKEN" "https://api.github.com/repos/MetaCubeX/mihomo/releases/latest" | jq -r '.assets[]? | select(.name | test("^mihomo-linux-arm64-v[0-9.]+\\.gz$")) | .browser_download_url' | head -n 1)
if [ -z "$MIHOMO_URL" ]; then
	echo "Mihomo latest release asset not found!" >&2
	exit 1
fi
echo "Mihomo core: $MIHOMO_URL"
mkdir -p ./files/etc/openclash/core
curl -sL --retry 3 -o /tmp/mihomo.gz "$MIHOMO_URL"
if ! gzip -t /tmp/mihomo.gz; then
	echo "Mihomo core download corrupt (gzip check failed)!" >&2
	exit 1
fi
gzip -dc /tmp/mihomo.gz > ./files/etc/openclash/core/clash_meta
if [ ! -s ./files/etc/openclash/core/clash_meta ]; then
	echo "Mihomo core empty after decompress!" >&2
	exit 1
fi
chmod +x ./files/etc/openclash/core/clash_meta
ls -l ./files/etc/openclash/core/clash_meta

#引入私有扩展配置
if [ -f "$GITHUB_WORKSPACE/Config/PRIVATE.txt" ]; then
	echo "Applying private configurations from PRIVATE.txt..."
	cat $GITHUB_WORKSPACE/Config/PRIVATE.txt >> ./.config
fi

#手动调整的插件
if [ -n "$WRT_PACKAGE" ]; then
	echo -e "$WRT_PACKAGE" >> ./.config
fi

#高通平台调整
DTS_PATH="./target/linux/qualcommax/dts/"
if [[ "${WRT_TARGET^^}" == *"QUALCOMMAX"* ]]; then
	#无WIFI配置调整Q6大小
	if [[ "$WRT_WIFI" == "WIFI-NO" ]]; then
		find $DTS_PATH -type f ! -iname '*nowifi*' -exec sed -i 's/ipq\(6018\|8074\).dtsi/ipq\1-nowifi.dtsi/g' {} +
		echo "qualcommax set up nowifi successfully!"
	fi
fi
