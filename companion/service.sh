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

if [ "${BOOT_SAVE:-1}" = "0" ]; then
    # Boot Save is OFF — always boot cleanly on Stock defaults.
    rm -f "$PENDING"
elif [ "${BOOTLOOP_GUARD:-1}" = "0" ]; then
    rm -f "$PENDING"
    sh "$MODDIR/apply.sh" apply
elif [ -f "$PENDING" ]; then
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
else
    touch "$PENDING"
    sh "$MODDIR/apply.sh" apply
    sleep 45
    rm -f "$PENDING"
fi

# Lightweight watcher: auto-switch TCP CC & qdisc when Wi-Fi <-> Cellular changes (only when Boot Save is ON)
if [ "${BOOT_SAVE:-1}" != "0" ]; then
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
fi

# Background OTA check (25s after boot, then every 6h) — updates module.prop description without opening Companion
(
    sleep 25
    while true; do
        OTA_ON=1
        if [ -f "$CONF" ]; then
            _oe="$(sed -n 's/^OTA_ENABLED=//p' "$CONF" | tail -n 1 | tr -d '[:space:]')"
            [ "$_oe" = "0" ] && OTA_ON=0
        fi
        if [ "$OTA_ON" = "1" ]; then
            BODY="$(sh "$MODDIR/apply.sh" ota_check 2>/dev/null || true)"
            TAG="$(printf '%s' "$BODY" | sed -n 's/.*"tag"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
            if [ -n "$TAG" ]; then
                CUR_TAG="$(cat "$DATA_DIR/ota_tag" 2>/dev/null | tr -d '[:space:]')"
                if [ -z "$CUR_TAG" ] && [ -r /proc/version ]; then
                    CUR_TAG="$(awk '/bizarrekernel/{
                        m["Jan"]="01"; m["Feb"]="02"; m["Mar"]="03"; m["Apr"]="04";
                        m["May"]="05"; m["Jun"]="06"; m["Jul"]="07"; m["Aug"]="08";
                        m["Sep"]="09"; m["Oct"]="10"; m["Nov"]="11"; m["Dec"]="12";
                        for (i=1; i<=NF; i++) {
                            if ($i in m && (i+4)<=NF && $(i+4) ~ /^20[0-9][0-9]$/) {
                                printf "%s-%s-%02d", $(i+4), m[$i], $(i+1)+0; exit;
                            }
                        }
                    }' /proc/version 2>/dev/null)"
                fi
                if [ -z "$CUR_TAG" ] || awk -v a="$TAG" -v b="$CUR_TAG" 'BEGIN{exit !(a > b)}'; then
                    sh "$MODDIR/apply.sh" ota_badge 1 "$TAG" >/dev/null 2>&1 || true
                else
                    sh "$MODDIR/apply.sh" ota_badge 0 "" >/dev/null 2>&1 || true
                fi
            fi
        fi
        sleep 21600
    done
) >/dev/null 2>&1 &
