#!/system/bin/sh
MODDIR="${0%/*}"
DATA_DIR="/data/adb/bizarre_companion"
CONF="$DATA_DIR/config.env"
PENDING="$DATA_DIR/.pending"
ROLLED_BACK="$DATA_DIR/.rolled_back"

until [ "$(getprop sys.boot_completed)" = "1" ]; do
    sleep 2
done

mkdir -p "$DATA_DIR/profiles"

set_conf_key() {
    if grep -q "^$1=" "$CONF"; then
        sed -i "s|^$1=.*|$1=$2|" "$CONF"
    else
        echo "$1=$2" >> "$CONF"
    fi
}

if [ -f "$CONF" ]; then
    # shellcheck disable=SC1090
    . "$CONF"
fi

if [ "${BOOTLOOP_GUARD:-1}" = "0" ]; then
    rm -f "$PENDING"
    sh "$MODDIR/apply.sh" apply
    exit 0
fi

if [ -f "$PENDING" ]; then
    # Previous boot crashed within 45s after applying OC/UV/thermal; roll back safely.
    if [ -f "$CONF" ]; then
        for k in OC GPU_OC DSU_OC THERMAL_OC UV UV_LIT UV_BIG UV_DSU UV_GPU; do
            set_conf_key "$k" "0"
        done
        for k in CPU_LIT_GOV CPU_BIG_GOV CPU_LIT_MIN CPU_BIG_MIN CPU_LIT_MAX CPU_BIG_MAX GPU_MIN SWAPPINESS DIRTY_RATIO VFS_PRESSURE; do
            set_conf_key "$k" ""
        done
        set_conf_key "GPU_GOV" "Interactive"
    fi
    rm -f "$PENDING"
    touch "$ROLLED_BACK"
    sh "$MODDIR/apply.sh" apply
    exit 0
fi

touch "$PENDING"
sh "$MODDIR/apply.sh" apply
sleep 45
rm -f "$PENDING"

# Lightweight watcher: auto-switch TCP CC & qdisc when Wi-Fi <-> Cellular changes
(
    LAST_NET=""
    while true; do
        CUR_NET="$(ip route get 1.1.1.1 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -n 1)"
        if [ -n "$CUR_NET" ] && [ "$CUR_NET" != "$LAST_NET" ]; then
            sh "$MODDIR/apply.sh" net_sync
            LAST_NET="$CUR_NET"
        fi
        sleep 15
    done
) >/dev/null 2>&1 &

# Background OTA check once after boot to update module.prop notification line
(
    [ "${OTA_ENABLED:-1}" = "1" ] || exit 0
    sleep 25
    BODY="$(sh "$MODDIR/apply.sh" ota_check 2>/dev/null || true)"
    TAG="$(printf '%s' "$BODY" | sed -n 's/.*"tag"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
    if [ -n "$TAG" ]; then
        CUR_TAG="$(cat "$DATA_DIR/ota_tag" 2>/dev/null | tr -d '[:space:]')"
        if [ "$TAG" != "$CUR_TAG" ]; then
            sh "$MODDIR/apply.sh" ota_badge 1 "$TAG" >/dev/null 2>&1 || true
        else
            sh "$MODDIR/apply.sh" ota_badge 0 "" >/dev/null 2>&1 || true
        fi
    fi
) >/dev/null 2>&1 &
