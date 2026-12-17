#!/system/bin/sh

DATA_DIR="/data/adb/bizarre_companion"
CONF="$DATA_DIR/config.env"

mkdir -p "$DATA_DIR"
[ -f "$CONF" ] || cat <<'EOF' > "$CONF"
OC=0
GPU_OC=0
DSU_OC=0
UV=0
FAST_CHARGE=0
WL_BLOCK=0
EOF

# shellcheck disable=SC1090
. "$CONF"

write_val() {
    [ -w "$1" ] && printf '%s' "$2" > "$1" 2>/dev/null || true
}

apply_all() {
    if [ "${OC:-0}" = "1" ]; then
        write_val /sys/module/exynos_oc_tune/parameters/oc 1
    else
        write_val /sys/module/exynos_oc_tune/parameters/oc 0
    fi

    if [ "${GPU_OC:-0}" = "1" ]; then
        write_val /sys/kernel/gpu/gpu_max_clock 1053000
    else
        write_val /sys/kernel/gpu/gpu_max_clock 949000
    fi

    if [ "${DSU_OC:-0}" = "1" ]; then
        write_val /sys/devices/platform/exynos-dsufreq/dsufreq/scaling_max_freq 1898000
    else
        write_val /sys/devices/platform/exynos-dsufreq/dsufreq/scaling_max_freq 1196000
    fi

    UV_VAL="${UV:-0}"
    for m in cpucl0 cpucl1 dsu g3d; do
        write_val "/sys/kernel/percent_margin/${m}_margin_percent" "$UV_VAL"
    done

    if [ "${FAST_CHARGE:-0}" = "1" ]; then
        write_val /sys/class/power_supply/battery/usb_fast_charge 1
    else
        write_val /sys/class/power_supply/battery/usb_fast_charge 0
    fi

    if [ "${WL_BLOCK:-0}" = "1" ]; then
        write_val /sys/class/misc/boeffla_wakelock_blocker/wakelock_blocker "wlan_rx_wake;NETLINK"
    else
        write_val /sys/class/misc/boeffla_wakelock_blocker/wakelock_blocker ""
    fi
}

case "$1" in
    apply)
        apply_all
        ;;
    set)
        KEY="$2"
        VAL="$3"
        case "$KEY" in
            OC|GPU_OC|DSU_OC|FAST_CHARGE|WL_BLOCK)
                [ "$VAL" = "1" ] || VAL="0"
                ;;
            UV)
                case "$VAL" in
                    0|-1|-2|-3) ;;
                    *) VAL="0" ;;
                esac
                ;;
            *)
                exit 1
                ;;
        esac
        if grep -q "^${KEY}=" "$CONF"; then
            sed -i "s/^${KEY}=.*/${KEY}=${VAL}/" "$CONF"
        else
            echo "${KEY}=${VAL}" >> "$CONF"
        fi
        # shellcheck disable=SC1090
        . "$CONF"
        apply_all
        ;;
    status|*)
        KVER="$(uname -r)"
        CPU_BIG="$(cat /sys/devices/system/cpu/cpufreq/policy4/scaling_max_freq 2>/dev/null || echo 0)"
        GPU_MAX="$(cat /sys/kernel/gpu/gpu_max_clock 2>/dev/null || echo 0)"
        DSU_MAX="$(cat /sys/devices/platform/exynos-dsufreq/dsufreq/scaling_max_freq 2>/dev/null || echo 0)"
        UV_CUR="$(cat /sys/kernel/percent_margin/cpucl1_margin_percent 2>/dev/null || echo 0)"
        printf '{"kernel":"%s","cpu_big":"%s","gpu_max":"%s","dsu_max":"%s","uv_cur":"%s","OC":%s,"GPU_OC":%s,"DSU_OC":%s,"UV":%s,"FAST_CHARGE":%s,"WL_BLOCK":%s}\n' \
            "$KVER" "$CPU_BIG" "$GPU_MAX" "$DSU_MAX" "$UV_CUR" \
            "${OC:-0}" "${GPU_OC:-0}" "${DSU_OC:-0}" "${UV:-0}" "${FAST_CHARGE:-0}" "${WL_BLOCK:-0}"
        ;;
esac
