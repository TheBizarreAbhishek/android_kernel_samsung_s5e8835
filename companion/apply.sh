#!/system/bin/sh

DATA_DIR="/data/adb/bizarre_companion"
PROF_DIR="$DATA_DIR/profiles"
CONF="$DATA_DIR/config.env"
ROLLED_BACK="$DATA_DIR/.rolled_back"

PARAM_DIR="/sys/module/exynos_oc_tune/parameters"
CPU0="/sys/devices/system/cpu/cpufreq/policy0"
CPU4="/sys/devices/system/cpu/cpufreq/policy4"
GPU_MAX_NODE="/sys/kernel/gpu/gpu_max_clock"
GPU_MIN_NODE="/sys/kernel/gpu/gpu_min_clock"
GPU_CUR_NODE="/sys/kernel/gpu/gpu_clock"
GPU_GOV_NODE="/sys/kernel/gpu/gpu_governor"
GPU_TABLE_NODE="/sys/kernel/gpu/gpu_freq_table"
DSU_MAX_NODE="/sys/devices/platform/exynos-dsufreq/dsufreq/scaling_max_freq"
DSU_CUR_NODE="/sys/devices/platform/exynos-dsufreq/dsufreq/scaling_cur_freq"
TCP_CC_NODE="/proc/sys/net/ipv4/tcp_congestion_control"
TCP_AVAIL_NODE="/proc/sys/net/ipv4/tcp_available_congestion_control"
QDISC_NODE="/proc/sys/net/core/default_qdisc"
TCP_FO_NODE="/proc/sys/net/ipv4/tcp_fastopen"
TCP_ECN_NODE="/proc/sys/net/ipv4/tcp_ecn"
MGLRU_NODE="/sys/kernel/mm/lru_gen/enabled"
KSM_NODE="/sys/kernel/mm/ksm/run"
SWAP_NODE="/proc/sys/vm/swappiness"
DIRTY_NODE="/proc/sys/vm/dirty_ratio"
VFS_NODE="/proc/sys/vm/vfs_cache_pressure"
FAST_CHARGE_NODE="/sys/class/power_supply/battery/usb_fast_charge"
BAT_TEMP_NODE="/sys/class/power_supply/battery/temp"
BAT_CURR_NODE="/sys/class/power_supply/battery/current_now"
BAT_CAP_NODE="/sys/class/power_supply/battery/capacity"
BAT_STAT_NODE="/sys/class/power_supply/battery/status"
WL_BLOCK_NODE="/sys/class/misc/boeffla_wakelock_blocker/wakelock_blocker"

mkdir -p "$PROF_DIR"

write_default_conf() {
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
GPU_MIN="${GPU_MIN:-}"
UV_LIT="${UV_LIT:-0}"
UV_BIG="${UV_BIG:-0}"
UV_DSU="${UV_DSU:-0}"
UV_GPU="${UV_GPU:-0}"
CPU_LIT_GOV="${CPU_LIT_GOV:-}"
CPU_BIG_GOV="${CPU_BIG_GOV:-}"
CPU_LIT_MIN="${CPU_LIT_MIN:-}"
CPU_BIG_MIN="${CPU_BIG_MIN:-}"
TCP_CC="${TCP_CC:-}"
QDISC="${QDISC:-}"
WIFI_TCP="${WIFI_TCP:-$TCP_CC}"
WIFI_QDISC="${WIFI_QDISC:-$QDISC}"
CELL_TCP="${CELL_TCP:-$TCP_CC}"
CELL_QDISC="${CELL_QDISC:-$QDISC}"
TCP_FO="${TCP_FO:-}"
TCP_ECN="${TCP_ECN:-}"
MGLRU="${MGLRU:-}"
KSM="${KSM:-}"
SWAPPINESS="${SWAPPINESS:-}"
DIRTY_RATIO="${DIRTY_RATIO:-}"
VFS_PRESSURE="${VFS_PRESSURE:-}"
IO_SCHED="${IO_SCHED:-}"
READ_AHEAD="${READ_AHEAD:-}"
FAST_CHARGE="${FAST_CHARGE:-0}"
WL_BLOCK="${WL_BLOCK:-0}"
WL_LIST="${WL_LIST:-wlan_rx_wake;NETLINK}"
OTA_ENABLED="${OTA_ENABLED:-1}"
OTA_VARIANT="${OTA_VARIANT:-ksu-susfs}"
BOOTLOOP_GUARD="${BOOTLOOP_GUARD:-1}"
LIQUID_GLASS="${LIQUID_GLASS:-0}"

write_val() {
    [ -w "$1" ] || return 1
    printf '%s\n' "$2" > "$1" 2>/dev/null
}

read_str() {
    [ -r "$1" ] || { echo ""; return; }
    cat "$1" 2>/dev/null | tr -d '\r\n"\\'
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

find_blk_queue() {
    if [ -d /sys/block/sda/queue ]; then
        echo "/sys/block/sda/queue"
    elif [ -d /sys/block/mmcblk0/queue ]; then
        echo "/sys/block/mmcblk0/queue"
    else
        echo ""
    fi
}

parse_bracket_active() {
    # Extracts active token from "[mq-deadline] kyber none"
    sed -n 's/.*\[\([^]]*\)\].*/\1/p' 2>/dev/null | head -n 1
}

detect_net_type() {
    local dev=""
    if command -v ip >/dev/null 2>&1; then
        dev="$(ip route get 1.1.1.1 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -n 1)"
    fi
    case "$dev" in
        wlan*|swlan*) echo "wifi" ;;
        rmnet*|ccmni*|pdp*) echo "cell" ;;
        *) echo "unknown" ;;
    esac
}

apply_tc_iface() {
    local iface="$1" q="$2"
    [ -n "$q" ] || return 0
    command -v tc >/dev/null 2>&1 || return 0
    [ -d "/sys/class/net/$iface" ] || return 0
    tc qdisc replace dev "$iface" root "$q" >/dev/null 2>&1 || true
}

apply_net_active() {
    local ntype="$1"
    if [ "$ntype" = "wifi" ]; then
        [ -n "$WIFI_TCP" ] && write_val "$TCP_CC_NODE" "$WIFI_TCP" || true
        [ -n "$WIFI_QDISC" ] && write_val "$QDISC_NODE" "$WIFI_QDISC" || true
        [ -n "$WIFI_QDISC" ] && apply_tc_iface wlan0 "$WIFI_QDISC"
    elif [ "$ntype" = "cell" ]; then
        [ -n "$CELL_TCP" ] && write_val "$TCP_CC_NODE" "$CELL_TCP" || true
        [ -n "$CELL_QDISC" ] && write_val "$QDISC_NODE" "$CELL_QDISC" || true
        if [ -n "$CELL_QDISC" ]; then
            for i in /sys/class/net/rmnet* /sys/class/net/ccmni*; do
                [ -d "$i" ] || continue
                apply_tc_iface "$(basename "$i")" "$CELL_QDISC"
            done
        fi
    fi
}

sanitize_wl() { printf '%s' "$1" | tr -cd 'A-Za-z0-9_;.:-'; }
sanitize_token() { printf '%s' "$1" | tr -cd 'A-Za-z0-9_-'; }
sanitize_prof() { printf '%s' "$1" | tr -cd 'A-Za-z0-9_-' | cut -c1-24; }
sanitize_num() {
    case "$1" in
        ''|*[!0-9]*) echo "" ;;
        *) echo "$1" ;;
    esac
}

set_conf() {
    local k="$1" v="$2"
    [ "$k" = "WL_LIST" ] && v="\"$v\""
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

validate_range() {
    local v="$1" lo="$2" hi="$3"
    v="$(sanitize_num "$v")"
    [ -n "$v" ] || { echo ""; return; }
    if [ "$v" -ge "$lo" ] && [ "$v" -le "$hi" ]; then
        echo "$v"
    else
        echo ""
    fi
}

validate_kv() {
    local k="$1" v="$2"
    case "$k" in
        OC|GPU_OC|DSU_OC|THERMAL_OC|FAST_CHARGE|WL_BLOCK|KSM|MGLRU|BOOTLOOP_GUARD|OTA_ENABLED|LIQUID_GLASS)
            [ "$v" = "1" ] && echo "1" || echo "0"
            ;;
        UV_LIT|UV_BIG|UV_DSU|UV_GPU)
            validate_uv "$v"
            ;;
        GPU_GOV)
            case "$v" in
                Interactive|Booster|Dynamic|Joint|Static|Default) echo "$v" ;;
                *) echo "Interactive" ;;
            esac
            ;;
        CPU_LIT_GOV|CPU_BIG_GOV|TCP_CC|WIFI_TCP|CELL_TCP|IO_SCHED)
            sanitize_token "$v"
            ;;
        CPU_LIT_MIN|CPU_BIG_MIN|GPU_MIN)
            sanitize_num "$v"
            ;;
        QDISC|WIFI_QDISC|CELL_QDISC)
            case "$v" in
                fq|cake|fq_codel|codel|sfq|prio|pfifo_fast) echo "$v" ;;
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
        SWAPPINESS)
            validate_range "$v" 0 200
            ;;
        DIRTY_RATIO)
            validate_range "$v" 1 80
            ;;
        VFS_PRESSURE)
            validate_range "$v" 10 300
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
        OTA_VARIANT)
            case "$v" in
                clean|permissive|apatch|ksu|ksunext|ksu-susfs|ksunext-susfs) echo "$v" ;;
                *) echo "ksu-susfs" ;;
            esac
            ;;
        *)
            return 1
            ;;
    esac
}

apply_one() {
    local k="$1" v="$2" q
    case "$k" in
        OC) write_val "$PARAM_DIR/oc" "$v" || true ;;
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
        THERMAL_OC) write_val "$PARAM_DIR/thermal_oc" "$v" || true ;;
        GPU_GOV) [ -n "$v" ] && write_val "$GPU_GOV_NODE" "$v" || true ;;
        GPU_MIN) [ -n "$v" ] && write_val "$GPU_MIN_NODE" "$v" || true ;;
        CPU_LIT_GOV) [ -n "$v" ] && write_val "$CPU0/scaling_governor" "$v" || true ;;
        CPU_BIG_GOV) [ -n "$v" ] && write_val "$CPU4/scaling_governor" "$v" || true ;;
        CPU_LIT_MIN) [ -n "$v" ] && write_val "$CPU0/scaling_min_freq" "$v" || true ;;
        CPU_BIG_MIN) [ -n "$v" ] && write_val "$CPU4/scaling_min_freq" "$v" || true ;;
        UV_LIT) write_val "/sys/kernel/percent_margin/cpucl0_margin_percent" "$v" || true ;;
        UV_BIG) write_val "/sys/kernel/percent_margin/cpucl1_margin_percent" "$v" || true ;;
        UV_DSU) write_val "/sys/kernel/percent_margin/dsu_margin_percent" "$v" || true ;;
        UV_GPU) write_val "/sys/kernel/percent_margin/g3d_margin_percent" "$v" || true ;;
        TCP_CC) [ -n "$v" ] && write_val "$TCP_CC_NODE" "$v" || true ;;
        QDISC) [ -n "$v" ] && write_val "$QDISC_NODE" "$v" || true ;;
        WIFI_TCP)
            [ "$(detect_net_type)" = "wifi" ] && [ -n "$v" ] && write_val "$TCP_CC_NODE" "$v" || true
            ;;
        CELL_TCP)
            [ "$(detect_net_type)" = "cell" ] && [ -n "$v" ] && write_val "$TCP_CC_NODE" "$v" || true
            ;;
        WIFI_QDISC)
            if [ -n "$v" ]; then
                apply_tc_iface wlan0 "$v"
                [ "$(detect_net_type)" = "wifi" ] && write_val "$QDISC_NODE" "$v" || true
            fi
            ;;
        CELL_QDISC)
            if [ -n "$v" ]; then
                for i in /sys/class/net/rmnet* /sys/class/net/ccmni*; do
                    [ -d "$i" ] || continue
                    apply_tc_iface "$(basename "$i")" "$v"
                done
                [ "$(detect_net_type)" = "cell" ] && write_val "$QDISC_NODE" "$v" || true
            fi
            ;;
        TCP_FO) [ -n "$v" ] && write_val "$TCP_FO_NODE" "$v" || true ;;
        TCP_ECN) [ -n "$v" ] && write_val "$TCP_ECN_NODE" "$v" || true ;;
        MGLRU)
            if [ "$v" = "1" ]; then
                write_val "$MGLRU_NODE" "7" || write_val "$MGLRU_NODE" "y" || true
            elif [ "$v" = "0" ]; then
                write_val "$MGLRU_NODE" "0" || write_val "$MGLRU_NODE" "n" || true
            fi
            ;;
        KSM) [ -n "$v" ] && write_val "$KSM_NODE" "$v" || true ;;
        SWAPPINESS) [ -n "$v" ] && write_val "$SWAP_NODE" "$v" || true ;;
        DIRTY_RATIO) [ -n "$v" ] && write_val "$DIRTY_NODE" "$v" || true ;;
        VFS_PRESSURE) [ -n "$v" ] && write_val "$VFS_NODE" "$v" || true ;;
        IO_SCHED)
            q="$(find_blk_queue)"
            [ -n "$q" ] && [ -n "$v" ] && write_val "$q/scheduler" "$v" || true
            ;;
        READ_AHEAD)
            q="$(find_blk_queue)"
            [ -n "$q" ] && [ -n "$v" ] && write_val "$q/read_ahead_kb" "$v" || true
            ;;
        FAST_CHARGE) write_val "$FAST_CHARGE_NODE" "$v" || true ;;
        WL_BLOCK)
            if [ "$v" = "1" ]; then
                write_val "$WL_BLOCK_NODE" "$(sanitize_wl "$WL_LIST")" || true
            else
                write_val "$WL_BLOCK_NODE" "" || true
            fi
            ;;
        WL_LIST)
            [ "$WL_BLOCK" = "1" ] && write_val "$WL_BLOCK_NODE" "$v" || true
            ;;
        OTA_VARIANT|BOOTLOOP_GUARD|OTA_ENABLED|LIQUID_GLASS)
            true
            ;;
    esac
}

apply_all() {
    apply_one OC "$OC"
    apply_one GPU_OC "$GPU_OC"
    apply_one DSU_OC "$DSU_OC"
    apply_one THERMAL_OC "$THERMAL_OC"
    apply_one GPU_GOV "$GPU_GOV"
    [ -n "$GPU_MIN" ] && apply_one GPU_MIN "$GPU_MIN"
    [ -n "$CPU_LIT_GOV" ] && apply_one CPU_LIT_GOV "$CPU_LIT_GOV"
    [ -n "$CPU_BIG_GOV" ] && apply_one CPU_BIG_GOV "$CPU_BIG_GOV"
    [ -n "$CPU_LIT_MIN" ] && apply_one CPU_LIT_MIN "$CPU_LIT_MIN"
    [ -n "$CPU_BIG_MIN" ] && apply_one CPU_BIG_MIN "$CPU_BIG_MIN"
    apply_one UV_LIT "$UV_LIT"
    apply_one UV_BIG "$UV_BIG"
    apply_one UV_DSU "$UV_DSU"
    apply_one UV_GPU "$UV_GPU"
    [ -n "$TCP_CC" ] && apply_one TCP_CC "$TCP_CC"
    [ -n "$QDISC" ] && apply_one QDISC "$QDISC"
    [ -n "$WIFI_QDISC" ] && apply_tc_iface wlan0 "$WIFI_QDISC"
    if [ -n "$CELL_QDISC" ]; then
        for i in /sys/class/net/rmnet* /sys/class/net/ccmni*; do
            [ -d "$i" ] || continue
            apply_tc_iface "$(basename "$i")" "$CELL_QDISC"
        done
    fi
    apply_net_active "$(detect_net_type)"
    [ -n "$TCP_FO" ] && apply_one TCP_FO "$TCP_FO"
    [ -n "$TCP_ECN" ] && apply_one TCP_ECN "$TCP_ECN"
    [ -n "$MGLRU" ] && apply_one MGLRU "$MGLRU"
    [ -n "$KSM" ] && apply_one KSM "$KSM"
    [ -n "$SWAPPINESS" ] && apply_one SWAPPINESS "$SWAPPINESS"
    [ -n "$DIRTY_RATIO" ] && apply_one DIRTY_RATIO "$DIRTY_RATIO"
    [ -n "$VFS_PRESSURE" ] && apply_one VFS_PRESSURE "$VFS_PRESSURE"
    [ -n "$IO_SCHED" ] && apply_one IO_SCHED "$IO_SCHED"
    [ -n "$READ_AHEAD" ] && apply_one READ_AHEAD "$READ_AHEAD"
    apply_one FAST_CHARGE "$FAST_CHARGE"
    apply_one WL_BLOCK "$WL_BLOCK"
}

apply_pair() {
    local k="$1" v="$2" mode="$3"
    [ "$mode" != "test" ] && set_conf "$k" "$v"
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
                for k in UV_LIT UV_BIG UV_DSU UV_GPU; do apply_pair "$k" 0 "$MODE"; done
                ;;
            balanced)
                apply_pair OC 0 "$MODE"
                apply_pair GPU_OC 0 "$MODE"
                apply_pair DSU_OC 0 "$MODE"
                apply_pair THERMAL_OC 0 "$MODE"
                apply_pair GPU_GOV Interactive "$MODE"
                for k in UV_LIT UV_BIG UV_DSU UV_GPU; do apply_pair "$k" -2 "$MODE"; done
                if grep -qw bbr3 "$TCP_AVAIL_NODE" 2>/dev/null; then
                    apply_pair TCP_CC bbr3 "$MODE"
                elif grep -qw bbr "$TCP_AVAIL_NODE" 2>/dev/null; then
                    apply_pair TCP_CC bbr "$MODE"
                fi
                apply_pair QDISC fq "$MODE"
                apply_pair TCP_FO 3 "$MODE"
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
                apply_pair READ_AHEAD 512 "$MODE"
                ;;
            battery)
                apply_pair OC 0 "$MODE"
                apply_pair GPU_OC 0 "$MODE"
                apply_pair DSU_OC 0 "$MODE"
                apply_pair THERMAL_OC 0 "$MODE"
                apply_pair GPU_GOV Interactive "$MODE"
                for k in UV_LIT UV_BIG UV_DSU UV_GPU; do apply_pair "$k" -2 "$MODE"; done
                apply_pair KSM 0 "$MODE"
                apply_pair WL_BLOCK 1 "$MODE"
                ;;
            max)
                apply_pair OC 1 "$MODE"
                apply_pair GPU_OC 1 "$MODE"
                apply_pair DSU_OC 1 "$MODE"
                apply_pair THERMAL_OC 1 "$MODE"
                apply_pair GPU_GOV Booster "$MODE"
                apply_pair SWAPPINESS 60 "$MODE"
                apply_pair READ_AHEAD 1024 "$MODE"
                if grep -qw bbr3 "$TCP_AVAIL_NODE" 2>/dev/null; then
                    apply_pair TCP_CC bbr3 "$MODE"
                elif grep -qw bbr "$TCP_AVAIL_NODE" 2>/dev/null; then
                    apply_pair TCP_CC bbr "$MODE"
                fi
                apply_pair QDISC cake "$MODE"
                apply_pair TCP_FO 3 "$MODE"
                ;;
            *)
                echo "Invalid profile: $PROF" >&2
                exit 1
                ;;
        esac
        ;;
    profile_save)
        NAME="$(sanitize_prof "$2")"
        [ -n "$NAME" ] || { echo "Invalid name" >&2; exit 1; }
        cp "$CONF" "$PROF_DIR/${NAME}.env"
        ;;
    profile_load)
        NAME="$(sanitize_prof "$2")"
        MODE="${3:-persist}"
        FILE="$PROF_DIR/${NAME}.env"
        [ -f "$FILE" ] || { echo "Profile not found: $NAME" >&2; exit 1; }
        [ "$MODE" != "test" ] && cp "$FILE" "$CONF"
        # shellcheck disable=SC1090
        . "$FILE"
        apply_all
        ;;
    profile_del)
        NAME="$(sanitize_prof "$2")"
        rm -f "$PROF_DIR/${NAME}.env"
        ;;
    net_sync)
        apply_net_active "$(detect_net_type)"
        ;;
    drop_caches)
        sync
        write_val /proc/sys/vm/drop_caches 3 || true
        ;;
    core_set)
        CID="$2"
        VAL="$3"
        case "$CID" in
            1|2|3|4|5|6|7) ;;
            *) echo "Invalid core: $CID" >&2; exit 1 ;;
        esac
        [ "$VAL" = "1" ] || VAL="0"
        write_val "/sys/devices/system/cpu/cpu${CID}/online" "$VAL" || true
        ;;
    cores_preset)
        P="$2"
        case "$P" in
            all)
                for i in 1 2 3 4 5 6 7; do write_val "/sys/devices/system/cpu/cpu${i}/online" 1 || true; done
                ;;
            little)
                for i in 1 2 3; do write_val "/sys/devices/system/cpu/cpu${i}/online" 1 || true; done
                for i in 4 5 6 7; do write_val "/sys/devices/system/cpu/cpu${i}/online" 0 || true; done
                ;;
            halfbig)
                for i in 1 2 3 4 5; do write_val "/sys/devices/system/cpu/cpu${i}/online" 1 || true; done
                for i in 6 7; do write_val "/sys/devices/system/cpu/cpu${i}/online" 0 || true; done
                ;;
            *)
                echo "Invalid preset: $P" >&2; exit 1 ;;
        esac
        ;;
    ota_check)
        command -v curl >/dev/null 2>&1 || { echo '{"error":"no_curl"}'; exit 0; }
        OTA_URL="$(curl -fsSL "https://api.github.com/repos/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases?per_page=15" 2>/dev/null \
            | grep -oE 'https://github\.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases/download/[^"]+/ota\.json' \
            | head -n 1)"
        if [ -z "$OTA_URL" ]; then
            echo '{"error":"no_ota"}'
            exit 0
        fi
        BODY="$(curl -fsSL "$OTA_URL" 2>/dev/null || true)"
        if [ -z "$BODY" ]; then
            echo '{"error":"fetch_failed"}'
            exit 0
        fi
        printf '%s\n' "$BODY"
        ;;
    ota_flash)
        URL="$2"
        EXPECT_SHA="$3"
        KIND="${4:-kernel}"
        case "$URL" in
            https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases/download/*) ;;
            *) echo '{"ok":0,"error":"invalid_url"}'; exit 1 ;;
        esac
        command -v curl >/dev/null 2>&1 || { echo '{"ok":0,"error":"curl_missing"}'; exit 1; }
        OTA_DIR="$DATA_DIR/ota"
        ZIP="$OTA_DIR/update.zip"
        TMP="$OTA_DIR/ak3_tmp"
        rm -rf "$OTA_DIR"
        mkdir -p "$OTA_DIR" "$TMP"
        if ! curl -fSL --retry 2 -o "$ZIP" "$URL" >/dev/null 2>&1; then
            echo '{"ok":0,"error":"download_failed"}'
            exit 1
        fi
        if [ ! -s "$ZIP" ]; then
            echo '{"ok":0,"error":"empty_zip"}'
            exit 1
        fi
        if [ -n "$EXPECT_SHA" ] && command -v sha256sum >/dev/null 2>&1; then
            GOT_SHA="$(sha256sum "$ZIP" | awk '{print $1}')"
            if [ "$GOT_SHA" != "$EXPECT_SHA" ]; then
                echo '{"ok":0,"error":"sha256_mismatch"}'
                exit 1
            fi
        fi
        if command -v unzip >/dev/null 2>&1; then
            if ! unzip -tq "$ZIP" >/dev/null 2>&1; then
                echo '{"ok":0,"error":"corrupt_zip"}'
                exit 1
            fi
        fi
        if [ "$KIND" = "companion" ]; then
            if command -v ksud >/dev/null 2>&1; then
                ksud module install "$ZIP" >/dev/null 2>&1 || { echo '{"ok":0,"error":"ksud_install_failed"}'; exit 1; }
            elif command -v apd >/dev/null 2>&1; then
                apd module install "$ZIP" >/dev/null 2>&1 || { echo '{"ok":0,"error":"apd_install_failed"}'; exit 1; }
            elif command -v magisk >/dev/null 2>&1; then
                magisk --install-module "$ZIP" >/dev/null 2>&1 || { echo '{"ok":0,"error":"magisk_install_failed"}'; exit 1; }
            else
                echo '{"ok":0,"error":"no_module_installer"}'
                exit 1
            fi
            rm -rf "$OTA_DIR"
            echo '{"ok":1,"kind":"companion"}'
            exit 0
        fi
        if ! command -v unzip >/dev/null 2>&1; then
            echo '{"ok":0,"error":"unzip_missing"}'
            exit 1
        fi
        unzip -oq "$ZIP" "META-INF/com/google/android/update-binary" -d "$TMP" >/dev/null 2>&1 || {
            echo '{"ok":0,"error":"no_update_binary"}'
            exit 1
        }
        chmod 0755 "$TMP/META-INF/com/google/android/update-binary"
        if ! sh "$TMP/META-INF/com/google/android/update-binary" 3 1 "$ZIP" >/dev/null 2>&1; then
            echo '{"ok":0,"error":"flash_failed"}'
            exit 1
        fi
        rm -rf "$OTA_DIR"
        echo '{"ok":1,"kind":"kernel"}'
        ;;
    reboot)
        sync
        svc power reboot >/dev/null 2>&1 || reboot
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

        CPU_LIT_MAX="$(read_num "$CPU0/scaling_max_freq" 0)"
        CPU_LIT_MIN_CUR="$(read_num "$CPU0/scaling_min_freq" 0)"
        CPU_LIT_CUR="$(read_num "$CPU0/scaling_cur_freq" 0)"
        CPU_LIT_GOV_CUR="$(read_str "$CPU0/scaling_governor")"
        CPU_LIT_GOVS="$(read_str "$CPU0/scaling_available_governors")"
        CPU_LIT_FREQS="$(read_str "$CPU0/scaling_available_frequencies")"

        CPU_BIG_MAX="$(read_num "$CPU4/scaling_max_freq" 0)"
        CPU_BIG_MIN_CUR="$(read_num "$CPU4/scaling_min_freq" 0)"
        CPU_BIG_CUR="$(read_num "$CPU4/scaling_cur_freq" 0)"
        CPU_BIG_GOV_CUR="$(read_str "$CPU4/scaling_governor")"
        CPU_BIG_GOVS="$(read_str "$CPU4/scaling_available_governors")"
        CPU_BIG_FREQS="$(read_str "$CPU4/scaling_available_frequencies")"

        GPU_MAX="$(read_num "$GPU_MAX_NODE" 0)"
        GPU_MIN_CUR="$(read_num "$GPU_MIN_NODE" 0)"
        GPU_CUR="$(read_num "$GPU_CUR_NODE" 0)"
        GPU_GOV_CUR="$(read_str "$GPU_GOV_NODE")"
        GPU_FREQS="$(read_str "$GPU_TABLE_NODE")"

        DSU_CUR="$(read_num "$DSU_CUR_NODE" 0)"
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

        # RAM / ZRAM / Uptime / Loadavg
        RAM_TOTAL="$(awk '/^MemTotal:/{print $2; exit}' /proc/meminfo 2>/dev/null)"
        RAM_AVAIL="$(awk '/^MemAvailable:/{print $2; exit}' /proc/meminfo 2>/dev/null)"
        RAM_TOTAL="${RAM_TOTAL:-0}"
        RAM_AVAIL="${RAM_AVAIL:-0}"

        ZRAM_TOTAL="$(read_num /sys/block/zram0/disksize 0)"
        ZRAM_USED=0
        if [ -r /sys/block/zram0/mm_stat ]; then
            ZRAM_USED="$(awk '{print $1; exit}' /sys/block/zram0/mm_stat 2>/dev/null)"
            ZRAM_USED="${ZRAM_USED:-0}"
        fi
        ZRAM_ALGO=""
        [ -r /sys/block/zram0/comp_algorithm ] && ZRAM_ALGO="$(parse_bracket_active < /sys/block/zram0/comp_algorithm)"

        UPTIME_SEC="$(awk '{printf "%d", $1}' /proc/uptime 2>/dev/null)"
        UPTIME_SEC="${UPTIME_SEC:-0}"
        DEEP_SLEEP_SEC=-1
        if [ -r /proc/timer_list ] && [ "$UPTIME_SEC" -gt 0 ] 2>/dev/null; then
            MONO_SEC="$(awk '/^now at/ {printf "%d", $3/1000000000; exit}' /proc/timer_list 2>/dev/null)"
            case "$MONO_SEC" in
                ''|*[!0-9]*) ;;
                *)
                    if [ "$MONO_SEC" -le "$UPTIME_SEC" ] 2>/dev/null; then
                        DEEP_SLEEP_SEC=$((UPTIME_SEC - MONO_SEC))
                    fi
                    ;;
            esac
        fi
        LOADAVG="$(awk '{print $1" "$2" "$3}' /proc/loadavg 2>/dev/null | tr -d '\r\n"\\')"
        CPU_STAT_TOTAL=0
        CPU_STAT_IDLE=0
        if [ -r /proc/stat ]; then
            set -- $(awk '/^cpu / {print $2+$3+$4+$5+$6+$7+$8+$9, $5+$6; exit}' /proc/stat 2>/dev/null)
            CPU_STAT_TOTAL="${1:-0}"
            CPU_STAT_IDLE="${2:-0}"
        fi

        NET_TYPE="$(detect_net_type)"
        TCP_CUR="$(read_str "$TCP_CC_NODE")"
        TCP_AVAIL="$(read_str "$TCP_AVAIL_NODE")"
        QDISC_CUR="$(read_str "$QDISC_NODE")"
        QDISC_AVAIL="fq cake fq_codel codel sfq prio pfifo_fast"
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
        SWAP_CUR="$(read_num "$SWAP_NODE" -1)"
        DIRTY_CUR="$(read_num "$DIRTY_NODE" -1)"
        VFS_CUR="$(read_num "$VFS_NODE" -1)"

        QDIR="$(find_blk_queue)"
        RA_CUR=0
        IO_CUR=""
        IO_AVAIL=""
        if [ -n "$QDIR" ]; then
            RA_CUR="$(read_num "$QDIR/read_ahead_kb" 0)"
            if [ -r "$QDIR/scheduler" ]; then
                IO_CUR="$(parse_bracket_active < "$QDIR/scheduler")"
                IO_AVAIL="$(tr -d '[]\r\n"\\' < "$QDIR/scheduler" 2>/dev/null)"
            fi
        fi

        RB=0
        [ -f "$ROLLED_BACK" ] && RB=1

        WL_LIST_SAFE="$(sanitize_wl "$WL_LIST")"
        WL_LIVE_SAFE="$(sanitize_wl "$(read_str "$WL_BLOCK_NODE")")"
        WL_VER="$(read_str /sys/class/misc/boeffla_wakelock_blocker/version)"

        # Top wakeup sources (from /sys/class/wakeup, fallback debugfs)
        WL_TOP=""
        wl_raw=""
        for w in /sys/class/wakeup/wakeup*; do
            [ -r "$w/name" ] || continue
            wname="$(cat "$w/name" 2>/dev/null | tr -cd 'A-Za-z0-9_.:-')"
            [ -n "$wname" ] || continue
            wcnt="$(read_num "$w/active_count" 0)"
            wms="$(read_num "$w/total_time_ms" 0)"
            [ "$wms" -gt 0 ] 2>/dev/null || continue
            wl_raw="${wl_raw}${wms}	${wcnt}	${wname}
"
        done
        if [ -n "$wl_raw" ]; then
            first=1
            for row in $(printf '%s' "$wl_raw" | sort -rn | head -n 15 | tr ' ' '_'); do
                wms="$(printf '%s' "$row" | cut -f1)"
                wcnt="$(printf '%s' "$row" | cut -f2)"
                wname="$(printf '%s' "$row" | cut -f3)"
                [ -n "$wname" ] || continue
                item="{\"n\":\"$wname\",\"c\":$wcnt,\"ms\":$wms}"
                if [ "$first" = "1" ]; then
                    WL_TOP="$item"
                    first=0
                else
                    WL_TOP="${WL_TOP},${item}"
                fi
            done
        fi

        # Per-core live status (CPU 0..7)
        CORES=""
        first=1
        for i in 0 1 2 3 4 5 6 7; do
            cdir="/sys/devices/system/cpu/cpu${i}"
            con=1
            [ "$i" != "0" ] && [ -r "$cdir/online" ] && con="$(read_num "$cdir/online" 1)"
            cfreq=0
            cmax=0
            if [ "$con" = "1" ]; then
                cfreq="$(read_num "$cdir/cpufreq/scaling_cur_freq" 0)"
                if [ "$i" -le 3 ]; then
                    cmax="$CPU_LIT_MAX"
                    [ "$cfreq" -gt 0 ] 2>/dev/null || cfreq="$CPU_LIT_CUR"
                else
                    cmax="$CPU_BIG_MAX"
                    [ "$cfreq" -gt 0 ] 2>/dev/null || cfreq="$CPU_BIG_CUR"
                fi
            else
                [ "$i" -le 3 ] && cmax="$CPU_LIT_MAX" || cmax="$CPU_BIG_MAX"
            fi
            item="{\"id\":$i,\"on\":$con,\"freq\":$cfreq,\"max\":$cmax}"
            if [ "$first" = "1" ]; then
                CORES="$item"
                first=0
            else
                CORES="${CORES},${item}"
            fi
        done

        # Custom profile names JSON array
        CPROFS=""
        first=1
        for f in "$PROF_DIR"/*.env; do
            [ -f "$f" ] || continue
            pname="$(basename "$f" .env)"
            pname="$(sanitize_prof "$pname")"
            [ -n "$pname" ] || continue
            if [ "$first" = "1" ]; then
                CPROFS="\"$pname\""
                first=0
            else
                CPROFS="${CPROFS},\"$pname\""
            fi
        done

        printf '{"kernel":"%s","rolled_back":%s,"uptime_sec":%s,"deep_sleep_sec":%s,"cpu_stat_total":%s,"cpu_stat_idle":%s,"loadavg":"%s","ram_total_kb":%s,"ram_avail_kb":%s,"zram_total_b":%s,"zram_used_b":%s,"zram_algo":"%s","cpu_lit_max":%s,"cpu_lit_min":%s,"cpu_lit_cur":%s,"cpu_lit_gov":"%s","cpu_lit_govs":"%s","cpu_lit_freqs":"%s","cpu_big_max":%s,"cpu_big_min":%s,"cpu_big_cur":%s,"cpu_big_gov":"%s","cpu_big_govs":"%s","cpu_big_freqs":"%s","cores":[%s],"gpu_max":%s,"gpu_min":%s,"gpu_cur":%s,"gpu_gov_cur":"%s","gpu_freqs":"%s","dsu_max":%s,"dsu_cur":%s,"t_big":%s,"t_lit":%s,"t_g3d":%s,"bat_cap":%s,"bat_temp":%s,"bat_curr":%s,"bat_stat":"%s","oc_live":%s,"gpu_live":%s,"dsu_live":%s,"thermal_live":%s,"sup_oc":%s,"sup_gpu":%s,"sup_dsu":%s,"sup_thermal":%s,"uv_lit_cur":%s,"uv_big_cur":%s,"uv_dsu_cur":%s,"uv_gpu_cur":%s,"net_type":"%s","tcp_cur":"%s","tcp_avail":"%s","qdisc_cur":"%s","qdisc_avail":"%s","wifi_tcp":"%s","wifi_qdisc":"%s","cell_tcp":"%s","cell_qdisc":"%s","tcp_fo_cur":%s,"tcp_ecn_cur":%s,"mglru_cur":%s,"ksm_cur":%s,"swappiness":%s,"dirty_ratio":%s,"vfs_pressure":%s,"io_cur":"%s","io_avail":"%s","ra_cur":%s,"wl_live":"%s","wl_ver":"%s","wl_top":[%s],"custom_profiles":[%s],"OC":%s,"GPU_OC":%s,"DSU_OC":%s,"THERMAL_OC":%s,"GPU_GOV":"%s","UV_LIT":%s,"UV_BIG":%s,"UV_DSU":%s,"UV_GPU":%s,"FAST_CHARGE":%s,"WL_BLOCK":%s,"WL_LIST":"%s","OTA_VARIANT":"%s","OTA_ENABLED":%s,"BOOTLOOP_GUARD":%s,"LIQUID_GLASS":%s}\n' \
            "$KVER" "$RB" "$UPTIME_SEC" "$DEEP_SLEEP_SEC" "$CPU_STAT_TOTAL" "$CPU_STAT_IDLE" "$LOADAVG" "$RAM_TOTAL" "$RAM_AVAIL" "$ZRAM_TOTAL" "$ZRAM_USED" "$ZRAM_ALGO" \
            "$CPU_LIT_MAX" "$CPU_LIT_MIN_CUR" "$CPU_LIT_CUR" "$CPU_LIT_GOV_CUR" "$CPU_LIT_GOVS" "$CPU_LIT_FREQS" \
            "$CPU_BIG_MAX" "$CPU_BIG_MIN_CUR" "$CPU_BIG_CUR" "$CPU_BIG_GOV_CUR" "$CPU_BIG_GOVS" "$CPU_BIG_FREQS" "$CORES" \
            "$GPU_MAX" "$GPU_MIN_CUR" "$GPU_CUR" "$GPU_GOV_CUR" "$GPU_FREQS" "$DSU_MAX" "$DSU_CUR" \
            "$T_BIG" "$T_LIT" "$T_G3D" \
            "$BAT_CAP" "$BAT_TEMP" "$BAT_CURR" "$BAT_STAT" \
            "$OC_LIVE" "$GPU_LIVE" "$DSU_LIVE" "$THERMAL_LIVE" \
            "$SUP_OC" "$SUP_GPU" "$SUP_DSU" "$SUP_THERMAL" \
            "$UV_LIT_CUR" "$UV_BIG_CUR" "$UV_DSU_CUR" "$UV_GPU_CUR" \
            "$NET_TYPE" "$TCP_CUR" "$TCP_AVAIL" "$QDISC_CUR" "$QDISC_AVAIL" "$WIFI_TCP" "$WIFI_QDISC" "$CELL_TCP" "$CELL_QDISC" "$TCP_FO_CUR" "$TCP_ECN_CUR" \
            "$MGLRU_CUR" "$KSM_CUR" "$SWAP_CUR" "$DIRTY_CUR" "$VFS_CUR" \
            "$IO_CUR" "$IO_AVAIL" "$RA_CUR" "$WL_LIVE_SAFE" "$WL_VER" "$WL_TOP" "$CPROFS" \
            "$OC" "$GPU_OC" "$DSU_OC" "$THERMAL_OC" "$GPU_GOV" \
            "$UV_LIT" "$UV_BIG" "$UV_DSU" "$UV_GPU" \
            "$FAST_CHARGE" "$WL_BLOCK" "$WL_LIST_SAFE" "$OTA_VARIANT" "$OTA_ENABLED" "$BOOTLOOP_GUARD" "$LIQUID_GLASS"
        ;;
esac
