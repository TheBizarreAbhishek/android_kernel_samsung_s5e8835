#!/system/bin/sh

DATA_DIR="/data/adb/bizarre_companion"
CONF="$DATA_DIR/config.env"
ROLLED_BACK="$DATA_DIR/.rolled_back"

PARAM_DIR="/sys/module/exynos_oc_tune/parameters"
CPU_LIT_MAX_NODE="/sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"
CPU_LIT_CUR_NODE="/sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq"
CPU_BIG_MAX_NODE="/sys/devices/system/cpu/cpufreq/policy4/scaling_max_freq"
CPU_BIG_CUR_NODE="/sys/devices/system/cpu/cpufreq/policy4/scaling_cur_freq"
GPU_MAX_NODE="/sys/kernel/gpu/gpu_max_clock"
GPU_CUR_NODE="/sys/kernel/gpu/gpu_clock"
GPU_GOV_NODE="/sys/kernel/gpu/gpu_governor"
DSU_MAX_NODE="/sys/devices/platform/exynos-dsufreq/dsufreq/scaling_max_freq"
TCP_CC_NODE="/proc/sys/net/ipv4/tcp_congestion_control"
TCP_AVAIL_NODE="/proc/sys/net/ipv4/tcp_available_congestion_control"
QDISC_NODE="/proc/sys/net/core/default_qdisc"
TCP_FO_NODE="/proc/sys/net/ipv4/tcp_fastopen"
TCP_ECN_NODE="/proc/sys/net/ipv4/tcp_ecn"
MGLRU_NODE="/sys/kernel/mm/lru_gen/enabled"
KSM_NODE="/sys/kernel/mm/ksm/run"
FAST_CHARGE_NODE="/sys/class/power_supply/battery/usb_fast_charge"
BAT_TEMP_NODE="/sys/class/power_supply/battery/temp"
BAT_CURR_NODE="/sys/class/power_supply/battery/current_now"
BAT_CAP_NODE="/sys/class/power_supply/battery/capacity"
BAT_STAT_NODE="/sys/class/power_supply/battery/status"
WL_BLOCK_NODE="/sys/class/misc/boeffla_wakelock_blocker/wakelock_blocker"

mkdir -p "$DATA_DIR"

write_default_conf() {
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
}

[ -f "$CONF" ] || write_default_conf

# shellcheck disable=SC1090
. "$CONF"

# Legacy v1.0/v1.1 single-UV migration
if [ -n "${UV:-}" ]; then
    [ -n "${UV_LIT:-}" ] || UV_LIT="$UV"
    [ -n "${UV_BIG:-}" ] || UV_BIG="$UV"
    [ -n "${UV_DSU:-}" ] || UV_DSU="$UV"
    [ -n "${UV_GPU:-}" ] || UV_GPU="$UV"
fi

OC="${OC:-0}"
GPU_OC="${GPU_OC:-0}"
DSU_OC="${DSU_OC:-0}"
THERMAL_OC="${THERMAL_OC:-0}"
GPU_GOV="${GPU_GOV:-Interactive}"
UV_LIT="${UV_LIT:-0}"
UV_BIG="${UV_BIG:-0}"
UV_DSU="${UV_DSU:-0}"
UV_GPU="${UV_GPU:-0}"
TCP_CC="${TCP_CC:-}"
QDISC="${QDISC:-}"
TCP_FO="${TCP_FO:-}"
TCP_ECN="${TCP_ECN:-}"
MGLRU="${MGLRU:-}"
KSM="${KSM:-}"
READ_AHEAD="${READ_AHEAD:-}"
FAST_CHARGE="${FAST_CHARGE:-0}"
WL_BLOCK="${WL_BLOCK:-0}"
WL_LIST="${WL_LIST:-wlan_rx_wake;NETLINK}"

write_val() {
    # Always append newline so 0-byte writes (e.g. clearing wakelock_blocker)
    # still invoke the kernel sysfs store() callback.
    [ -w "$1" ] || return 1
    printf '%s\n' "$2" > "$1" 2>/dev/null
}

read_str() {
    local v
    [ -r "$1" ] || { echo ""; return; }
    v="$(cat "$1" 2>/dev/null | tr -d '\r\n"\\')"
    echo "$v"
}

read_num() {
    local v
    [ -r "$1" ] || { echo "$2"; return; }
    v="$(cat "$1" 2>/dev/null | tr -d '[:space:]')"
    case "$v" in
        ''|*[!0-9-]*) echo "$2" ;;
        *) echo "$v" ;;
    esac
}

read_bool_param() {
    local v
    [ -r "$1" ] || { echo "-1"; return; }
    v="$(cat "$1" 2>/dev/null | tr -d '[:space:]')"
    case "$v" in
        Y|y|1|true|TRUE) echo "1" ;;
        N|n|0|false|FALSE) echo "0" ;;
        *) echo "-1" ;;
    esac
}

read_zone_temp() {
    local want="$1" z tname
    for z in /sys/class/thermal/thermal_zone*; do
        [ -r "$z/type" ] || continue
        tname="$(cat "$z/type" 2>/dev/null | tr -d '[:space:]')"
        if [ "$tname" = "$want" ]; then
            read_num "$z/temp" 0
            return
        fi
    done
    echo "0"
}

find_ra_node() {
    if [ -e /sys/block/sda/queue/read_ahead_kb ]; then
        echo "/sys/block/sda/queue/read_ahead_kb"
    elif [ -e /sys/block/mmcblk0/queue/read_ahead_kb ]; then
        echo "/sys/block/mmcblk0/queue/read_ahead_kb"
    else
        echo ""
    fi
}

sanitize_wl() {
    printf '%s' "$1" | tr -cd 'A-Za-z0-9_;.:-'
}

sanitize_token() {
    printf '%s' "$1" | tr -cd 'A-Za-z0-9_-'
}

set_conf() {
    local k="$1" v="$2"
    if [ "$k" = "WL_LIST" ]; then
        v="\"$v\""
    fi
    if grep -q "^${k}=" "$CONF"; then
        sed -i "s|^${k}=.*|${k}=${v}|" "$CONF"
    else
        echo "${k}=${v}" >> "$CONF"
    fi
}

validate_uv() {
    case "$1" in
        0|-1|-2|-3|-4|-5) echo "$1" ;;
        *) echo "0" ;;
    esac
}

validate_kv() {
    local k="$1" v="$2"
    case "$k" in
        OC|GPU_OC|DSU_OC|THERMAL_OC|FAST_CHARGE|WL_BLOCK|KSM|MGLRU)
            [ "$v" = "1" ] && echo "1" || echo "0"
            ;;
        UV_LIT|UV_BIG|UV_DSU|UV_GPU)
            validate_uv "$v"
            ;;
        GPU_GOV)
            case "$v" in
                Interactive|Booster|Dynamic|Joint|Default) echo "$v" ;;
                *) echo "Interactive" ;;
            esac
            ;;
        TCP_CC)
            sanitize_token "$v"
            ;;
        QDISC)
            case "$v" in
                fq|cake|fq_codel|codel|sfq|pfifo_fast) echo "$v" ;;
                *) echo "" ;;
            esac
            ;;
        TCP_FO)
            case "$v" in
                0|1|3) echo "$v" ;;
                *) echo "" ;;
            esac
            ;;
        TCP_ECN)
            case "$v" in
                0|1|2) echo "$v" ;;
                *) echo "" ;;
            esac
            ;;
        READ_AHEAD)
            case "$v" in
                128|256|512|1024|2048) echo "$v" ;;
                *) echo "" ;;
            esac
            ;;
        WL_LIST)
            sanitize_wl "$v"
            ;;
        *)
            return 1
            ;;
    esac
}

apply_one() {
    local k="$1" v="$2" ra
    case "$k" in
        OC)
            write_val "$PARAM_DIR/oc" "$v" || true
            ;;
        GPU_OC)
            if [ -w "$PARAM_DIR/gpu_oc" ]; then
                write_val "$PARAM_DIR/gpu_oc" "$v" || true
            elif [ "$v" = "1" ]; then
                write_val "$GPU_MAX_NODE" 1053000 || true
            else
                write_val "$GPU_MAX_NODE" 949000 || true
            fi
            ;;
        DSU_OC)
            if [ -w "$PARAM_DIR/dsu_oc" ]; then
                write_val "$PARAM_DIR/dsu_oc" "$v" || true
            elif [ "$v" = "1" ]; then
                write_val "$DSU_MAX_NODE" 1898000 || true
            else
                write_val "$DSU_MAX_NODE" 1196000 || true
            fi
            ;;
        THERMAL_OC)
            write_val "$PARAM_DIR/thermal_oc" "$v" || true
            ;;
        GPU_GOV)
            [ -n "$v" ] && write_val "$GPU_GOV_NODE" "$v" || true
            ;;
        UV_LIT)
            write_val "/sys/kernel/percent_margin/cpucl0_margin_percent" "$v" || true
            ;;
        UV_BIG)
            write_val "/sys/kernel/percent_margin/cpucl1_margin_percent" "$v" || true
            ;;
        UV_DSU)
            write_val "/sys/kernel/percent_margin/dsu_margin_percent" "$v" || true
            ;;
        UV_GPU)
            write_val "/sys/kernel/percent_margin/g3d_margin_percent" "$v" || true
            ;;
        TCP_CC)
            [ -n "$v" ] && write_val "$TCP_CC_NODE" "$v" || true
            ;;
        QDISC)
            [ -n "$v" ] && write_val "$QDISC_NODE" "$v" || true
            ;;
        TCP_FO)
            [ -n "$v" ] && write_val "$TCP_FO_NODE" "$v" || true
            ;;
        TCP_ECN)
            [ -n "$v" ] && write_val "$TCP_ECN_NODE" "$v" || true
            ;;
        MGLRU)
            if [ "$v" = "1" ]; then
                write_val "$MGLRU_NODE" "7" || write_val "$MGLRU_NODE" "y" || true
            elif [ "$v" = "0" ]; then
                write_val "$MGLRU_NODE" "0" || write_val "$MGLRU_NODE" "n" || true
            fi
            ;;
        KSM)
            [ -n "$v" ] && write_val "$KSM_NODE" "$v" || true
            ;;
        READ_AHEAD)
            ra="$(find_ra_node)"
            [ -n "$ra" ] && [ -n "$v" ] && write_val "$ra" "$v" || true
            ;;
        FAST_CHARGE)
            write_val "$FAST_CHARGE_NODE" "$v" || true
            ;;
        WL_BLOCK)
            if [ "$v" = "1" ]; then
                local list_clean
                list_clean="$(sanitize_wl "$WL_LIST")"
                write_val "$WL_BLOCK_NODE" "$list_clean" || true
            else
                write_val "$WL_BLOCK_NODE" "" || true
            fi
            ;;
        WL_LIST)
            if [ "$WL_BLOCK" = "1" ]; then
                write_val "$WL_BLOCK_NODE" "$v" || true
            fi
            ;;
    esac
}

apply_all() {
    apply_one OC "$OC"
    apply_one GPU_OC "$GPU_OC"
    apply_one DSU_OC "$DSU_OC"
    apply_one THERMAL_OC "$THERMAL_OC"
    apply_one GPU_GOV "$GPU_GOV"
    apply_one UV_LIT "$UV_LIT"
    apply_one UV_BIG "$UV_BIG"
    apply_one UV_DSU "$UV_DSU"
    apply_one UV_GPU "$UV_GPU"
    [ -n "$TCP_CC" ] && apply_one TCP_CC "$TCP_CC"
    [ -n "$QDISC" ] && apply_one QDISC "$QDISC"
    [ -n "$TCP_FO" ] && apply_one TCP_FO "$TCP_FO"
    [ -n "$TCP_ECN" ] && apply_one TCP_ECN "$TCP_ECN"
    [ -n "$MGLRU" ] && apply_one MGLRU "$MGLRU"
    [ -n "$KSM" ] && apply_one KSM "$KSM"
    [ -n "$READ_AHEAD" ] && apply_one READ_AHEAD "$READ_AHEAD"
    apply_one FAST_CHARGE "$FAST_CHARGE"
    apply_one WL_BLOCK "$WL_BLOCK"
}

apply_pair() {
    local k="$1" v="$2" mode="$3"
    if [ "$mode" != "test" ]; then
        set_conf "$k" "$v"
    fi
    eval "${k}=\"\$v\""
    apply_one "$k" "$v"
}

case "$1" in
    apply)
        apply_all
        ;;
    set)
        KEY="$2"
        RAW_VAL="$3"
        MODE="${4:-persist}"
        VAL="$(validate_kv "$KEY" "$RAW_VAL")" || { echo "Invalid key: $KEY" >&2; exit 1; }
        apply_pair "$KEY" "$VAL" "$MODE"
        ;;
    uv_all)
        VAL="$(validate_uv "$2")"
        MODE="${3:-persist}"
        for k in UV_LIT UV_BIG UV_DSU UV_GPU; do
            apply_pair "$k" "$VAL" "$MODE"
        done
        ;;
    profile)
        PROF="$2"
        MODE="${3:-persist}"
        case "$PROF" in
            stock)
                apply_pair OC 0 "$MODE"
                apply_pair GPU_OC 0 "$MODE"
                apply_pair DSU_OC 0 "$MODE"
                apply_pair THERMAL_OC 0 "$MODE"
                apply_pair GPU_GOV Interactive "$MODE"
                apply_pair UV_LIT 0 "$MODE"
                apply_pair UV_BIG 0 "$MODE"
                apply_pair UV_DSU 0 "$MODE"
                apply_pair UV_GPU 0 "$MODE"
                ;;
            gaming)
                apply_pair OC 1 "$MODE"
                apply_pair GPU_OC 1 "$MODE"
                apply_pair DSU_OC 1 "$MODE"
                apply_pair THERMAL_OC 1 "$MODE"
                apply_pair GPU_GOV Booster "$MODE"
                if grep -qw bbr3 "$TCP_AVAIL_NODE" 2>/dev/null; then
                    apply_pair TCP_CC bbr3 "$MODE"
                elif grep -qw bbr "$TCP_AVAIL_NODE" 2>/dev/null; then
                    apply_pair TCP_CC bbr "$MODE"
                fi
                apply_pair QDISC cake "$MODE"
                apply_pair TCP_FO 3 "$MODE"
                ;;
            battery)
                apply_pair OC 0 "$MODE"
                apply_pair GPU_OC 0 "$MODE"
                apply_pair DSU_OC 0 "$MODE"
                apply_pair THERMAL_OC 0 "$MODE"
                apply_pair GPU_GOV Interactive "$MODE"
                apply_pair UV_LIT -2 "$MODE"
                apply_pair UV_BIG -2 "$MODE"
                apply_pair UV_DSU -2 "$MODE"
                apply_pair UV_GPU -2 "$MODE"
                apply_pair KSM 0 "$MODE"
                apply_pair WL_BLOCK 1 "$MODE"
                ;;
            *)
                echo "Invalid profile: $PROF" >&2
                exit 1
                ;;
        esac
        ;;
    reset)
        write_default_conf
        rm -f "$ROLLED_BACK"
        # shellcheck disable=SC1090
        . "$CONF"
        apply_all
        ;;
    dismiss_rollback)
        rm -f "$ROLLED_BACK"
        ;;
    status|*)
        KVER="$(uname -r 2>/dev/null | tr -d '\r\n"\\')"
        [ -n "$KVER" ] || KVER="Bizarre Kernel"

        CPU_LIT_MAX="$(read_num "$CPU_LIT_MAX_NODE" 0)"
        CPU_LIT_CUR="$(read_num "$CPU_LIT_CUR_NODE" 0)"
        CPU_BIG_MAX="$(read_num "$CPU_BIG_MAX_NODE" 0)"
        CPU_BIG_CUR="$(read_num "$CPU_BIG_CUR_NODE" 0)"
        GPU_MAX="$(read_num "$GPU_MAX_NODE" 0)"
        GPU_CUR="$(read_num "$GPU_CUR_NODE" 0)"
        GPU_GOV_CUR="$(read_str "$GPU_GOV_NODE")"

        DSU_LIVE="$(read_bool_param "$PARAM_DIR/dsu_oc")"
        if [ "$DSU_LIVE" = "1" ]; then
            DSU_MAX="1898000"
        elif [ "$DSU_LIVE" = "0" ]; then
            DSU_MAX="1196000"
        else
            DSU_MAX="$(read_num "$DSU_MAX_NODE" 0)"
        fi

        OC_LIVE="$(read_bool_param "$PARAM_DIR/oc")"
        GPU_LIVE="$(read_bool_param "$PARAM_DIR/gpu_oc")"
        THERMAL_LIVE="$(read_bool_param "$PARAM_DIR/thermal_oc")"

        SUP_OC=0; [ -w "$PARAM_DIR/oc" ] && SUP_OC=1
        SUP_GPU=0; [ -w "$PARAM_DIR/gpu_oc" ] && SUP_GPU=1
        SUP_DSU=0; [ -w "$PARAM_DIR/dsu_oc" ] && SUP_DSU=1
        SUP_THERMAL=0; [ -w "$PARAM_DIR/thermal_oc" ] && SUP_THERMAL=1

        UV_LIT_CUR="$(read_num "/sys/kernel/percent_margin/cpucl0_margin_percent" 0)"
        UV_BIG_CUR="$(read_num "/sys/kernel/percent_margin/cpucl1_margin_percent" 0)"
        UV_DSU_CUR="$(read_num "/sys/kernel/percent_margin/dsu_margin_percent" 0)"
        UV_GPU_CUR="$(read_num "/sys/kernel/percent_margin/g3d_margin_percent" 0)"

        T_BIG="$(read_zone_temp "BIG")"
        T_LIT="$(read_zone_temp "LITTLE")"
        T_G3D="$(read_zone_temp "G3D")"

        BAT_CAP="$(read_num "$BAT_CAP_NODE" 0)"
        BAT_TEMP="$(read_num "$BAT_TEMP_NODE" 0)"
        BAT_CURR="$(read_num "$BAT_CURR_NODE" 0)"
        BAT_STAT="$(read_str "$BAT_STAT_NODE")"

        TCP_CUR="$(read_str "$TCP_CC_NODE")"
        TCP_AVAIL="$(read_str "$TCP_AVAIL_NODE")"
        QDISC_CUR="$(read_str "$QDISC_NODE")"
        TCP_FO_CUR="$(read_num "$TCP_FO_NODE" -1)"
        TCP_ECN_CUR="$(read_num "$TCP_ECN_NODE" -1)"

        MGLRU_RAW="$(read_str "$MGLRU_NODE")"
        MGLRU_CUR=-1
        if [ -r "$MGLRU_NODE" ]; then
            case "$MGLRU_RAW" in
                0|0x0000|0x0|n|N) MGLRU_CUR=0 ;;
                *) MGLRU_CUR=1 ;;
            esac
        fi
        KSM_CUR="$(read_num "$KSM_NODE" -1)"

        RA_NODE="$(find_ra_node)"
        RA_CUR=0
        [ -n "$RA_NODE" ] && RA_CUR="$(read_num "$RA_NODE" 0)"

        RB=0
        [ -f "$ROLLED_BACK" ] && RB=1

        WL_LIST_SAFE="$(sanitize_wl "$WL_LIST")"
        WL_LIVE="$(read_str "$WL_BLOCK_NODE")"
        WL_LIVE_SAFE="$(sanitize_wl "$WL_LIVE")"

        printf '{"kernel":"%s","rolled_back":%s,"cpu_lit_max":%s,"cpu_lit_cur":%s,"cpu_big_max":%s,"cpu_big_cur":%s,"gpu_max":%s,"gpu_cur":%s,"gpu_gov_cur":"%s","dsu_max":%s,"t_big":%s,"t_lit":%s,"t_g3d":%s,"bat_cap":%s,"bat_temp":%s,"bat_curr":%s,"bat_stat":"%s","oc_live":%s,"gpu_live":%s,"dsu_live":%s,"thermal_live":%s,"sup_oc":%s,"sup_gpu":%s,"sup_dsu":%s,"sup_thermal":%s,"uv_lit_cur":%s,"uv_big_cur":%s,"uv_dsu_cur":%s,"uv_gpu_cur":%s,"tcp_cur":"%s","tcp_avail":"%s","qdisc_cur":"%s","tcp_fo_cur":%s,"tcp_ecn_cur":%s,"mglru_cur":%s,"ksm_cur":%s,"ra_cur":%s,"wl_live":"%s","OC":%s,"GPU_OC":%s,"DSU_OC":%s,"THERMAL_OC":%s,"GPU_GOV":"%s","UV_LIT":%s,"UV_BIG":%s,"UV_DSU":%s,"UV_GPU":%s,"TCP_CC":"%s","QDISC":"%s","TCP_FO":"%s","TCP_ECN":"%s","FAST_CHARGE":%s,"WL_BLOCK":%s,"WL_LIST":"%s"}\n' \
            "$KVER" "$RB" "$CPU_LIT_MAX" "$CPU_LIT_CUR" "$CPU_BIG_MAX" "$CPU_BIG_CUR" \
            "$GPU_MAX" "$GPU_CUR" "$GPU_GOV_CUR" "$DSU_MAX" \
            "$T_BIG" "$T_LIT" "$T_G3D" \
            "$BAT_CAP" "$BAT_TEMP" "$BAT_CURR" "$BAT_STAT" \
            "$OC_LIVE" "$GPU_LIVE" "$DSU_LIVE" "$THERMAL_LIVE" \
            "$SUP_OC" "$SUP_GPU" "$SUP_DSU" "$SUP_THERMAL" \
            "$UV_LIT_CUR" "$UV_BIG_CUR" "$UV_DSU_CUR" "$UV_GPU_CUR" \
            "$TCP_CUR" "$TCP_AVAIL" "$QDISC_CUR" "$TCP_FO_CUR" "$TCP_ECN_CUR" "$MGLRU_CUR" "$KSM_CUR" "$RA_CUR" "$WL_LIVE_SAFE" \
            "$OC" "$GPU_OC" "$DSU_OC" "$THERMAL_OC" "$GPU_GOV" \
            "$UV_LIT" "$UV_BIG" "$UV_DSU" "$UV_GPU" \
            "$TCP_CC" "$QDISC" "$TCP_FO" "$TCP_ECN" "$FAST_CHARGE" "$WL_BLOCK" "$WL_LIST_SAFE"
        ;;
esac
