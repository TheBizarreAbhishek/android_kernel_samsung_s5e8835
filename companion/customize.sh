#!/system/bin/sh
SKIPUNZIP=0

DATA_DIR="/data/adb/bizarre_companion"
CONF="$DATA_DIR/config.env"

mkdir -p "$DATA_DIR/profiles"
if [ ! -f "$CONF" ]; then
    cat <<'EOF' > "$CONF"
OC=0
GPU_OC=0
DSU_OC=0
THERMAL_OC=0
GPU_GOV=Interactive
GPU_MIN=
UV_LIT=0
UV_BIG=0
UV_DSU=0
UV_GPU=0
CPU_LIT_GOV=
CPU_BIG_GOV=
CPU_LIT_MIN=
CPU_BIG_MIN=
TCP_CC=
QDISC=
WIFI_TCP=
WIFI_QDISC=
CELL_TCP=
CELL_QDISC=
TCP_FO=
TCP_ECN=
MGLRU=
KSM=
SWAPPINESS=
DIRTY_RATIO=
VFS_PRESSURE=
IO_SCHED=
READ_AHEAD=
FAST_CHARGE=0
WL_BLOCK=0
WL_LIST="wlan_rx_wake;NETLINK"
OTA_ENABLED=1
OTA_VARIANT=ksu-susfs
BOOTLOOP_GUARD=1
LIQUID_GLASS=0
EOF
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/apply.sh" 0 0 0755
[ -f "$MODPATH/bin/bizarre-companion" ] && set_perm "$MODPATH/bin/bizarre-companion" 0 0 0755

ui_print "- Installed Bizarre Kernel Companion v2.0.0"
ui_print "- Open WebUI in KernelSU / KSU-Next / MMRL to configure"
