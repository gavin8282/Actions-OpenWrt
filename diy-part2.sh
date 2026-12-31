#!/bin/bash
#
# Copyright (c) 2019-2020 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part2.sh
# Description: OpenWrt DIY script part 2 (After Update feeds)
#

# Modify default LAN IP to 172.16.19.254/24
sed -i 's/192.168.1.1/172.16.19.254/g' package/base-files/files/bin/config_generate

# 1. Set default timezone to Asia/Shanghai (CST-8)
sed -i "s/timezone='GMT0'/timezone='CST-8'/g" package/base-files/files/bin/config_generate
sed -i "s/zonename='UTC'/zonename='Asia\/Shanghai'/g" package/base-files/files/bin/config_generate

# 2. Add Alibaba & Apple NTP servers (only if not already present in config_generate)
if ! grep -q "ntp.aliyun.com" package/base-files/files/bin/config_generate 2>/dev/null; then
    sed -i "/delete system.ntp/a \\
\\t\\tset system.ntp='timeserver'\\n\\t\\tset system.ntp.enabled='1'\\n\\t\\tset system.ntp.enable_server='0'\\n\\t\\tadd_list system.ntp.server='ntp.aliyun.com'\\n\\t\\tadd_list system.ntp.server='time.apple.com'\\n\\t\\tadd_list system.ntp.server='time1.cloud.tencent.com'\\n\\t\\tadd_list system.ntp.server='pool.ntp.org'" package/base-files/files/bin/config_generate
fi
sed -i '/add_list system.ntp.server=.time.cloudflare.com./d' package/base-files/files/bin/config_generate 2>/dev/null || true
sed -i '/add_list system.ntp.server=.time1.google.com./d' package/base-files/files/bin/config_generate 2>/dev/null || true

# 3. Set default LuCI language to Simplified Chinese (zh_cn)
if [ -d "package/emortal/default-settings/files" ]; then
    sed -i 's/set luci.main.lang="auto"/set luci.main.lang="zh_cn"/g' package/emortal/default-settings/files/99-default-settings 2>/dev/null || true
fi
mkdir -p package/base-files/files/etc/uci-defaults
cat << 'EOF' > package/base-files/files/etc/uci-defaults/99-custom-settings
uci -q batch << 'EOC'
set luci.main.lang='zh_cn'
commit luci
set system.@system[0].timezone='CST-8'
set system.@system[0].zonename='Asia/Shanghai'
commit system
set dropbear.@dropbear[0].PasswordAuth='on'
set dropbear.@dropbear[0].RootPasswordAuth='on'
commit dropbear
EOC

if [ -f /etc/config/wireless ]; then
    for sec in $(uci show wireless 2>/dev/null | grep -E "=wifi-device|=wifi-iface" | cut -d'.' -f2 | cut -d'=' -f1); do
        if [ "$(uci -q get wireless.$sec.disabled)" = "1" ]; then
            hwtype="$(uci -q get wireless.$sec.type)"
            dev="$(uci -q get wireless.$sec.device)"
            if [ "$hwtype" = "mtwifi" ] || [ -n "$dev" ]; then
                uci -q delete wireless.$sec.disabled
            fi
        fi
    done
    uci -q commit wireless
fi
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/99-custom-settings

# Set empty root password (no password needed for first login)
sed -i 's|^root:[^:]*:|root::|' package/base-files/files/etc/shadow

# 4. Adaptive kernel tuning for dae eBPF & high-concurrency networking
# Dynamically adjusts based on hardware RAM (256MB aggressive vs 512MB MT7981 full vs 2GB+ x86)
mkdir -p package/base-files/files/etc/uci-defaults
cat << 'EOT' > package/base-files/files/etc/uci-defaults/98-adaptive-tuning
#!/bin/sh
TOTAL_RAM_KB=$(awk '/MemTotal/ {print $2}' /proc/meminfo 2>/dev/null || echo 262144)

if [ "$TOTAL_RAM_KB" -lt 350000 ]; then
    # 256MB device profile: aggressive yet physically safe
    MIN_FREE=10240
    BPF_LIMIT=134217728
    BACKLOG=8192
    SOMAXCONN=2048
elif [ "$TOTAL_RAM_KB" -lt 1500000 ]; then
    # 512MB ~ 1GB MT7981 / MT7986 router profile: full performance
    MIN_FREE=24576
    BPF_LIMIT=335544320
    BACKLOG=16384
    SOMAXCONN=4096
else
    # 2GB+ x86 / VM profile: extreme throughput
    MIN_FREE=65536
    BPF_LIMIT=1073741824
    BACKLOG=32768
    SOMAXCONN=16384
fi

mkdir -p /etc/sysctl.d
cat << SYSCTL_EOF > /etc/sysctl.d/98-adaptive-tuning.conf
net.core.netdev_max_backlog = $BACKLOG
net.core.somaxconn = $SOMAXCONN
net.core.bpf_jit_limit = $BPF_LIMIT
vm.min_free_kbytes = $MIN_FREE
vm.vfs_cache_pressure = 50
vm.swappiness = 10
net.ipv4.neigh.default.gc_thresh1 = 1024
net.ipv4.neigh.default.gc_thresh2 = 2048
net.ipv4.neigh.default.gc_thresh3 = 4096
SYSCTL_EOF

sysctl -p /etc/sysctl.d/98-adaptive-tuning.conf 2>/dev/null || true
exit 0
EOT
chmod +x package/base-files/files/etc/uci-defaults/98-adaptive-tuning

# 5. Pre-install MTK wireless view into LuCI network module to guarantee LuCI Wi-Fi management works out-of-the-box (MTK Filogic targets only)
if [ -f "package/mtk/applications/luci-app-mtwifi-cfg/root/usr/share/luci-app-mtwifi-cfg/wireless-mtk.js" ]; then
    mkdir -p feeds/luci/modules/luci-mod-network/htdocs/luci-static/resources/view/network 2>/dev/null || true
    cp -f package/mtk/applications/luci-app-mtwifi-cfg/root/usr/share/luci-app-mtwifi-cfg/wireless-mtk.js feeds/luci/modules/luci-mod-network/htdocs/luci-static/resources/view/network/wireless.js 2>/dev/null || true
fi

# 6. Pre-patch LuCI network.js to recognize MTK raX/apcliX wireless interfaces and runtime BSSID
for LUCI_NET_JS in feeds/luci/modules/luci-base/htdocs/luci-static/resources/network.js feeds/luci/modules/luci-base/htdocs/luci-static/resources/tools/network.js; do
    if [ -f "$LUCI_NET_JS" ]; then
        if ! grep -sq 'ra\[xiyez\]' "$LUCI_NET_JS"; then
            sed -i 's#/\^wlan[^,]*,#& /^ra[xiyez]?[0-9]+/, /^apcli[xiyez]?[0-9]+/,#' "$LUCI_NET_JS" 2>/dev/null || true
        fi
        sed -i "s#return this.ubus('net', 'config', 'bssid')#return this.ubus('net', 'iwinfo', 'bssid') || this.ubus('net', 'config', 'bssid') || this.ubus('net', 'bssid')#" "$LUCI_NET_JS" 2>/dev/null || true
        sed -i "s#return this.ubus('dev', 'disabled') || this.get('disabled') == '1';#const _devn = this.getWifiDeviceName ? this.getWifiDeviceName() : this.getName(); if (uci.get('wireless', _devn, 'type') == 'mtwifi') return (this.get('disabled') == '1' || (this.getWifiDeviceName && uci.get('wireless', _devn, 'disabled') == '1')); return this.ubus('dev', 'disabled') || this.get('disabled') == '1';#g" "$LUCI_NET_JS" 2>/dev/null || true
        sed -i "s#if (L.isObject(_state.radios\[this.sid\]))#if (this.get('type') == 'mtwifi') return (this.get('disabled') != '1'); if (L.isObject(_state.radios\[this.sid\]))#" "$LUCI_NET_JS" 2>/dev/null || true
        sed -i "s#const device = this.getDevice();#if (uci.get('wireless', this.getWifiDeviceName(), 'type') == 'mtwifi') return (this.get('disabled') != '1' && uci.get('wireless', this.getWifiDeviceName(), 'disabled') != '1'); const device = this.getDevice();#" "$LUCI_NET_JS" 2>/dev/null || true
    fi
done

# 7. Pre-patch LuCI status overview (60_wifi.js) for robust association check
LUCI_STATUS_WIFI="feeds/luci/modules/luci-mod-status/htdocs/luci-static/resources/view/status/include/60_wifi.js"
if [ -f "$LUCI_STATUS_WIFI" ]; then
    sed -i "s#const is_assoc = (net.getBSSID() != '00:00:00:00:00:00' && net.getChannel() && !net.isDisabled());#const is_assoc = ((net.getActiveBSSID() || net.getBSSID()) != '00:00:00:00:00:00' && (net.getChannel() || net.getFrequency()) && !net.isDisabled());#" "$LUCI_STATUS_WIFI" 2>/dev/null || true
fi

# 8. Pre-patch LuCI status menu to display MTK closed-source wireless in realtime graphs (MTK Filogic targets only)
if [ -f "package/mtk/applications/luci-app-mtwifi-cfg/root/usr/share/luci-app-mtwifi-cfg/luci-mod-status.json" ]; then
    mkdir -p feeds/luci/modules/luci-mod-status/root/usr/share/luci/menu.d 2>/dev/null || true
    cp -f package/mtk/applications/luci-app-mtwifi-cfg/root/usr/share/luci-app-mtwifi-cfg/luci-mod-status.json feeds/luci/modules/luci-mod-status/root/usr/share/luci/menu.d/luci-mod-status.json 2>/dev/null || true
fi

# 8. Adaptive PPE count in TurboACC (MT7981 = 1, MT7986 = 2)
TURBOACC_JS="package/mtk/applications/luci-app-turboacc-mtk/htdocs/luci-static/resources/view/turboacc.js"
if [ -f "$TURBOACC_JS" ]; then
    sed -i 's/o.default = 2;/o.default = 1;/g' "$TURBOACC_JS" 2>/dev/null || true
fi

# 9. Ensure dae eBPF stream parser kernel options for MTK Filogic AND x86
for cfg_file in target/linux/mediatek/filogic/config-6.6 target/linux/mediatek/filogic/config-6.12 target/linux/x86/config-6.6 target/linux/x86/config-6.12 target/linux/x86/64/config-6.6 target/linux/x86/64/config-6.12; do
    if [ -f "$cfg_file" ]; then
        grep -q "CONFIG_BPF_STREAM_PARSER=y" "$cfg_file" || echo "CONFIG_BPF_STREAM_PARSER=y" >> "$cfg_file"
        grep -q "CONFIG_STREAM_PARSER=y" "$cfg_file" || echo "CONFIG_STREAM_PARSER=y" >> "$cfg_file"
        grep -q "CONFIG_NET_SOCK_MSG=y" "$cfg_file" || echo "CONFIG_NET_SOCK_MSG=y" >> "$cfg_file"
        grep -q "CONFIG_CGROUP_BPF=y" "$cfg_file" || echo "CONFIG_CGROUP_BPF=y" >> "$cfg_file"
    fi
done

# 10. Fix rpcd-mod-luci cmake_minimum_required 3.31 on older host cmake
for f in feeds/luci/libs/rpcd-mod-luci/src/CMakeLists.txt feeds/luci/libs/rpcd-mod-rrdns/src/CMakeLists.txt; do
    if [ -f "$f" ]; then
        sed -i 's/VERSION 3.31/VERSION 3.20/g' "$f" 2>/dev/null || true
    fi
done


# 12. vlmcsd: KMS emulator (LAN Windows/Office activation, port 1688)
# 12.1 Ensure the package exists in the source tree. It ships in
#      gavin8282/g-openwrt:openwrt-25.12; for other source branches
#      (e.g. 25.12-mtk7981 / chasey-dev) inject the bundled copy.
if [ ! -f "package/network/services/vlmcsd/Makefile" ]; then
    VLMCS_SRC="$(cd "$(dirname "$0")" && pwd)/packages/vlmcsd"
    if [ -f "$VLMCS_SRC/Makefile" ]; then
        mkdir -p package/network/services/vlmcsd/files
        cp -f "$VLMCS_SRC/Makefile" package/network/services/vlmcsd/Makefile
        cp -f "$VLMCS_SRC/files/vlmcsd.ini" package/network/services/vlmcsd/files/vlmcsd.ini
        cp -f "$VLMCS_SRC/files/vlmcsd.init" package/network/services/vlmcsd/files/vlmcsd.init
        echo "✅ vlmcsd package injected from runner-configs (source branch lacks it)"
    else
        echo "::warning::vlmcsd package not found in source tree nor in runner-configs/packages/vlmcsd"
    fi
fi

# 12.2 Enable autostart on first boot
if [ -f "package/network/services/vlmcsd/Makefile" ]; then
    mkdir -p package/base-files/files/etc/uci-defaults
    cat << 'EOT' > package/base-files/files/etc/uci-defaults/97-vlmcsd-enable
#!/bin/sh
[ -x /etc/init.d/vlmcsd ] && /etc/init.d/vlmcsd enable
exit 0
EOT
    chmod +x package/base-files/files/etc/uci-defaults/97-vlmcsd-enable
fi

# 13. cgroup2 mount: required by eBPF cgroup / sock_ops based tools (e.g. honk).
#     OpenWrt mounts bpffs in /etc/init.d/boot but does not mount cgroup2.
#     Installed as an init script (runs every boot) + enabled on first boot.
mkdir -p package/base-files/files/etc/init.d
cat << 'EOT' > package/base-files/files/etc/init.d/cgroup2-mount
#!/bin/sh /etc/rc.common
# Ensure cgroup2 is mounted at /sys/fs/cgroup (needed by eBPF cgroup/sock_ops
# programs such as honk; OpenWrt does not mount cgroup2 explicitly).
START=12

start() {
if grep -q " /sys/fs/cgroup " /proc/mounts 2>/dev/null; then
return 0
fi
[ -d /sys/fs/cgroup ] || mkdir -p /sys/fs/cgroup
/bin/mount -t cgroup2 none /sys/fs/cgroup 2>/dev/null || true
}
EOT
chmod +x package/base-files/files/etc/init.d/cgroup2-mount

mkdir -p package/base-files/files/etc/uci-defaults
cat << 'EOT' > package/base-files/files/etc/uci-defaults/98-cgroup2-mount-enable
#!/bin/sh
[ -x /etc/init.d/cgroup2-mount ] && /etc/init.d/cgroup2-mount enable
exit 0
EOT
chmod +x package/base-files/files/etc/uci-defaults/98-cgroup2-mount-enable
