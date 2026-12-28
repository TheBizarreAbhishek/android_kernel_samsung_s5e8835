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

# Let Samsung init.ramplus.rc (swapon_all /vendor/etc/fstab.ramplus) finish attaching
# zram0 backing_dev before Companion applies ZRAM_SIZE, avoiding a boot-time race.
_ram_exp="$(getprop persist.sys.zram.ram_expand_size 2>/dev/null | tr -cd '0-9')"
if [ -n "$_ram_exp" ] && [ "$_ram_exp" -gt 0 ] && [ -r /sys/block/zram0/backing_dev ]; then
    _w=0
    while [ "$_w" -lt 15 ]; do
        IFS= read -r _bd < /sys/block/zram0/backing_dev 2>/dev/null || _bd=""
        [ -n "$_bd" ] && [ "$_bd" != "none" ] && break
        _w=$((_w + 1))
        sleep 1
    done
    sleep 2
fi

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

# Lightweight watcher: auto-switch TCP CC & qdisc when Wi-Fi <-> Cellular changes
# AND re-enforce user-configured CPU max freq when Samsung sdhms/powerhal silently
# lowers scaling_max_freq (thermal-guarded: skipped if BIG temp >= 75 C).
if [ "${BOOT_SAVE:-1}" != "0" ]; then
    if [ -x "$MODDIR/bin/bizarre-companion" ]; then
        "$MODDIR/bin/bizarre-companion" daemon "$MODDIR/apply.sh" >/dev/null 2>&1 &
    else
(
    LAST_NET=""
    read_big_temp() {
        for z in /sys/class/thermal/thermal_zone*; do
            [ -r "$z/type" ] && [ -r "$z/temp" ] || continue
            IFS= read -r _ty < "$z/type" 2>/dev/null || continue
            if [ "$_ty" = "BIG" ]; then
                IFS= read -r _tv < "$z/temp" 2>/dev/null || echo 0
                printf '%s' "${_tv:-0}"
                return
            fi
        done
        echo 0
    }
    enforce_cpu_max() {
        [ -f "$CONF" ] || return 0
        _tb="$(read_big_temp)"
        case "$_tb" in ''|*[!0-9]*) _tb=0 ;; esac
        [ "$_tb" -ge 75000 ] && return 0
        _c_lit="$(sed -n 's/^CPU_LIT_MAX=//p' "$CONF" | tail -n 1 | tr -cd '0-9')"
        _c_big="$(sed -n 's/^CPU_BIG_MAX=//p' "$CONF" | tail -n 1 | tr -cd '0-9')"
        if [ -n "$_c_lit" ] && [ -w /sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq ]; then
            IFS= read -r _cur0 < /sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq 2>/dev/null || _cur0=0
            [ "$_cur0" != "$_c_lit" ] && printf '%s\n' "$_c_lit" > /sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq 2>/dev/null || true
        fi
        if [ -n "$_c_big" ] && [ -w /sys/devices/system/cpu/cpufreq/policy4/scaling_max_freq ]; then
            IFS= read -r _cur4 < /sys/devices/system/cpu/cpufreq/policy4/scaling_max_freq 2>/dev/null || _cur4=0
            [ "$_cur4" != "$_c_big" ] && printf '%s\n' "$_c_big" > /sys/devices/system/cpu/cpufreq/policy4/scaling_max_freq 2>/dev/null || true
        fi
    }
    while true; do
        CUR_NET="$(ip route get 1.1.1.1 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -n 1)"
        if [ -n "$CUR_NET" ] && [ "$CUR_NET" != "$LAST_NET" ]; then
            sh "$MODDIR/apply.sh" net_sync
            LAST_NET="$CUR_NET"
        fi
        enforce_cpu_max
        sleep 15
    done
) >/dev/null 2>&1 &
    fi
fi

# Background OTA check — waits for network, retries every 60s until success, then every 12h.
# Updates module.prop description automatically so KSU shows kernel updates without opening Companion.
(
    sleep 15
    while true; do
        OTA_ON=1
        if [ -f "$CONF" ]; then
            _oe="$(sed -n 's/^OTA_ENABLED=//p' "$CONF" | tail -n 1 | tr -d '[:space:]')"
            [ "$_oe" = "0" ] && OTA_ON=0
        fi
        if [ "$OTA_ON" = "0" ]; then
            sleep 43200
            continue
        fi
        # Wait briefly for an active route after boot before hitting GitHub
        _tries=0
        while [ "$_tries" -lt 12 ]; do
            _dev="$(ip route get 1.1.1.1 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -n 1)"
            [ -n "$_dev" ] && break
            _tries=$((_tries + 1))
            sleep 5
        done
        if sh "$MODDIR/apply.sh" ota_refresh_badge >/dev/null 2>&1; then
            sleep 43200
        else
            sleep 60
        fi
    done
) >/dev/null 2>&1 &
