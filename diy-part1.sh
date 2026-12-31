#!/bin/bash
#
# Copyright (c) 2019-2020 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part1.sh
# Description: OpenWrt DIY script part 1 (Before Update feeds)
#

# Uncomment a feed source
#sed -i 's/^#\(.*helloworld\)/\1/' feeds.conf.default

# Add a feed source
#sed -i '$a src-git lienol https://github.com/Lienol/openwrt-package' feeds.conf.default

# Add immortalwrt feeds for x86 builds (official openwrt feeds do not ship dae)
if echo "${CONFIG_FILE:-}" | grep -qi 'x86'; then
    if ! grep -q 'immortalwrt_packages' feeds.conf.default; then
        # match feed branch to source version (e.g. 25.12 -> openwrt-25.12), fallback master
        CUR_VER=$(grep -oE 'VERSION_NUMBER:=[0-9]+\.[0-9]+' include/version.mk 2>/dev/null | grep -oE '[0-9]+\.[0-9]+')
        IM_BRANCH="master"
        if [ -n "$CUR_VER" ] && git ls-remote --heads https://github.com/immortalwrt/packages.git "openwrt-$CUR_VER" | grep -q "openwrt-$CUR_VER"; then
            IM_BRANCH="openwrt-$CUR_VER"
        fi
        echo "src-git immortalwrt_packages https://github.com/immortalwrt/packages.git;$IM_BRANCH" >> feeds.conf.default
        echo "src-git immortalwrt_luci https://github.com/immortalwrt/luci.git;$IM_BRANCH" >> feeds.conf.default
        echo "✅ Added immortalwrt feeds ($IM_BRANCH) for x86 dae support"
    fi
fi
