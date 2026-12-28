#!/system/bin/sh

DATA_DIR="/data/adb/bizarre_companion"
MODDIR="${0%/*}"
RUST_BIN="$MODDIR/bin/bizarre-companion"
PROF_DIR="$DATA_DIR/profiles"
CONF="$DATA_DIR/config.env"
ROLLED_BACK="$DATA_DIR/.rolled_back"
OTA_TAG_FILE="$DATA_DIR/ota_tag"
DEFAULT_DESC="Official companion app for Bizarre Kernel — tune performance, battery, network, and install updates."

OC_LIT_SAFE=2112000
OC_BIG_SAFE=2592000
OC_LIT_PEAK=2210000
OC_BIG_PEAK=2704000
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
DSU_TIS_NODE="/sys/devices/platform/exynos-dsufreq/dsufreq/time_in_state"
OC_DSU_SAFE="1536000"
OC_DSU_PEAK="1872000"
OC_GPU_STOCK="949000"
OC_GPU_PEAK="1053000"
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
GPU_MAX=
DSU_MAX=
UV_LIT=0
UV_BIG=0
UV_DSU=0
UV_GPU=0
CPU_LIT_GOV=
CPU_BIG_GOV=
CPU_LIT_MIN=
CPU_BIG_MIN=
CPU_LIT_MAX=
CPU_BIG_MAX=
TCP_CC=
QDISC=
WIFI_TCP=
WIFI_QDISC=
CELL_TCP=
CELL_QDISC=
TCP_FO=
TCP_ECN=
MGLRU=
MGLRU_MIN_TTL=1000
BORE_ENABLED=1
BORE_SCALE=1280
UCLAMP_FLOOR=1
PELT_MULT=2
SMOOTH_TUNE=1
WB_RECOMP_ENABLED=1
WB_RECOMP_AGE=1800
ADIOS_READ_PRIO=8
ADIOS_INIT_OVERRIDE=1
KSM=
SWAPPINESS=
ZRAM_SIZE=
DIRTY_RATIO=
VFS_PRESSURE=
IO_SCHED=
READ_AHEAD=
FAST_CHARGE=0
WL_BLOCK=0
WL_LIST="wlan_rx_wake;NETLINK"
OTA_ENABLED=1
OTA_VARIANT=ksu-susfs
BOOT_SAVE=1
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
GPU_MAX="${GPU_MAX:-}"
DSU_MAX="${DSU_MAX:-}"
UV_LIT="${UV_LIT:-0}"
UV_BIG="${UV_BIG:-0}"
UV_DSU="${UV_DSU:-0}"
UV_GPU="${UV_GPU:-0}"
CPU_LIT_GOV="${CPU_LIT_GOV:-}"
CPU_BIG_GOV="${CPU_BIG_GOV:-}"
CPU_LIT_MIN="${CPU_LIT_MIN:-}"
CPU_BIG_MIN="${CPU_BIG_MIN:-}"
CPU_LIT_MAX="${CPU_LIT_MAX:-}"
CPU_BIG_MAX="${CPU_BIG_MAX:-}"
TCP_CC="${TCP_CC:-}"
QDISC="${QDISC:-}"
WIFI_TCP="${WIFI_TCP:-$TCP_CC}"
WIFI_QDISC="${WIFI_QDISC:-$QDISC}"
CELL_TCP="${CELL_TCP:-$TCP_CC}"
CELL_QDISC="${CELL_QDISC:-$QDISC}"
TCP_FO="${TCP_FO:-}"
TCP_ECN="${TCP_ECN:-}"
MGLRU="${MGLRU:-}"
MGLRU_MIN_TTL="${MGLRU_MIN_TTL:-1000}"
BORE_ENABLED="${BORE_ENABLED:-1}"
BORE_SCALE="${BORE_SCALE:-1280}"
UCLAMP_FLOOR="${UCLAMP_FLOOR:-1}"
PELT_MULT="${PELT_MULT:-2}"
SMOOTH_TUNE="${SMOOTH_TUNE:-1}"
WB_RECOMP_ENABLED="${WB_RECOMP_ENABLED:-1}"
WB_RECOMP_AGE="${WB_RECOMP_AGE:-1800}"
ADIOS_READ_PRIO="${ADIOS_READ_PRIO:-8}"
ADIOS_INIT_OVERRIDE="${ADIOS_INIT_OVERRIDE:-1}"
KSM="${KSM:-}"
SWAPPINESS="${SWAPPINESS:-}"
DIRTY_RATIO="${DIRTY_RATIO:-}"
VFS_PRESSURE="${VFS_PRESSURE:-}"
IO_SCHED="${IO_SCHED:-}"
READ_AHEAD="${READ_AHEAD:-}"
ZRAM_SIZE="${ZRAM_SIZE:-}"
FAST_CHARGE="${FAST_CHARGE:-0}"
WL_BLOCK="${WL_BLOCK:-0}"
WL_LIST="${WL_LIST:-wlan_rx_wake;NETLINK}"
OTA_ENABLED="${OTA_ENABLED:-1}"
OTA_VARIANT="${OTA_VARIANT:-ksu-susfs}"
BOOT_SAVE="${BOOT_SAVE:-1}"
BOOTLOOP_GUARD="${BOOTLOOP_GUARD:-1}"
LIQUID_GLASS="${LIQUID_GLASS:-0}"

find_busybox() {
    local b
    for b in /data/adb/ksu/bin/busybox /data/adb/magisk/busybox /data/adb/ap/bin/busybox; do
        [ -x "$b" ] && { echo "$b"; return 0; }
    done
    command -v busybox 2>/dev/null && return 0
    return 1
}

http_get() {
    local url="$1" bb
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL -A "BizarreCompanion/2.1" --connect-timeout 6 --max-time 12 "$url" 2>/dev/null
        return $?
    fi
    bb="$(find_busybox)" || bb=""
    if [ -n "$bb" ]; then
        "$bb" wget -U "BizarreCompanion/2.1" -T 12 -qO- "$url" 2>/dev/null
        return $?
    fi
    if command -v wget >/dev/null 2>&1; then
        wget -U "BizarreCompanion/2.1" -T 12 -qO- "$url" 2>/dev/null
        return $?
    fi
    return 127
}

http_download() {
    local url="$1" out="$2" log_f="$3" bb i rc=1
    if command -v curl >/dev/null 2>&1; then
        for i in 1 2 3 4; do
            rm -f "$out"
            [ -n "$log_f" ] && printf '[OTA] Download attempt %d/4...\n' "$i" >> "$log_f"
            if curl -fSL --connect-timeout 6 --max-time 180 -o "$out" "$url" >> "${log_f:-/dev/null}" 2>&1; then
                return 0
            fi
            rc=$?
            [ -n "$log_f" ] && printf '[OTA] Attempt %d failed (rc=%d), retrying...\n' "$i" "$rc" >> "$log_f"
            sleep 1
        done
        return "$rc"
    fi
    bb="$(find_busybox)" || bb=""
    if [ -n "$bb" ]; then
        for i in 1 2 3 4; do
            rm -f "$out"
            [ -n "$log_f" ] && printf '[OTA] Download attempt %d/4...\n' "$i" >> "$log_f"
            if "$bb" wget -T 10 -qO "$out" "$url" >> "${log_f:-/dev/null}" 2>&1 && [ -s "$out" ]; then
                return 0
            fi
            rc=$?
            [ -n "$log_f" ] && printf '[OTA] Attempt %d timed out/failed (rc=%d), retrying...\n' "$i" "$rc" >> "$log_f"
            sleep 1
        done
        return "$rc"
    fi
    if command -v wget >/dev/null 2>&1; then
        for i in 1 2 3 4; do
            rm -f "$out"
            [ -n "$log_f" ] && printf '[OTA] Download attempt %d/4...\n' "$i" >> "$log_f"
            if wget -T 10 -qO "$out" "$url" >> "${log_f:-/dev/null}" 2>&1 && [ -s "$out" ]; then
                return 0
            fi
            rc=$?
            [ -n "$log_f" ] && printf '[OTA] Attempt %d timed out/failed (rc=%d), retrying...\n' "$i" "$rc" >> "$log_f"
            sleep 1
        done
        return "$rc"
    fi
    return 127
}

has_http_client() {
    command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 || find_busybox >/dev/null 2>&1
}

update_mod_desc() {
    local has_upd="$1" tag="$2" prop="$MODDIR/module.prop" tmp desc
    [ -f "$prop" ] || return 0
    [ -w "$prop" ] || [ -w "$MODDIR" ] || return 0
    if [ "$has_upd" = "1" ] && [ -n "$tag" ]; then
        tag="$(printf '%s' "$tag" | tr -cd 'A-Za-z0-9._+-')"
        desc="🟢 UPDATE AVAILABLE • Bizarre Kernel ${tag} — Open Companion to install"
    else
        desc="$DEFAULT_DESC"
    fi
    tmp="$prop.tmp"
    {
        grep -v '^description=' "$prop" 2>/dev/null || true
        printf 'description=%s\n' "$desc"
    } > "$tmp" && chmod 0644 "$tmp" && mv -f "$tmp" "$prop"
}

get_cur_ota_tag() {
    local file_tag="" pv_tag="" pv="" m d y mm bb fn pn
    if [ -r "$OTA_TAG_FILE" ]; then
        file_tag="$(tr -d '[:space:]' < "$OTA_TAG_FILE" 2>/dev/null || true)"
    fi
    if [ -r /proc/version ]; then
        pv="$(cat /proc/version 2>/dev/null || true)"
        case "$pv" in
            *bizarrekernel*)
                bb="$(find_busybox)" || bb=""
                if [ -n "$bb" ]; then
                    pv_tag="$(printf '%s\n' "$pv" | "$bb" awk '{
                        m["Jan"]="01"; m["Feb"]="02"; m["Mar"]="03"; m["Apr"]="04";
                        m["May"]="05"; m["Jun"]="06"; m["Jul"]="07"; m["Aug"]="08";
                        m["Sep"]="09"; m["Oct"]="10"; m["Nov"]="11"; m["Dec"]="12";
                        for (i=1; i<=NF; i++) {
                            if ($i in m && (i+4)<=NF && $(i+4) ~ /^20[0-9][0-9]$/) {
                                printf "%s-%s-%02d", $(i+4), m[$i], $(i+1)+0; exit;
                            }
                        }
                    }' 2>/dev/null)"
                fi
                if [ -z "$pv_tag" ]; then
                    # Pure POSIX fallback if busybox awk is unavailable
                    set -- $pv
                    while [ "$#" -ge 5 ]; do
                        case "$1" in
                            Jan) mm="01" ;; Feb) mm="02" ;; Mar) mm="03" ;; Apr) mm="04" ;;
                            May) mm="05" ;; Jun) mm="06" ;; Jul) mm="07" ;; Aug) mm="08" ;;
                            Sep) mm="09" ;; Oct) mm="10" ;; Nov) mm="11" ;; Dec) mm="12" ;;
                            *) shift; continue ;;
                        esac
                        d="$2"; y="$5"
                        case "$y" in
                            20[0-9][0-9])
                                case "$d" in
                                    [0-9]) pv_tag="${y}-${mm}-0${d}"; break ;;
                                    [0-9][0-9]) pv_tag="${y}-${mm}-${d}"; break ;;
                                esac
                                ;;
                        esac
                        shift
                    done
                fi
                ;;
        esac
    fi
    # Always prefer the newer of saved ota_tag and live /proc/version build date
    # (prevents false updates if a newer kernel was flashed manually via recovery).
    if [ -n "$file_tag" ] && [ -n "$pv_tag" ]; then
        fn="$(printf '%s' "$file_tag" | tr -cd '0-9' | cut -c1-8)"
        pn="$(printf '%s' "$pv_tag" | tr -cd '0-9' | cut -c1-8)"
        if [ "${#pn}" -eq 8 ] && [ "${#fn}" -eq 8 ] && [ "$pn" -gt "$fn" ]; then
            printf '%s' "$pv_tag"
        else
            printf '%s' "$file_tag"
        fi
    elif [ -n "$file_tag" ]; then
        printf '%s' "$file_tag"
    else
        printf '%s' "$pv_tag"
    fi
}

is_remote_tag_newer() {
    local r="$1" c="$2" rn cn
    [ -n "$r" ] || return 1
    [ -n "$c" ] || return 0
    [ "$r" = "$c" ] && return 1
    rn="$(printf '%s' "$r" | tr -cd '0-9' | cut -c1-8)"
    cn="$(printf '%s' "$c" | tr -cd '0-9' | cut -c1-8)"
    if [ "${#rn}" -eq 8 ] && [ "${#cn}" -eq 8 ]; then
        [ "$rn" -gt "$cn" ] && return 0
        [ "$rn" -lt "$cn" ] && return 1
        # Same YYYY-MM-DD date: treat different suffix (e.g. rebuild tag) as newer only if remote != cur
        return 1
    fi
    # Fallback string inequality when non-date tags differ
    return 0
}

fetch_ota_manifest() {
    local body="" url=""
    # Fast path: direct latest release asset (avoids GitHub REST API rate limits)
    body="$(http_get "https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases/latest/download/ota.json" || true)"
    case "$body" in
        *'"tag"'*) printf '%s\n' "$body"; return 0 ;;
    esac
    # Fallback: scan recent releases via GitHub API, skipping drafts and prereleases
    url="$(http_get "https://api.github.com/repos/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases?per_page=15" \
        | awk '
            /"draft"[[:space:]]*:[[:space:]]*true/ { skip=1 }
            /"prerelease"[[:space:]]*:[[:space:]]*true/ { skip=1 }
            /"tag_name"[[:space:]]*:/ { skip=0 }
            /"browser_download_url"[[:space:]]*:[[:space:]]*"https:\/\/github\.com\/TheBizarreAbhishek\/android_kernel_samsung_s5e8835\/releases\/download\/[^"]+\/ota\.json"/ {
                if (!skip) {
                    sub(/.*"browser_download_url"[[:space:]]*:[[:space:]]*"/, "")
                    sub(/".*/, "")
                    print; exit
                }
            }
        ')"
    [ -n "$url" ] || return 2
    body="$(http_get "$url" || true)"
    [ -n "$body" ] || return 3
    printf '%s\n' "$body"
    return 0
}

write_val() {
    [ -w "$1" ] || return 1
    printf '%s\n' "$2" > "$1" 2>/dev/null
}

read_str() {
    local v=""
    [ -r "$1" ] || { echo ""; return; }
    IFS= read -r v < "$1" 2>/dev/null || true
    v="${v%$'\r'}"
    case "$v" in
        *\"*|*\\*) v="$(printf '%s' "$v" | tr -d '"\\')" ;;
    esac
    printf '%s' "$v"
}

read_num() {
    local v=""
    [ -r "$1" ] || { echo "$2"; return; }
    IFS= read -r v < "$1" 2>/dev/null || true
    v="${v%$'\r'}"
    v="${v#"${v%%[![:space:]]*}"}"
    v="${v%"${v##*[![:space:]]}"}"
    case "$v" in
        ''|*[!0-9-]*) echo "$2" ;;
        *) echo "$v" ;;
    esac
}

read_str_v() {
    local _var="$1" _p="$2" _v=""
    if [ -r "$_p" ]; then
        IFS= read -r _v < "$_p" 2>/dev/null || true
        _v="${_v%$'\r'}"
        case "$_v" in
            *\"*|*\\*) _v="$(printf '%s' "$_v" | tr -d '"\\')" ;;
        esac
    fi
    eval "$_var=\$_v"
}

read_num_v() {
    local _var="$1" _p="$2" _def="$3" _v=""
    if [ -r "$_p" ]; then
        IFS= read -r _v < "$_p" 2>/dev/null || true
        _v="${_v%$'\r'}"
        _v="${_v#"${_v%%[![:space:]]*}"}"
        _v="${_v%"${_v##*[![:space:]]}"}"
        case "$_v" in
            ''|*[!0-9-]*) _v="$_def" ;;
        esac
    else
        _v="$_def"
    fi
    eval "$_var=\$_v"
}

read_bool_v() {
    local _var="$1" _p="$2" _v=""
    if [ -r "$_p" ]; then
        IFS= read -r _v < "$_p" 2>/dev/null || true
        _v="${_v%$'\r'}"
        case "$_v" in
            Y|y|1|true|TRUE) _v="1" ;;
            N|n|0|false|FALSE) _v="0" ;;
            *) _v="-1" ;;
        esac
    else
        _v="-1"
    fi
    eval "$_var=\$_v"
}

read_bool_param() {
    local v=""
    [ -r "$1" ] || { echo "-1"; return; }
    IFS= read -r v < "$1" 2>/dev/null || true
    v="${v%$'\r'}"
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
        OC|GPU_OC|DSU_OC|THERMAL_OC|FAST_CHARGE|WL_BLOCK|KSM|MGLRU|BORE_ENABLED|UCLAMP_FLOOR|SMOOTH_TUNE|WB_RECOMP_ENABLED|ADIOS_INIT_OVERRIDE|BOOT_SAVE|BOOTLOOP_GUARD|OTA_ENABLED|LIQUID_GLASS)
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
        CPU_LIT_MIN|CPU_BIG_MIN|CPU_LIT_MAX|CPU_BIG_MAX|GPU_MIN|GPU_MAX|DSU_MAX)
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
        MGLRU_MIN_TTL)
            validate_range "$v" 0 10000
            ;;
        BORE_SCALE)
            validate_range "$v" 0 4095
            ;;
        PELT_MULT)
            case "$v" in
                1|2|4) echo "$v" ;;
                *) echo "" ;;
            esac
            ;;
        WB_RECOMP_AGE)
            validate_range "$v" 0 86400
            ;;
        ADIOS_READ_PRIO)
            validate_range "$v" 1 32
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
        ZRAM_SIZE)
            case "$v" in
                2|3|4|5|6|7|8) echo "$v" ;;
                *) echo "" ;;
            esac
            ;;
        WL_LIST)
            sanitize_wl "$v"
            ;;
        OTA_VARIANT)
            case "$v" in
                clean|permissive|apatch|ksu|ksunext|bakasu|sukisu|ksu-susfs|ksunext-susfs|bakasu-susfs|sukisu-susfs) echo "$v" ;;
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
        GPU_MAX) [ -n "$v" ] && write_val "$GPU_MAX_NODE" "$v" || true ;;
        DSU_MAX) [ -n "$v" ] && write_val "$DSU_MAX_NODE" "$v" || true ;;
        CPU_LIT_GOV) [ -n "$v" ] && write_val "$CPU0/scaling_governor" "$v" || true ;;
        CPU_BIG_GOV) [ -n "$v" ] && write_val "$CPU4/scaling_governor" "$v" || true ;;
        CPU_LIT_MIN) [ -n "$v" ] && write_val "$CPU0/scaling_min_freq" "$v" || true ;;
        CPU_BIG_MIN) [ -n "$v" ] && write_val "$CPU4/scaling_min_freq" "$v" || true ;;
        CPU_LIT_MAX) [ -n "$v" ] && write_val "$CPU0/scaling_max_freq" "$v" || true ;;
        CPU_BIG_MAX) [ -n "$v" ] && write_val "$CPU4/scaling_max_freq" "$v" || true ;;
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
        MGLRU_MIN_TTL)
            [ -n "$v" ] && write_val "/sys/kernel/mm/lru_gen/min_ttl_ms" "$v" || true
            ;;
        BORE_ENABLED)
            [ -n "$v" ] && write_val "/proc/sys/kernel/sched_bore" "$v" || true
            ;;
        BORE_SCALE)
            [ -n "$v" ] && write_val "/proc/sys/kernel/sched_burst_penalty_scale" "$v" || true
            ;;
        UCLAMP_FLOOR)
            [ -n "$v" ] && write_val "/proc/sys/kernel/sched_uclamp_floor" "$v" || true
            ;;
        PELT_MULT)
            [ -n "$v" ] && write_val "/proc/sys/kernel/sched_pelt_multiplier" "$v" || true
            ;;
        WB_RECOMP_ENABLED)
            if [ "$v" = "1" ]; then
                write_val "/sys/module/zram/parameters/wb_recomp_enabled" "Y" || write_val "/sys/module/zram/parameters/wb_recomp_enabled" "1" || true
            else
                write_val "/sys/module/zram/parameters/wb_recomp_enabled" "N" || write_val "/sys/module/zram/parameters/wb_recomp_enabled" "0" || true
            fi
            ;;
        WB_RECOMP_AGE)
            [ -n "$v" ] && write_val "/sys/module/zram/parameters/wb_recomp_min_age_s" "$v" || true
            ;;
        ADIOS_READ_PRIO)
            q="$(find_blk_queue)"
            [ -n "$q" ] && [ -w "$q/iosched/read_priority" ] && [ -n "$v" ] && write_val "$q/iosched/read_priority" "$v" || true
            ;;
        ADIOS_INIT_OVERRIDE)
            if [ "$v" = "1" ]; then
                write_val "/sys/module/elevator/parameters/adios_init_override" "Y" || write_val "/sys/module/elevator/parameters/adios_init_override" "1" || true
            else
                write_val "/sys/module/elevator/parameters/adios_init_override" "N" || write_val "/sys/module/elevator/parameters/adios_init_override" "0" || true
            fi
            ;;
        SMOOTH_TUNE)
            apply_smooth_tune "$v"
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
        OTA_VARIANT|BOOT_SAVE|BOOTLOOP_GUARD|OTA_ENABLED|LIQUID_GLASS)
            true
            ;;
    esac
}

apply_smooth_tune() {
    local on="$1" mali
    mali="$(ls -d /sys/devices/platform/*.mali 2>/dev/null | head -n 1)"
    if [ "$on" = "1" ]; then
        write_val "/proc/sys/kernel/sched_uclamp_floor" "1" || true
        write_val "/proc/sys/kernel/sched_pelt_multiplier" "2" || true
        if [ -n "$mali" ]; then
            write_val "$mali/dvfs_period" "50" || true
            write_val "$mali/highspeed_load" "75" || true
        fi
        write_val "/dev/cpuctl/top-app/cpu.uclamp.latency_sensitive" "1" || true
        write_val "/dev/cpuctl/top-app/cpu.uclamp.min" "10" || true
        write_val "/dev/cpuctl/top-app/cpu.shares" "2048" || true
        write_val "/dev/cpuctl/foreground/cpu.uclamp.latency_sensitive" "1" || true
        write_val "/dev/cpuctl/foreground/cpu.uclamp.min" "5" || true
        write_val "/dev/cpuctl/background/cpu.uclamp.max" "50" || true
        write_val "/dev/cpuctl/background/cpu.shares" "512" || true
        write_val "/dev/cpuctl/system-background/cpu.uclamp.max" "60" || true
        write_val "/dev/cpuctl/system-background/cpu.shares" "512" || true
        write_val "/dev/cpuctl/dex2oat/cpu.uclamp.max" "60" || true
    else
        write_val "/proc/sys/kernel/sched_uclamp_floor" "0" || true
        write_val "/proc/sys/kernel/sched_pelt_multiplier" "1" || true
        if [ -n "$mali" ]; then
            write_val "$mali/dvfs_period" "100" || true
            write_val "$mali/highspeed_load" "94" || true
        fi
        write_val "/dev/cpuctl/top-app/cpu.uclamp.latency_sensitive" "0" || true
        write_val "/dev/cpuctl/top-app/cpu.uclamp.min" "1" || true
        write_val "/dev/cpuctl/top-app/cpu.shares" "1024" || true
        write_val "/dev/cpuctl/foreground/cpu.uclamp.latency_sensitive" "0" || true
        write_val "/dev/cpuctl/foreground/cpu.uclamp.min" "0" || true
        write_val "/dev/cpuctl/background/cpu.uclamp.max" "max" || true
        write_val "/dev/cpuctl/background/cpu.shares" "1024" || true
        write_val "/dev/cpuctl/system-background/cpu.uclamp.max" "max" || true
        write_val "/dev/cpuctl/system-background/cpu.shares" "1024" || true
        write_val "/dev/cpuctl/dex2oat/cpu.uclamp.max" "max" || true
    fi
}

apply_oc_cap() {
    local lit="$1" big="$2" mode="$3" avail
    if [ -n "$lit" ]; then
        avail="$(read_str "$CPU0/scaling_available_frequencies")"
        if printf ' %s ' "$avail" | grep -q " ${lit} "; then
            [ "$mode" != "test" ] && set_conf CPU_LIT_MAX "$lit"
            CPU_LIT_MAX="$lit"
            write_val "$CPU0/scaling_max_freq" "$lit" || true
        fi
    fi
    if [ -n "$big" ]; then
        avail="$(read_str "$CPU4/scaling_available_frequencies")"
        if printf ' %s ' "$avail" | grep -q " ${big} "; then
            [ "$mode" != "test" ] && set_conf CPU_BIG_MAX "$big"
            CPU_BIG_MAX="$big"
            write_val "$CPU4/scaling_max_freq" "$big" || true
        fi
    fi
}

apply_zram_size() {
    local gb="$1" target cur avail_kb compr_b compr_kb need_kb _rp_mb _rp_gb total_gb _bdev _cur_algo _want_lz4kd
    case "$gb" in
        2|3|4|5|6|7|8) ;;
        *) return 1 ;;
    esac
    [ -e /dev/block/zram0 ] && [ -w /sys/block/zram0/disksize ] || { echo '{"ok":0,"error":"no_zram"}'; return 1; }
    _bdev=""
    [ -r /sys/block/zram0/backing_dev ] && IFS= read -r _bdev < /sys/block/zram0/backing_dev 2>/dev/null || _bdev=""
    _rp_mb="$(getprop persist.sys.zram.ram_expand_size 2>/dev/null | tr -cd '0-9')"
    if { [ -n "$_bdev" ] && [ "$_bdev" != "none" ]; } || { [ -n "$_rp_mb" ] && [ "$_rp_mb" -gt 0 ]; }; then
        echo '{"ok":0,"error":"ramplus_active"}'
        return 1
    fi
    _rp_gb=0
    total_gb="$gb"
    target="$(awk -v g="$total_gb" 'BEGIN{printf "%.0f", g * 1073741824}' 2>/dev/null)"
    case "$target" in ''|*[!0-9]*) target=$((total_gb))G ;; esac
    read_num_v cur /sys/block/zram0/disksize 0
    _cur_algo=""
    [ -r /sys/block/zram0/comp_algorithm ] && _cur_algo="$(parse_bracket_active < /sys/block/zram0/comp_algorithm)"
    _want_lz4kd=0
    grep -qw lz4kd /sys/block/zram0/comp_algorithm 2>/dev/null && _want_lz4kd=1
    if [ "$cur" = "$target" ] && { [ "$_want_lz4kd" = "0" ] || [ "$_cur_algo" = "lz4kd" ]; }; then
        echo "{\"ok\":1,\"skipped\":1,\"size_gb\":$gb,\"rp_gb\":$_rp_gb,\"total_gb\":$total_gb}"
        return 0
    fi
    # Check MemAvailable >= compressed_used + 512MB before swapoff to prevent OOM freeze
    compr_b=0
    if [ -r /sys/block/zram0/mm_stat ]; then
        read -r _ compr_b _ < /sys/block/zram0/mm_stat 2>/dev/null || compr_b=0
        case "$compr_b" in ''|*[!0-9]*) compr_b=0 ;; esac
    fi
    compr_kb=$((compr_b / 1024))
    need_kb=$((compr_kb + 524288))
    avail_kb="$(awk '/^MemAvailable:/{print $2+0; exit}' /proc/meminfo 2>/dev/null)"
    avail_kb="$(sanitize_num "${avail_kb:-0}")"
    [ -n "$avail_kb" ] || avail_kb=0
    if [ "$avail_kb" -lt "$need_kb" ]; then
        echo "{\"ok\":0,\"error\":\"low_ram\",\"avail_mb\":$((avail_kb/1024)),\"need_mb\":$((need_kb/1024))}"
        return 1
    fi
    if grep -q '^/dev/block/zram0[[:space:]]' /proc/swaps 2>/dev/null; then
        swapoff /dev/block/zram0 2>/dev/null || { echo '{"ok":0,"error":"swapoff_failed"}'; return 1; }
    fi
    echo 1 > /sys/block/zram0/reset 2>/dev/null || { swapon /dev/block/zram0 2>/dev/null || true; echo '{"ok":0,"error":"reset_failed"}'; return 1; }
    if [ -n "$_bdev" ] && [ "$_bdev" != "none" ] && [ -w /sys/block/zram0/backing_dev ]; then
        printf '%s\n' "$_bdev" > /sys/block/zram0/backing_dev 2>/dev/null || true
    fi
    if [ -w /sys/block/zram0/comp_algorithm ]; then
        if grep -qw lz4kd /sys/block/zram0/comp_algorithm 2>/dev/null; then
            echo lz4kd > /sys/block/zram0/comp_algorithm 2>/dev/null || echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null || true
        else
            echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null || true
        fi
    fi
    [ -w /sys/block/zram0/recomp_algorithm ] && { echo zstd > /sys/block/zram0/recomp_algorithm 2>/dev/null || true; }
    [ -w /sys/block/zram0/auto_recomp ] && { echo 1 > /sys/block/zram0/auto_recomp 2>/dev/null || true; }
    echo "$target" > /sys/block/zram0/disksize 2>/dev/null || { echo '{"ok":0,"error":"disksize_failed"}'; return 1; }
    mkswap /dev/block/zram0 >/dev/null 2>&1 || { echo '{"ok":0,"error":"mkswap_failed"}'; return 1; }
    swapon /dev/block/zram0 >/dev/null 2>&1 || { echo '{"ok":0,"error":"swapon_failed"}'; return 1; }
    echo "{\"ok\":1,\"size_gb\":$gb,\"rp_gb\":$_rp_gb,\"total_gb\":$total_gb}"
    return 0
}

apply_all() {
    apply_one OC "$OC"
    apply_one GPU_OC "$GPU_OC"
    apply_one DSU_OC "$DSU_OC"
    apply_one THERMAL_OC "$THERMAL_OC"
    apply_one GPU_GOV "$GPU_GOV"
    [ -n "$GPU_MIN" ] && apply_one GPU_MIN "$GPU_MIN"
    [ -n "$GPU_MAX" ] && apply_one GPU_MAX "$GPU_MAX"
    if [ "$DSU_OC" = "1" ]; then
        [ -n "$DSU_MAX" ] && apply_one DSU_MAX "$DSU_MAX" || apply_one DSU_MAX "$OC_DSU_SAFE"
    elif [ -n "$DSU_MAX" ]; then
        apply_one DSU_MAX "$DSU_MAX"
    fi
    [ -n "$CPU_LIT_GOV" ] && apply_one CPU_LIT_GOV "$CPU_LIT_GOV"
    [ -n "$CPU_BIG_GOV" ] && apply_one CPU_BIG_GOV "$CPU_BIG_GOV"
    [ -n "$CPU_LIT_MIN" ] && apply_one CPU_LIT_MIN "$CPU_LIT_MIN"
    [ -n "$CPU_BIG_MIN" ] && apply_one CPU_BIG_MIN "$CPU_BIG_MIN"
    if [ "$OC" = "1" ]; then
        [ -n "$CPU_LIT_MAX" ] && apply_one CPU_LIT_MAX "$CPU_LIT_MAX" || apply_oc_cap "$OC_LIT_SAFE" "" test
        [ -n "$CPU_BIG_MAX" ] && apply_one CPU_BIG_MAX "$CPU_BIG_MAX" || apply_oc_cap "" "$OC_BIG_SAFE" test
    else
        [ -n "$CPU_LIT_MAX" ] && apply_one CPU_LIT_MAX "$CPU_LIT_MAX"
        [ -n "$CPU_BIG_MAX" ] && apply_one CPU_BIG_MAX "$CPU_BIG_MAX"
    fi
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
    [ -n "$MGLRU_MIN_TTL" ] && apply_one MGLRU_MIN_TTL "$MGLRU_MIN_TTL"
    apply_one BORE_ENABLED "$BORE_ENABLED"
    [ -n "$BORE_SCALE" ] && apply_one BORE_SCALE "$BORE_SCALE"
    apply_one SMOOTH_TUNE "$SMOOTH_TUNE"
    apply_one UCLAMP_FLOOR "$UCLAMP_FLOOR"
    [ -n "$PELT_MULT" ] && apply_one PELT_MULT "$PELT_MULT"
    apply_one WB_RECOMP_ENABLED "$WB_RECOMP_ENABLED"
    [ -n "$WB_RECOMP_AGE" ] && apply_one WB_RECOMP_AGE "$WB_RECOMP_AGE"
    apply_one ADIOS_INIT_OVERRIDE "$ADIOS_INIT_OVERRIDE"
    [ -n "$KSM" ] && apply_one KSM "$KSM"
    [ -n "$SWAPPINESS" ] && apply_one SWAPPINESS "$SWAPPINESS"
    if [ -n "$ZRAM_SIZE" ]; then
        _rp="$(getprop persist.sys.zram.ram_expand_size 2>/dev/null | tr -cd '0-9')"
        _bd=""
        [ -r /sys/block/zram0/backing_dev ] && IFS= read -r _bd < /sys/block/zram0/backing_dev 2>/dev/null || _bd=""
        # Never reset zram0 when RAM Plus is active: LO_FLAGS_AUTOCLEAR destroys backing_dev loop on reset
        if { [ -z "$_rp" ] || [ "$_rp" = "0" ]; } && { [ -z "$_bd" ] || [ "$_bd" = "none" ]; }; then
            apply_zram_size "$ZRAM_SIZE" >/dev/null 2>&1 || true
        fi
    fi
    [ -n "$DIRTY_RATIO" ] && apply_one DIRTY_RATIO "$DIRTY_RATIO"
    [ -n "$VFS_PRESSURE" ] && apply_one VFS_PRESSURE "$VFS_PRESSURE"
    [ -n "$IO_SCHED" ] && apply_one IO_SCHED "$IO_SCHED"
    [ -n "$ADIOS_READ_PRIO" ] && apply_one ADIOS_READ_PRIO "$ADIOS_READ_PRIO"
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

write_ota_state() {
    local sf="$DATA_DIR/.ota_state" tmp="$DATA_DIR/.ota_state.tmp"
    printf '{"phase":"%s","pct":%s,"got":%s,"total":%s,"msg":"%s","error":"%s","tag":"%s"}\n' \
        "$1" "${2:-0}" "${3:-0}" "${4:-0}" "$5" "${6:-}" "${7:-}" > "$tmp" && mv -f "$tmp" "$sf"
}

run_ota_worker() {
    local url="$1" expect_sha="$2" total="$3" ota_dir zip tmp log_f dl_pid got pct got_sha tag
    ota_dir="$DATA_DIR/ota"
    zip="$ota_dir/update.zip"
    tmp="$ota_dir/ak3_tmp"
    log_f="$DATA_DIR/.ota_log"
    rm -rf "$ota_dir"
    mkdir -p "$ota_dir" "$tmp"
    printf '[OTA] Starting Bizarre Kernel OTA\n[OTA] URL: %s\n' "$url" > "$log_f"
    write_ota_state "downloading" 0 0 "${total:-0}" "Downloading kernel..." "" ""

    http_download "$url" "$zip" "$log_f" &
    dl_pid=$!
    while kill -0 "$dl_pid" 2>/dev/null; do
        got=0
        if [ -f "$zip" ]; then
            got="$(wc -c < "$zip" 2>/dev/null || echo 0)"
            got="$(sanitize_num "$got")"
            [ -n "$got" ] || got=0
        fi
        pct=0
        if [ "${total:-0}" -gt 0 ] 2>/dev/null; then
            pct=$(( got * 100 / total ))
            [ "$pct" -gt 99 ] && pct=99
        fi
        write_ota_state "downloading" "$pct" "$got" "${total:-0}" "Downloading kernel..." "" ""
        sleep 0.4 2>/dev/null || sleep 1
    done
    wait "$dl_pid" || {
        printf '[OTA] ERROR: Download failed\n' >> "$log_f"
        rm -rf "$ota_dir"
        write_ota_state "error" 0 0 "${total:-0}" "Download failed — check internet." "download_failed" ""
        return 1
    }
    if [ ! -s "$zip" ]; then
        printf '[OTA] ERROR: Downloaded file is empty\n' >> "$log_f"
        rm -rf "$ota_dir"
        write_ota_state "error" 0 0 "${total:-0}" "Downloaded file is empty." "empty_zip" ""
        return 1
    fi
    got="$(wc -c < "$zip" 2>/dev/null || echo 0)"
    got="$(sanitize_num "$got")"
    [ -n "$got" ] || got=0
    printf '[OTA] Downloaded %s bytes\n' "$got" >> "$log_f"

    write_ota_state "verifying" 100 "$got" "${total:-$got}" "Verifying SHA-256 & zip..." "" ""
    if [ -n "$expect_sha" ] && command -v sha256sum >/dev/null 2>&1; then
        got_sha="$(sha256sum "$zip" | awk '{print $1}')"
        if [ "$got_sha" != "$expect_sha" ]; then
            printf '[OTA] ERROR: SHA-256 mismatch (got %s)\n' "$got_sha" >> "$log_f"
            rm -rf "$ota_dir"
            write_ota_state "error" 0 "$got" "${total:-$got}" "SHA-256 mismatch — file corrupted." "sha256_mismatch" ""
            return 1
        fi
        printf '[OTA] SHA-256 verified OK\n' >> "$log_f"
    fi
    if ! command -v unzip >/dev/null 2>&1; then
        printf '[OTA] ERROR: unzip binary missing\n' >> "$log_f"
        rm -rf "$ota_dir"
        write_ota_state "error" 0 "$got" "${total:-$got}" "unzip tool missing." "unzip_missing" ""
        return 1
    fi
    if ! unzip -tq "$zip" >/dev/null 2>&1; then
        printf '[OTA] ERROR: Corrupt zip archive\n' >> "$log_f"
        rm -rf "$ota_dir"
        write_ota_state "error" 0 "$got" "${total:-$got}" "Corrupt zip archive." "corrupt_zip" ""
        return 1
    fi
    printf '[OTA] Zip integrity OK\n[OTA] Extracting AnyKernel3 installer...\n' >> "$log_f"

    write_ota_state "flashing" 100 "$got" "${total:-$got}" "Flashing kernel image..." "" ""
    unzip -oq "$zip" "META-INF/com/google/android/update-binary" -d "$tmp" >> "$log_f" 2>&1 || {
        printf '[OTA] ERROR: update-binary not found\n' >> "$log_f"
        rm -rf "$ota_dir"
        write_ota_state "error" 0 "$got" "${total:-$got}" "Invalid AnyKernel3 package." "no_update_binary" ""
        return 1
    }
    chmod 0755 "$tmp/META-INF/com/google/android/update-binary"
    printf '[OTA] Running AnyKernel3...\n' >> "$log_f"
    if ! sh "$tmp/META-INF/com/google/android/update-binary" 3 1 "$zip" >> "$log_f" 2>&1; then
        printf '[OTA] ERROR: AnyKernel3 exited with failure\n' >> "$log_f"
        rm -rf "$ota_dir"
        write_ota_state "error" 0 "$got" "${total:-$got}" "Kernel flash failed — check log." "flash_failed" ""
        return 1
    fi

    tag="$(printf '%s' "$url" | sed -n 's|.*/releases/download/\([^/]*\)/.*|\1|p')"
    [ -n "$tag" ] && printf '%s\n' "$tag" > "$OTA_TAG_FILE"
    update_mod_desc 0 ""
    rm -rf "$ota_dir"
    printf '[OTA] Done! Reboot to boot %s.\n' "${tag:-new kernel}" >> "$log_f"
    write_ota_state "done" 100 "$got" "${total:-$got}" "Flashed — reboot to apply." "" "$tag"
}

run_local_worker() {
    local zip="$1" ota_dir tmp log_f sz tag base
    ota_dir="$DATA_DIR/ota"
    tmp="$ota_dir/ak3_tmp"
    log_f="$DATA_DIR/.ota_log"
    rm -rf "$ota_dir"
    mkdir -p "$ota_dir" "$tmp"
    base="$(basename "$zip")"
    sz="$(wc -c < "$zip" 2>/dev/null || echo 0)"
    sz="$(sanitize_num "$sz")"
    [ -n "$sz" ] || sz=0
    printf '[LOCAL] Selected: %s (%s bytes)\n' "$zip" "$sz" > "$log_f"
    write_ota_state "verifying" 100 "$sz" "$sz" "Checking zip integrity..." "" ""

    if [ ! -f "$zip" ] || [ ! -s "$zip" ]; then
        printf '[LOCAL] ERROR: File missing or empty\n' >> "$log_f"
        rm -rf "$ota_dir"
        write_ota_state "error" 0 0 "$sz" "Zip file missing or empty." "empty_zip" ""
        return 1
    fi
    if ! command -v unzip >/dev/null 2>&1; then
        printf '[LOCAL] ERROR: unzip binary missing\n' >> "$log_f"
        rm -rf "$ota_dir"
        write_ota_state "error" 0 "$sz" "$sz" "unzip tool missing." "unzip_missing" ""
        return 1
    fi
    if ! unzip -tq "$zip" >/dev/null 2>&1; then
        printf '[LOCAL] ERROR: Corrupt zip archive\n' >> "$log_f"
        rm -rf "$ota_dir"
        write_ota_state "error" 0 "$sz" "$sz" "Corrupt zip archive." "corrupt_zip" ""
        return 1
    fi
    printf '[LOCAL] Zip integrity OK\n[LOCAL] Extracting AnyKernel3 installer...\n' >> "$log_f"

    write_ota_state "flashing" 100 "$sz" "$sz" "Flashing kernel image..." "" ""
    unzip -oq "$zip" "META-INF/com/google/android/update-binary" -d "$tmp" >> "$log_f" 2>&1 || {
        printf '[LOCAL] ERROR: update-binary not found (not an AnyKernel3 zip?)\n' >> "$log_f"
        rm -rf "$ota_dir"
        write_ota_state "error" 0 "$sz" "$sz" "Not a valid AnyKernel3 zip." "no_update_binary" ""
        return 1
    }
    chmod 0755 "$tmp/META-INF/com/google/android/update-binary"
    printf '[LOCAL] Running AnyKernel3...\n' >> "$log_f"
    if ! sh "$tmp/META-INF/com/google/android/update-binary" 3 1 "$zip" >> "$log_f" 2>&1; then
        printf '[LOCAL] ERROR: AnyKernel3 exited with failure\n' >> "$log_f"
        rm -rf "$ota_dir"
        write_ota_state "error" 0 "$sz" "$sz" "Kernel flash failed — check log." "flash_failed" ""
        return 1
    fi

    tag=""
    case "$(printf '%s' "$base" | tr 'A-Z' 'a-z')" in
        *bizarre*)
            # Do not mark CI/prerelease zips (YYYY-MM-DD-<run_id>) as the final release tag
            if ! printf '%s' "$base" | grep -qE '20[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9]{6,}'; then
                tag="$(printf '%s' "$base" | grep -oE '20[0-9]{2}-[0-9]{2}-[0-9]{2}' | head -n 1)"
            fi
            ;;
    esac
    if [ -n "$tag" ]; then
        printf '%s\n' "$tag" > "$OTA_TAG_FILE"
        update_mod_desc 0 ""
    fi
    rm -rf "$ota_dir"
    printf '[LOCAL] Done! Reboot to apply %s.\n' "$base" >> "$log_f"
    write_ota_state "done" 100 "$sz" "$sz" "Flashed — reboot to apply." "" "$tag"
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
        if [ "$KEY" = "OC" ]; then
            if [ "$VAL" = "1" ]; then
                apply_oc_cap "$OC_LIT_SAFE" "$OC_BIG_SAFE" "$MODE"
                # Disable CPU undervolt when CPU OC is enabled for stability
                apply_pair UV_LIT 0 "$MODE"
                apply_pair UV_BIG 0 "$MODE"
            else
                [ "$MODE" != "test" ] && set_conf CPU_LIT_MAX "" && set_conf CPU_BIG_MAX ""
                CPU_LIT_MAX=""; CPU_BIG_MAX=""
            fi
        elif [ "$KEY" = "GPU_OC" ]; then
            if [ "$VAL" = "0" ]; then
                [ "$MODE" != "test" ] && set_conf GPU_MAX ""
                GPU_MAX=""
            elif [ -n "$GPU_MAX" ]; then
                apply_pair GPU_MAX "$GPU_MAX" "$MODE"
            fi
        elif [ "$KEY" = "DSU_OC" ]; then
            if [ "$VAL" = "1" ]; then
                apply_pair DSU_MAX "$OC_DSU_SAFE" "$MODE"
                apply_pair UV_DSU 0 "$MODE"
            else
                [ "$MODE" != "test" ] && set_conf DSU_MAX ""
                DSU_MAX=""
            fi
        fi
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
                [ "$MODE" != "test" ] && set_conf CPU_LIT_MAX "" && set_conf CPU_BIG_MAX "" && set_conf GPU_MAX "" && set_conf DSU_MAX ""
                apply_pair GPU_OC 0 "$MODE"
                apply_pair DSU_OC 0 "$MODE"
                apply_pair THERMAL_OC 0 "$MODE"
                apply_pair GPU_GOV Interactive "$MODE"
                apply_pair CPU_LIT_GOV schedutil "$MODE"
                apply_pair CPU_BIG_GOV schedutil "$MODE"
                apply_pair SMOOTH_TUNE 0 "$MODE"
                apply_pair BORE_ENABLED 1 "$MODE"
                apply_pair MGLRU_MIN_TTL 1000 "$MODE"
                apply_pair WL_BLOCK 0 "$MODE"
                for k in UV_LIT UV_BIG UV_DSU UV_GPU; do apply_pair "$k" 0 "$MODE"; done
                ;;
            smooth|balanced)
                apply_pair OC 0 "$MODE"
                [ "$MODE" != "test" ] && set_conf CPU_LIT_MAX "" && set_conf CPU_BIG_MAX "" && set_conf GPU_MAX "" && set_conf DSU_MAX ""
                apply_pair GPU_OC 0 "$MODE"
                apply_pair DSU_OC 0 "$MODE"
                apply_pair THERMAL_OC 0 "$MODE"
                apply_pair GPU_GOV Interactive "$MODE"
                apply_pair CPU_LIT_GOV energy_aware "$MODE"
                apply_pair CPU_BIG_GOV energy_aware "$MODE"
                apply_pair SMOOTH_TUNE 1 "$MODE"
                apply_pair BORE_ENABLED 1 "$MODE"
                apply_pair MGLRU_MIN_TTL 1000 "$MODE"
                apply_pair IO_SCHED adios "$MODE"
                apply_pair WL_BLOCK 0 "$MODE"
                for k in UV_LIT UV_BIG UV_DSU UV_GPU; do apply_pair "$k" 0 "$MODE"; done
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
                apply_oc_cap "$OC_LIT_SAFE" "$OC_BIG_SAFE" "$MODE"
                apply_pair GPU_OC 1 "$MODE"
                [ "$MODE" != "test" ] && set_conf GPU_MAX "$OC_GPU_PEAK"
                apply_pair DSU_OC 1 "$MODE"
                apply_pair DSU_MAX "$OC_DSU_SAFE" "$MODE"
                apply_pair THERMAL_OC 1 "$MODE"
                apply_pair GPU_GOV Booster "$MODE"
                apply_pair SMOOTH_TUNE 1 "$MODE"
                apply_pair BORE_ENABLED 1 "$MODE"
                apply_pair IO_SCHED adios "$MODE"
                for k in UV_LIT UV_BIG UV_DSU UV_GPU; do apply_pair "$k" 0 "$MODE"; done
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
                [ "$MODE" != "test" ] && set_conf CPU_LIT_MAX "" && set_conf CPU_BIG_MAX "" && set_conf GPU_MAX "" && set_conf DSU_MAX ""
                apply_pair GPU_OC 0 "$MODE"
                apply_pair DSU_OC 0 "$MODE"
                apply_pair THERMAL_OC 0 "$MODE"
                apply_pair GPU_GOV Interactive "$MODE"
                apply_pair CPU_LIT_GOV energy_aware "$MODE"
                apply_pair CPU_BIG_GOV energy_aware "$MODE"
                apply_pair SMOOTH_TUNE 0 "$MODE"
                apply_pair BORE_ENABLED 1 "$MODE"
                apply_pair MGLRU_MIN_TTL 1000 "$MODE"
                for k in UV_LIT UV_BIG UV_DSU UV_GPU; do apply_pair "$k" -1 "$MODE"; done
                apply_pair KSM 0 "$MODE"
                apply_pair WL_BLOCK 1 "$MODE"
                ;;
            max)
                apply_pair OC 1 "$MODE"
                apply_oc_cap "$OC_LIT_PEAK" "$OC_BIG_PEAK" "$MODE"
                apply_pair GPU_OC 1 "$MODE"
                [ "$MODE" != "test" ] && set_conf GPU_MAX "$OC_GPU_PEAK"
                apply_pair DSU_OC 1 "$MODE"
                apply_pair DSU_MAX 1898000 "$MODE"
                apply_pair THERMAL_OC 1 "$MODE"
                apply_pair GPU_GOV Booster "$MODE"
                apply_pair SMOOTH_TUNE 1 "$MODE"
                apply_pair BORE_ENABLED 1 "$MODE"
                apply_pair IO_SCHED adios "$MODE"
                for k in UV_LIT UV_BIG UV_DSU UV_GPU; do apply_pair "$k" 0 "$MODE"; done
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
        [ -x "$RUST_BIN" ] && exec "$RUST_BIN" "$@"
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
        [ -x "$RUST_BIN" ] && exec "$RUST_BIN" "$@"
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
    set_cluster_max)
        [ -x "$RUST_BIN" ] && exec "$RUST_BIN" "$@"
        POL="$2"
        FREQ="$(sanitize_num "$3")"
        MODE="${4:-persist}"
        case "$POL" in
            0) PDIR="$CPU0"; CKEY="CPU_LIT_MAX" ;;
            4) PDIR="$CPU4"; CKEY="CPU_BIG_MAX" ;;
            *) echo "Invalid cluster: $POL" >&2; exit 1 ;;
        esac
        if [ -z "$FREQ" ] || [ "$FREQ" = "0" ]; then
            [ "$MODE" != "test" ] && set_conf "$CKEY" ""
            if [ "$OC" = "1" ]; then
                write_val "$PARAM_DIR/oc" 1 || true
            else
                write_val "$PARAM_DIR/oc" 0 || true
            fi
            exit 0
        fi
        AVAIL="$(read_str "$PDIR/scaling_available_frequencies")"
        if ! printf ' %s ' "$AVAIL" | grep -q " ${FREQ} "; then
            echo "Invalid freq: $FREQ" >&2
            exit 1
        fi
        [ "$MODE" != "test" ] && set_conf "$CKEY" "$FREQ"
        write_val "$PDIR/scaling_max_freq" "$FREQ" || true
        ;;
    set_zram)
        GB="$(validate_kv ZRAM_SIZE "$2")"
        MODE="${3:-persist}"
        [ -n "$GB" ] || { echo '{"ok":0,"error":"invalid_size"}'; exit 1; }
        OUT="$(apply_zram_size "$GB")"
        RC=$?
        if [ "$RC" -eq 0 ] && [ "$MODE" != "test" ]; then
            set_conf ZRAM_SIZE "$GB"
        fi
        printf '%s\n' "$OUT"
        exit "$RC"
        ;;
    set_domain_max)
        [ -x "$RUST_BIN" ] && exec "$RUST_BIN" "$@"
        DOM="$2"
        FREQ="$(sanitize_num "$3")"
        MODE="${4:-persist}"
        case "$DOM" in
            gpu)
                [ -n "$FREQ" ] || { echo "Invalid freq" >&2; exit 1; }
                AVAIL="$(read_str "$GPU_TABLE_NODE")"
                printf ' %s ' "$AVAIL" | grep -q " ${FREQ} " || { echo "Invalid GPU freq: $FREQ" >&2; exit 1; }
                [ "$MODE" != "test" ] && set_conf GPU_MAX "$FREQ"
                write_val "$GPU_MAX_NODE" "$FREQ" || true
                ;;
            dsu)
                [ -n "$FREQ" ] || { echo "Invalid freq" >&2; exit 1; }
                AVAIL="$(awk '{printf "%s%s",(NR>1?" ":""),$1}' "$DSU_TIS_NODE" 2>/dev/null) 1196000 1898000"
                printf ' %s ' "$AVAIL" | grep -q " ${FREQ} " || { echo "Invalid DSU freq: $FREQ" >&2; exit 1; }
                [ "$MODE" != "test" ] && set_conf DSU_MAX "$FREQ"
                write_val "$DSU_MAX_NODE" "$FREQ" || true
                ;;
            *) echo "Invalid domain: $DOM" >&2; exit 1 ;;
        esac
        ;;
    ota_badge)
        update_mod_desc "$2" "$3"
        echo '{"ok":1}'
        ;;
    ota_refresh_badge)
        has_http_client || { echo '{"ok":0,"error":"no_http_client"}'; exit 1; }
        BODY="$(fetch_ota_manifest)" || { echo '{"ok":0,"error":"fetch_failed"}'; exit 1; }
        TAG="$(printf '%s' "$BODY" | sed -n 's/.*"tag"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
        [ -n "$TAG" ] || { echo '{"ok":0,"error":"no_tag"}'; exit 1; }
        CUR_TAG="$(get_cur_ota_tag)"
        if is_remote_tag_newer "$TAG" "$CUR_TAG"; then
            update_mod_desc 1 "$TAG"
            printf '{"ok":1,"update":1,"remote":"%s","current":"%s"}\n' "$TAG" "$CUR_TAG"
        else
            update_mod_desc 0 ""
            printf '{"ok":1,"update":0,"remote":"%s","current":"%s"}\n' "$TAG" "$CUR_TAG"
        fi
        ;;
    ota_check)
        has_http_client || { echo '{"error":"no_http_client"}'; exit 0; }
        if ! BODY="$(fetch_ota_manifest)"; then
            echo '{"error":"fetch_failed"}'
            exit 0
        fi
        printf '%s\n' "$BODY"
        ;;
    ota_flash_start)
        URL="$2"
        EXPECT_SHA="$3"
        TOTAL="$(sanitize_num "$4")"
        case "$URL" in
            https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases/download/*) ;;
            *) echo '{"ok":0,"error":"invalid_url"}'; exit 1 ;;
        esac
        has_http_client || { echo '{"ok":0,"error":"http_client_missing"}'; exit 1; }
        write_ota_state "downloading" 0 0 "${TOTAL:-0}" "Starting download..." "" ""
        if command -v setsid >/dev/null 2>&1; then
            setsid sh "$0" _ota_worker "$URL" "$EXPECT_SHA" "${TOTAL:-0}" </dev/null >/dev/null 2>&1 &
        else
            sh "$0" _ota_worker "$URL" "$EXPECT_SHA" "${TOTAL:-0}" </dev/null >/dev/null 2>&1 &
        fi
        echo '{"ok":1}'
        ;;
    _ota_worker)
        run_ota_worker "$2" "$3" "$4"
        ;;
    ota_flash_status)
        if [ -r "$DATA_DIR/.ota_state" ]; then
            cat "$DATA_DIR/.ota_state"
        else
            echo '{"phase":"idle","pct":0,"got":0,"total":0,"msg":"","error":"","tag":""}'
        fi
        ;;
    ota_flash_log)
        if [ -r "$DATA_DIR/.ota_log" ]; then
            tr -d '\r' < "$DATA_DIR/.ota_log" \
                | sed -E '/^[[:space:]]*(progress|set_progress) /d; /TLS certificate validation not implemented/d; s/^[[:space:]]*ui_print[[:space:]]?//; /^[[:space:]]*inflating:/d; /^[[:space:]]*Archive:/d' \
                | awk 'NF{blank=0; print; next} !blank{blank=1; print}' \
                | tail -n 160
        fi
        ;;
    local_zips)
        printf '['
        ls -1t /sdcard/Download/*.zip /sdcard/*.zip 2>/dev/null | head -n 40 | awk '
            BEGIN { first = 1 }
            {
                fp = $0
                nm = fp; sub(/^.*\//, "", nm)
                gsub(/["\\\r]/, "", fp)
                gsub(/["\\\r]/, "", nm)
                cmd = "wc -c < \"" fp "\" 2>/dev/null"
                sz = 0
                if ((cmd | getline line) > 0) sz = line + 0
                close(cmd)
                if (!first) printf ","
                first = 0
                printf "{\"name\":\"%s\",\"path\":\"%s\",\"size\":%d}", nm, fp, sz
            }
        '
        printf ']\n'
        ;;
    local_flash_start)
        ZIP_PATH="$2"
        case "$ZIP_PATH" in
            *..*) echo '{"ok":0,"error":"invalid_path"}'; exit 1 ;;
            /sdcard/*.zip|/storage/emulated/0/*.zip) ;;
            *) echo '{"ok":0,"error":"invalid_path"}'; exit 1 ;;
        esac
        [ -f "$ZIP_PATH" ] && [ -s "$ZIP_PATH" ] || { echo '{"ok":0,"error":"file_not_found"}'; exit 1; }
        write_ota_state "verifying" 100 0 0 "Starting local flash..." "" ""
        if command -v setsid >/dev/null 2>&1; then
            setsid sh "$0" _local_worker "$ZIP_PATH" </dev/null >/dev/null 2>&1 &
        else
            sh "$0" _local_worker "$ZIP_PATH" </dev/null >/dev/null 2>&1 &
        fi
        echo '{"ok":1}'
        ;;
    _local_worker)
        run_local_worker "$2"
        ;;
    ota_flash)
        URL="$2"
        EXPECT_SHA="$3"
        KIND="${4:-kernel}"
        case "$URL" in
            https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases/download/*) ;;
            *) echo '{"ok":0,"error":"invalid_url"}'; exit 1 ;;
        esac
        has_http_client || { echo '{"ok":0,"error":"http_client_missing"}'; exit 1; }
        OTA_DIR="$DATA_DIR/ota"
        ZIP="$OTA_DIR/update.zip"
        TMP="$OTA_DIR/ak3_tmp"
        rm -rf "$OTA_DIR"
        mkdir -p "$OTA_DIR" "$TMP"
        if ! http_download "$URL" "$ZIP"; then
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
        if [ "$KIND" = "kernel" ]; then
            TAG="$(printf '%s' "$URL" | sed -n 's|.*/releases/download/\([^/]*\)/.*|\1|p')"
            [ -n "$TAG" ] && printf '%s\n' "$TAG" > "$OTA_TAG_FILE"
            update_mod_desc 0 ""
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
        [ -x "$RUST_BIN" ] && exec "$RUST_BIN" status
        IFS= read -r KVER < /proc/sys/kernel/osrelease 2>/dev/null || KVER=""
        KVER="${KVER%$'\r'}"
        [ -n "$KVER" ] || KVER="Bizarre Kernel"

        CPU_LIT_MAX_CFG="${CPU_LIT_MAX:-}"
        CPU_BIG_MAX_CFG="${CPU_BIG_MAX:-}"
        read_num_v CPU_LIT_MAX "$CPU0/scaling_max_freq" 0
        read_num_v CPU_LIT_MIN_CUR "$CPU0/scaling_min_freq" 0
        read_num_v CPU_LIT_CUR "$CPU0/scaling_cur_freq" 0
        read_str_v CPU_LIT_GOV_CUR "$CPU0/scaling_governor"
        read_str_v CPU_LIT_GOVS "$CPU0/scaling_available_governors"
        read_str_v CPU_LIT_FREQS "$CPU0/scaling_available_frequencies"

        read_num_v CPU_BIG_MAX "$CPU4/scaling_max_freq" 0
        read_num_v CPU_BIG_MIN_CUR "$CPU4/scaling_min_freq" 0
        read_num_v CPU_BIG_CUR "$CPU4/scaling_cur_freq" 0
        read_str_v CPU_BIG_GOV_CUR "$CPU4/scaling_governor"
        read_str_v CPU_BIG_GOVS "$CPU4/scaling_available_governors"
        read_str_v CPU_BIG_FREQS "$CPU4/scaling_available_frequencies"

        read_num_v GPU_MAX "$GPU_MAX_NODE" 0
        read_num_v GPU_MIN_CUR "$GPU_MIN_NODE" 0
        read_num_v GPU_CUR "$GPU_CUR_NODE" 0
        read_str_v GPU_GOV_CUR "$GPU_GOV_NODE"
        read_str_v GPU_FREQS "$GPU_TABLE_NODE"

        read_num_v DSU_CUR "$DSU_CUR_NODE" 0
        read_bool_v DSU_LIVE "$PARAM_DIR/dsu_oc"
        read_num_v DSU_MAX "$DSU_MAX_NODE" 0
        if [ "$DSU_MAX" = "0" ]; then
            [ "$DSU_LIVE" = "1" ] && DSU_MAX="1898000" || DSU_MAX="1196000"
        fi
        DSU_FREQS=""
        [ -r "$DSU_TIS_NODE" ] && DSU_FREQS="$(awk '{printf "%s%s",(NR>1?" ":""),$1}' "$DSU_TIS_NODE" 2>/dev/null)"

        read_bool_v OC_LIVE "$PARAM_DIR/oc"
        read_bool_v GPU_LIVE "$PARAM_DIR/gpu_oc"
        read_bool_v THERMAL_LIVE "$PARAM_DIR/thermal_oc"

        SUP_OC=0; [ -w "$PARAM_DIR/oc" ] && SUP_OC=1
        SUP_GPU=0; [ -w "$PARAM_DIR/gpu_oc" ] && SUP_GPU=1
        SUP_DSU=0; [ -w "$PARAM_DIR/dsu_oc" ] && SUP_DSU=1
        SUP_THERMAL=0; [ -w "$PARAM_DIR/thermal_oc" ] && SUP_THERMAL=1

        read_num_v UV_LIT_CUR "/sys/kernel/percent_margin/cpucl0_margin_percent" 0
        read_num_v UV_BIG_CUR "/sys/kernel/percent_margin/cpucl1_margin_percent" 0
        read_num_v UV_DSU_CUR "/sys/kernel/percent_margin/dsu_margin_percent" 0
        read_num_v UV_GPU_CUR "/sys/kernel/percent_margin/g3d_margin_percent" 0

        T_BIG=0; T_LIT=0; T_G3D=0
        set -- $(awk '
            FNR == 1 {
                d = FILENAME; sub(/\/[^\/]+$/, "", d)
                f = FILENAME; sub(/^.*\//, "", f)
            }
            {
                v = $0; gsub(/\r/, "", v)
                if (f == "type") ty[d] = v
                else if (f == "temp") tv[d] = v + 0
            }
            END {
                b = 0; l = 0; g = 0
                for (d in ty) {
                    if (ty[d] == "BIG") b = tv[d]
                    else if (ty[d] == "LITTLE") l = tv[d]
                    else if (ty[d] == "G3D") g = tv[d]
                }
                print b, l, g
            }
        ' /sys/class/thermal/thermal_zone*/type /sys/class/thermal/thermal_zone*/temp 2>/dev/null)
        T_BIG="${1:-0}"; T_LIT="${2:-0}"; T_G3D="${3:-0}"

        read_num_v BAT_CAP "$BAT_CAP_NODE" 0
        read_num_v BAT_TEMP "$BAT_TEMP_NODE" 0
        read_num_v BAT_CURR "$BAT_CURR_NODE" 0
        read_str_v BAT_STAT "$BAT_STAT_NODE"

        # RAM / ZRAM / Uptime / Loadavg
        set -- $(awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{print t+0, a+0}' /proc/meminfo 2>/dev/null)
        RAM_TOTAL="${1:-0}"
        RAM_AVAIL="${2:-0}"

        read_num_v ZRAM_TOTAL /sys/block/zram0/disksize 0
        ZRAM_USED=0
        ZRAM_COMPR=0
        ZRAM_MEM_USED=0
        ZRAM_SAME=0
        ZRAM_RECOMP=0
        if [ -r /sys/block/zram0/mm_stat ]; then
            read -r _zr _zc _zm _ _ _zs _ _ _ _zrc _ < /sys/block/zram0/mm_stat 2>/dev/null || true
            case "$_zr" in ''|*[!0-9]*) ZRAM_USED=0 ;; *) ZRAM_USED="$_zr" ;; esac
            case "$_zc" in ''|*[!0-9]*) ZRAM_COMPR=0 ;; *) ZRAM_COMPR="$_zc" ;; esac
            case "$_zm" in ''|*[!0-9]*) ZRAM_MEM_USED=0 ;; *) ZRAM_MEM_USED="$_zm" ;; esac
            case "$_zs" in ''|*[!0-9]*) ZRAM_SAME=0 ;; *) ZRAM_SAME="$_zs" ;; esac
            case "$_zrc" in ''|*[!0-9]*) ZRAM_RECOMP=0 ;; *) ZRAM_RECOMP="$_zrc" ;; esac
        fi
        ZRAM_ALGO=""
        [ -r /sys/block/zram0/comp_algorithm ] && ZRAM_ALGO="$(parse_bracket_active < /sys/block/zram0/comp_algorithm)"
        ZRAM_RECOMP_ALGO=""
        [ -r /sys/block/zram0/recomp_algorithm ] && ZRAM_RECOMP_ALGO="$(parse_bracket_active < /sys/block/zram0/recomp_algorithm)"
        read_num_v ZRAM_AUTO_RECOMP /sys/block/zram0/auto_recomp 0

        UPTIME_SEC=0
        if [ -r /proc/uptime ]; then
            read -r _up _ < /proc/uptime 2>/dev/null || _up=""
            UPTIME_SEC="${_up%%.*}"
            case "$UPTIME_SEC" in ''|*[!0-9]*) UPTIME_SEC=0 ;; esac
        fi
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
        LOADAVG=""
        if [ -r /proc/loadavg ]; then
            IFS=' ' read -r _l1 _l2 _l3 _ < /proc/loadavg 2>/dev/null || true
            LOADAVG="${_l1} ${_l2} ${_l3}"
        fi
        CPU_STAT_TOTAL=0
        CPU_STAT_IDLE=0
        if [ -r /proc/stat ]; then
            IFS=' ' read -r _c0 _cu _cn _cs _ci _cw _cq _cx _cst _ < /proc/stat 2>/dev/null || true
            if [ "$_c0" = "cpu" ]; then
                CPU_STAT_TOTAL=$(( _cu + _cn + _cs + _ci + _cw + _cq + _cx + _cst ))
                CPU_STAT_IDLE=$(( _ci + _cw ))
            fi
        fi

        NET_TYPE="$(detect_net_type)"
        read_str_v TCP_CUR "$TCP_CC_NODE"
        read_str_v TCP_AVAIL "$TCP_AVAIL_NODE"
        read_str_v QDISC_CUR "$QDISC_NODE"
        QDISC_AVAIL="fq cake fq_codel codel sfq prio pfifo_fast"
        read_num_v TCP_FO_CUR "$TCP_FO_NODE" -1
        read_num_v TCP_ECN_CUR "$TCP_ECN_NODE" -1

        read_str_v MGLRU_RAW "$MGLRU_NODE"
        MGLRU_CUR=-1
        if [ -r "$MGLRU_NODE" ]; then
            case "$MGLRU_RAW" in
                0|0x0000|0x0|n|N) MGLRU_CUR=0 ;;
                *) MGLRU_CUR=1 ;;
            esac
        fi
        read_num_v MGLRU_MIN_TTL_CUR "/sys/kernel/mm/lru_gen/min_ttl_ms" -1
        read_num_v BORE_CUR "/proc/sys/kernel/sched_bore" -1
        read_num_v BORE_SCALE_CUR "/proc/sys/kernel/sched_burst_penalty_scale" -1
        read_num_v UCLAMP_FLOOR_CUR "/proc/sys/kernel/sched_uclamp_floor" -1
        read_num_v PELT_MULT_CUR "/proc/sys/kernel/sched_pelt_multiplier" -1
        WB_RECOMP_CUR=-1
        if [ -r /sys/module/zram/parameters/wb_recomp_enabled ]; then
            read_str_v _wbrec /sys/module/zram/parameters/wb_recomp_enabled
            case "$_wbrec" in
                Y|y|1) WB_RECOMP_CUR=1 ;;
                N|n|0) WB_RECOMP_CUR=0 ;;
            esac
        fi
        read_num_v WB_RECOMP_AGE_CUR "/sys/module/zram/parameters/wb_recomp_min_age_s" -1
        ADIOS_OVERRIDE_CUR=-1
        if [ -r /sys/module/elevator/parameters/adios_init_override ]; then
            read_str_v _aov /sys/module/elevator/parameters/adios_init_override
            case "$_aov" in
                Y|y|1) ADIOS_OVERRIDE_CUR=1 ;;
                N|n|0) ADIOS_OVERRIDE_CUR=0 ;;
            esac
        fi
        read_num_v KSM_CUR "$KSM_NODE" -1
        read_num_v SWAP_CUR "$SWAP_NODE" -1
        read_num_v DIRTY_CUR "$DIRTY_NODE" -1
        read_num_v VFS_CUR "$VFS_NODE" -1

        QDIR="$(find_blk_queue)"
        RA_CUR=0
        IO_CUR=""
        IO_AVAIL=""
        IO_WB_CUR=-1
        ADIOS_RP_CUR=-1
        if [ -n "$QDIR" ]; then
            read_num_v RA_CUR "$QDIR/read_ahead_kb" 0
            read_num_v IO_WB_CUR "$QDIR/iosched/wb_triggered" -1
            read_num_v ADIOS_RP_CUR "$QDIR/iosched/read_priority" -1
            if [ -r "$QDIR/scheduler" ]; then
                IFS= read -r _ios < "$QDIR/scheduler" 2>/dev/null || _ios=""
                _ios="${_ios%$'\r'}"
                IO_CUR="$(printf '%s' "$_ios" | sed -n 's/.*\[\([^]]*\)\].*/\1/p')"
                IO_AVAIL="$(printf '%s' "$_ios" | tr -d '[]"\\')"
            fi
        fi

        RB=0
        [ -f "$ROLLED_BACK" ] && RB=1

        WL_LIST_SAFE="$(sanitize_wl "$WL_LIST")"
        read_str_v _WL_LIVE_RAW "$WL_BLOCK_NODE"
        WL_LIVE_SAFE="$(sanitize_wl "$_WL_LIVE_RAW")"
        read_str_v WL_VER /sys/class/misc/boeffla_wakelock_blocker/version

        # Installed kernel OTA tag (newer of saved ota_tag and live /proc/version build date)
        OTA_TAG_CUR="$(get_cur_ota_tag)"

        # Unused in current UI; keep empty array for JSON schema compatibility (avoids scanning 2,300+ wakeup files)
        WL_TOP=""

        # Per-core live status (CPU 0..7) — zero-fork builtin reads
        CORES=""
        first=1
        for i in 0 1 2 3 4 5 6 7; do
            cdir="/sys/devices/system/cpu/cpu${i}"
            con=1
            [ "$i" != "0" ] && [ -r "$cdir/online" ] && read_num_v con "$cdir/online" 1
            cfreq=0
            cmax=0
            if [ "$con" = "1" ]; then
                read_num_v cfreq "$cdir/cpufreq/scaling_cur_freq" 0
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

        printf '{"kernel":"%s","rolled_back":%s,"uptime_sec":%s,"deep_sleep_sec":%s,"cpu_stat_total":%s,"cpu_stat_idle":%s,"loadavg":"%s","ram_total_kb":%s,"ram_avail_kb":%s,"zram_total_b":%s,"zram_used_b":%s,"zram_compr_b":%s,"zram_mem_b":%s,"zram_same_p":%s,"zram_recomp_p":%s,"zram_algo":"%s","zram_recomp_algo":"%s","zram_auto_recomp":%s,"ZRAM_SIZE":"%s","cpu_lit_max":%s,"cpu_lit_max_cfg":"%s","cpu_lit_min":%s,"cpu_lit_cur":%s,"cpu_lit_gov":"%s","cpu_lit_govs":"%s","cpu_lit_freqs":"%s","cpu_big_max":%s,"cpu_big_max_cfg":"%s","cpu_big_min":%s,"cpu_big_cur":%s,"cpu_big_gov":"%s","cpu_big_govs":"%s","cpu_big_freqs":"%s","cores":[%s],"gpu_max":%s,"gpu_min":%s,"gpu_cur":%s,"gpu_gov_cur":"%s","gpu_freqs":"%s","dsu_max":%s,"dsu_cur":%s,"dsu_freqs":"%s","t_big":%s,"t_lit":%s,"t_g3d":%s,"bat_cap":%s,"bat_temp":%s,"bat_curr":%s,"bat_stat":"%s","oc_live":%s,"gpu_live":%s,"dsu_live":%s,"thermal_live":%s,"sup_oc":%s,"sup_gpu":%s,"sup_dsu":%s,"sup_thermal":%s,"uv_lit_cur":%s,"uv_big_cur":%s,"uv_dsu_cur":%s,"uv_gpu_cur":%s,"net_type":"%s","tcp_cur":"%s","tcp_avail":"%s","qdisc_cur":"%s","qdisc_avail":"%s","wifi_tcp":"%s","wifi_qdisc":"%s","cell_tcp":"%s","cell_qdisc":"%s","tcp_fo_cur":%s,"tcp_ecn_cur":%s,"mglru_cur":%s,"mglru_min_ttl_cur":%s,"bore_cur":%s,"bore_scale_cur":%s,"uclamp_floor_cur":%s,"pelt_mult_cur":%s,"wb_recomp_cur":%s,"wb_recomp_age_cur":%s,"io_wb_cur":%s,"adios_rp_cur":%s,"adios_override_cur":%s,"ksm_cur":%s,"swappiness":%s,"dirty_ratio":%s,"vfs_pressure":%s,"io_cur":"%s","io_avail":"%s","ra_cur":%s,"wl_live":"%s","wl_ver":"%s","wl_top":[%s],"custom_profiles":[%s],"OC":%s,"GPU_OC":%s,"DSU_OC":%s,"THERMAL_OC":%s,"GPU_GOV":"%s","UV_LIT":%s,"UV_BIG":%s,"UV_DSU":%s,"UV_GPU":%s,"FAST_CHARGE":%s,"WL_BLOCK":%s,"WL_LIST":"%s","OTA_VARIANT":"%s","OTA_ENABLED":%s,"OTA_TAG":"%s","BOOT_SAVE":%s,"BOOTLOOP_GUARD":%s,"LIQUID_GLASS":%s,"MGLRU_MIN_TTL":%s,"BORE_ENABLED":%s,"BORE_SCALE":%s,"UCLAMP_FLOOR":%s,"PELT_MULT":%s,"SMOOTH_TUNE":%s,"WB_RECOMP_ENABLED":%s,"WB_RECOMP_AGE":%s,"ADIOS_READ_PRIO":%s,"ADIOS_INIT_OVERRIDE":%s}\n' \
            "$KVER" "$RB" "$UPTIME_SEC" "$DEEP_SLEEP_SEC" "$CPU_STAT_TOTAL" "$CPU_STAT_IDLE" "$LOADAVG" "$RAM_TOTAL" "$RAM_AVAIL" "$ZRAM_TOTAL" "$ZRAM_USED" "$ZRAM_COMPR" "$ZRAM_MEM_USED" "$ZRAM_SAME" "$ZRAM_RECOMP" "$ZRAM_ALGO" "$ZRAM_RECOMP_ALGO" "$ZRAM_AUTO_RECOMP" "$ZRAM_SIZE" \
            "$CPU_LIT_MAX" "${CPU_LIT_MAX_CFG:-$CPU_LIT_MAX}" "$CPU_LIT_MIN_CUR" "$CPU_LIT_CUR" "$CPU_LIT_GOV_CUR" "$CPU_LIT_GOVS" "$CPU_LIT_FREQS" \
            "$CPU_BIG_MAX" "${CPU_BIG_MAX_CFG:-$CPU_BIG_MAX}" "$CPU_BIG_MIN_CUR" "$CPU_BIG_CUR" "$CPU_BIG_GOV_CUR" "$CPU_BIG_GOVS" "$CPU_BIG_FREQS" "$CORES" \
            "$GPU_MAX" "$GPU_MIN_CUR" "$GPU_CUR" "$GPU_GOV_CUR" "$GPU_FREQS" "$DSU_MAX" "$DSU_CUR" "$DSU_FREQS" \
            "$T_BIG" "$T_LIT" "$T_G3D" \
            "$BAT_CAP" "$BAT_TEMP" "$BAT_CURR" "$BAT_STAT" \
            "$OC_LIVE" "$GPU_LIVE" "$DSU_LIVE" "$THERMAL_LIVE" \
            "$SUP_OC" "$SUP_GPU" "$SUP_DSU" "$SUP_THERMAL" \
            "$UV_LIT_CUR" "$UV_BIG_CUR" "$UV_DSU_CUR" "$UV_GPU_CUR" \
            "$NET_TYPE" "$TCP_CUR" "$TCP_AVAIL" "$QDISC_CUR" "$QDISC_AVAIL" "$WIFI_TCP" "$WIFI_QDISC" "$CELL_TCP" "$CELL_QDISC" "$TCP_FO_CUR" "$TCP_ECN_CUR" \
            "$MGLRU_CUR" "$MGLRU_MIN_TTL_CUR" "$BORE_CUR" "$BORE_SCALE_CUR" "$UCLAMP_FLOOR_CUR" "$PELT_MULT_CUR" "$WB_RECOMP_CUR" "$WB_RECOMP_AGE_CUR" "$IO_WB_CUR" "$ADIOS_RP_CUR" "$ADIOS_OVERRIDE_CUR" "$KSM_CUR" "$SWAP_CUR" "$DIRTY_CUR" "$VFS_CUR" \
            "$IO_CUR" "$IO_AVAIL" "$RA_CUR" "$WL_LIVE_SAFE" "$WL_VER" "$WL_TOP" "$CPROFS" \
            "$OC" "$GPU_OC" "$DSU_OC" "$THERMAL_OC" "$GPU_GOV" \
            "$UV_LIT" "$UV_BIG" "$UV_DSU" "$UV_GPU" \
            "$FAST_CHARGE" "$WL_BLOCK" "$WL_LIST_SAFE" "$OTA_VARIANT" "$OTA_ENABLED" "$OTA_TAG_CUR" "$BOOT_SAVE" "$BOOTLOOP_GUARD" "$LIQUID_GLASS" \
            "${MGLRU_MIN_TTL:-1000}" "${BORE_ENABLED:-1}" "${BORE_SCALE:-1280}" "${UCLAMP_FLOOR:-1}" "${PELT_MULT:-2}" "${SMOOTH_TUNE:-1}" "${WB_RECOMP_ENABLED:-1}" "${WB_RECOMP_AGE:-1800}" "${ADIOS_READ_PRIO:-8}" "${ADIOS_INIT_OVERRIDE:-1}"
        ;;
esac
