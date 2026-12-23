#!/system/bin/sh
SKIPUNZIP=0

DATA_DIR="/data/adb/bizarre_companion"
CONF="$DATA_DIR/config.env"

mkdir -p "$DATA_DIR"
if [ ! -f "$CONF" ]; then
    cat <<'EOF' > "$CONF"
OC=0
GPU_OC=0
DSU_OC=0
THERMAL_OC=0
GPU_GOV=Interactive
UV_LIT=0
UV_BIG=0
UV_DSU=0
UV_GPU=0
TCP_CC=
QDISC=
TCP_FO=
TCP_ECN=
MGLRU=
KSM=
READ_AHEAD=
FAST_CHARGE=0
WL_BLOCK=0
WL_LIST="wlan_rx_wake;NETLINK"
EOF
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/apply.sh" 0 0 0755

ui_print "- Installed Bizarre Kernel Companion v1.2.0"
ui_print "- Open WebUI in KernelSU / KSU-Next / MMRL to configure"
