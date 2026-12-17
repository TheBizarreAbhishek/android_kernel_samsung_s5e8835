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
UV=0
FAST_CHARGE=0
WL_BLOCK=0
EOF
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/apply.sh" 0 0 0755

ui_print "- Installed Bizarre Kernel Companion"
ui_print "- Open WebUI in KernelSU / KSU-Next / MMRL to configure"
