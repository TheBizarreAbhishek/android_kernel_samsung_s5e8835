use std::collections::BTreeMap;
use std::env;
use std::fs::{self, File};
use std::io::{BufRead, BufReader};
use std::path::Path;
use std::process::{Command, ExitCode};
use std::thread;
use std::time::Duration;

const DATA_DIR: &str = "/data/adb/bizarre_companion";
const CONF_PATH: &str = "/data/adb/bizarre_companion/config.env";
const PROF_DIR: &str = "/data/adb/bizarre_companion/profiles";
const ROLLED_BACK: &str = "/data/adb/bizarre_companion/.rolled_back";
const OTA_TAG_FILE: &str = "/data/adb/bizarre_companion/ota_tag";

const PARAM_DIR: &str = "/sys/module/exynos_oc_tune/parameters";
const CPU0: &str = "/sys/devices/system/cpu/cpufreq/policy0";
const CPU4: &str = "/sys/devices/system/cpu/cpufreq/policy4";
const GPU_MAX_NODE: &str = "/sys/kernel/gpu/gpu_max_clock";
const GPU_MIN_NODE: &str = "/sys/kernel/gpu/gpu_min_clock";
const GPU_CUR_NODE: &str = "/sys/kernel/gpu/gpu_clock";
const GPU_GOV_NODE: &str = "/sys/kernel/gpu/gpu_governor";
const GPU_TABLE_NODE: &str = "/sys/kernel/gpu/gpu_freq_table";
const DSU_MAX_NODE: &str = "/sys/devices/platform/exynos-dsufreq/dsufreq/scaling_max_freq";
const DSU_CUR_NODE: &str = "/sys/devices/platform/exynos-dsufreq/dsufreq/scaling_cur_freq";
const DSU_TIS_NODE: &str = "/sys/devices/platform/exynos-dsufreq/dsufreq/time_in_state";
const TCP_CC_NODE: &str = "/proc/sys/net/ipv4/tcp_congestion_control";
const TCP_AVAIL_NODE: &str = "/proc/sys/net/ipv4/tcp_available_congestion_control";
const QDISC_NODE: &str = "/proc/sys/net/core/default_qdisc";
const TCP_FO_NODE: &str = "/proc/sys/net/ipv4/tcp_fastopen";
const TCP_ECN_NODE: &str = "/proc/sys/net/ipv4/tcp_ecn";
const MGLRU_NODE: &str = "/sys/kernel/mm/lru_gen/enabled";
const MGLRU_TTL_NODE: &str = "/sys/kernel/mm/lru_gen/min_ttl_ms";
const BORE_NODE: &str = "/proc/sys/kernel/sched_bore";
const BORE_SCALE_NODE: &str = "/proc/sys/kernel/sched_burst_penalty_scale";
const UCLAMP_FLOOR_NODE: &str = "/proc/sys/kernel/sched_uclamp_floor";
const PELT_MULT_NODE: &str = "/proc/sys/kernel/sched_pelt_multiplier";
const WB_RECOMP_NODE: &str = "/sys/module/zram/parameters/wb_recomp_enabled";
const WB_RECOMP_AGE_NODE: &str = "/sys/module/zram/parameters/wb_recomp_min_age_s";
const ADIOS_OVERRIDE_NODE: &str = "/sys/module/elevator/parameters/adios_init_override";
const KSM_NODE: &str = "/sys/kernel/mm/ksm/run";
const SWAP_NODE: &str = "/proc/sys/vm/swappiness";
const DIRTY_NODE: &str = "/proc/sys/vm/dirty_ratio";
const VFS_NODE: &str = "/proc/sys/vm/vfs_cache_pressure";
const BAT_TEMP_NODE: &str = "/sys/class/power_supply/battery/temp";
const BAT_CURR_NODE: &str = "/sys/class/power_supply/battery/current_now";
const BAT_CAP_NODE: &str = "/sys/class/power_supply/battery/capacity";
const BAT_STAT_NODE: &str = "/sys/class/power_supply/battery/status";
const WL_BLOCK_NODE: &str = "/sys/class/misc/boeffla_wakelock_blocker/wakelock_blocker";
const WL_VER_NODE: &str = "/sys/class/misc/boeffla_wakelock_blocker/version";

const THERMAL_GUARD_MC: i64 = 75_000;

fn read_first_line(path: &str) -> Option<String> {
    let file = File::open(path).ok()?;
    let mut reader = BufReader::new(file);
    let mut line = String::new();
    let n = reader.read_line(&mut line).ok()?;
    if n == 0 {
        return None;
    }
    while line.ends_with('\n') || line.ends_with('\r') {
        line.pop();
    }
    Some(line)
}

fn read_str(path: &str) -> String {
    read_first_line(path).unwrap_or_default()
}

fn read_num(path: &str, default: i64) -> i64 {
    read_first_line(path)
        .and_then(|s| s.trim().parse::<i64>().ok())
        .unwrap_or(default)
}

fn read_bool(path: &str) -> i64 {
    match read_first_line(path).as_deref().map(str::trim) {
        Some("Y" | "y" | "1" | "true" | "TRUE") => 1,
        Some("N" | "n" | "0" | "false" | "FALSE") => 0,
        _ => -1,
    }
}

fn is_writable(path: &str) -> bool {
    let p = Path::new(path);
    if !p.exists() {
        return false;
    }
    fs::OpenOptions::new().write(true).open(p).is_ok()
}

fn write_val(path: &str, val: &str) -> bool {
    fs::write(path, format!("{val}\n")).is_ok()
}

fn json_esc(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        match c {
            '"' | '\\' => {}
            '\n' | '\r' | '\t' => out.push(' '),
            c if c.is_control() => {}
            c => out.push(c),
        }
    }
    out
}

fn sanitize_wl(s: &str) -> String {
    s.chars()
        .filter(|c| c.is_ascii_alphanumeric() || matches!(c, '_' | ';' | '.' | ':' | '-'))
        .collect()
}

fn sanitize_prof(s: &str) -> String {
    s.chars()
        .filter(|c| c.is_ascii_alphanumeric() || matches!(c, '_' | '-'))
        .take(24)
        .collect()
}

fn sanitize_digits(s: &str) -> String {
    if !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit()) {
        s.to_string()
    } else {
        String::new()
    }
}

fn parse_bracket_active(s: &str) -> String {
    if let Some(start) = s.find('[') {
        if let Some(end_rel) = s[start + 1..].find(']') {
            return s[start + 1..start + 1 + end_rel].to_string();
        }
    }
    String::new()
}

fn load_conf() -> BTreeMap<String, String> {
    let mut map = BTreeMap::new();
    let Ok(text) = fs::read_to_string(CONF_PATH) else {
        return map;
    };
    for raw in text.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let Some((k, v)) = line.split_once('=') else {
            continue;
        };
        let key = k.trim().to_string();
        let mut val = v.trim();
        if val.len() >= 2
            && ((val.starts_with('"') && val.ends_with('"'))
                || (val.starts_with('\'') && val.ends_with('\'')))
        {
            val = &val[1..val.len() - 1];
        }
        map.insert(key, val.to_string());
    }
    if let Some(legacy_uv) = map.get("UV").cloned().filter(|s| !s.is_empty()) {
        for k in ["UV_LIT", "UV_BIG", "UV_DSU", "UV_GPU"] {
            if map.get(k).map(|s| s.is_empty()).unwrap_or(true) {
                map.insert(k.to_string(), legacy_uv.clone());
            }
        }
    }
    map
}

fn conf_str(conf: &BTreeMap<String, String>, key: &str, default: &str) -> String {
    conf.get(key)
        .filter(|s| !s.is_empty())
        .map(String::as_str)
        .unwrap_or(default)
        .to_string()
}

fn conf_raw(conf: &BTreeMap<String, String>, key: &str) -> String {
    conf.get(key).cloned().unwrap_or_default()
}

fn conf_num(conf: &BTreeMap<String, String>, key: &str, default: i64) -> i64 {
    conf.get(key)
        .and_then(|s| s.trim().parse::<i64>().ok())
        .unwrap_or(default)
}

fn set_conf_key(key: &str, val: &str) -> bool {
    let _ = fs::create_dir_all(DATA_DIR);
    let rendered_val = if key == "WL_LIST" {
        format!("\"{val}\"")
    } else {
        val.to_string()
    };
    let prefix = format!("{key}=");
    let existing = fs::read_to_string(CONF_PATH).unwrap_or_default();
    let mut found = false;
    let mut lines: Vec<String> = existing
        .lines()
        .map(|l| {
            if l.starts_with(&prefix) {
                found = true;
                format!("{prefix}{rendered_val}")
            } else {
                l.to_string()
            }
        })
        .collect();
    if !found {
        lines.push(format!("{prefix}{rendered_val}"));
    }
    let mut out = lines.join("\n");
    out.push('\n');
    let tmp = format!("{CONF_PATH}.tmp");
    if fs::write(&tmp, out).is_ok() {
        fs::rename(&tmp, CONF_PATH).is_ok()
    } else {
        false
    }
}

fn read_thermal_zones() -> (i64, i64, i64) {
    let mut t_big = 0i64;
    let mut t_lit = 0i64;
    let mut t_g3d = 0i64;
    let Ok(entries) = fs::read_dir("/sys/class/thermal") else {
        return (0, 0, 0);
    };
    for entry in entries.flatten() {
        let name = entry.file_name();
        let Some(ns) = name.to_str() else { continue };
        if !ns.starts_with("thermal_zone") {
            continue;
        }
        let dir = entry.path();
        let ty = read_first_line(&dir.join("type").to_string_lossy()).unwrap_or_default();
        match ty.trim() {
            "BIG" => t_big = read_num(&dir.join("temp").to_string_lossy(), 0),
            "LITTLE" => t_lit = read_num(&dir.join("temp").to_string_lossy(), 0),
            "G3D" => t_g3d = read_num(&dir.join("temp").to_string_lossy(), 0),
            _ => {}
        }
    }
    (t_big, t_lit, t_g3d)
}

fn read_meminfo() -> (i64, i64) {
    let mut total = 0i64;
    let mut avail = 0i64;
    let Ok(file) = File::open("/proc/meminfo") else {
        return (0, 0);
    };
    for line in BufReader::new(file).lines().map_while(Result::ok) {
        if let Some(rest) = line.strip_prefix("MemTotal:") {
            total = rest
                .split_whitespace()
                .next()
                .and_then(|v| v.parse().ok())
                .unwrap_or(0);
        } else if let Some(rest) = line.strip_prefix("MemAvailable:") {
            avail = rest
                .split_whitespace()
                .next()
                .and_then(|v| v.parse().ok())
                .unwrap_or(0);
        }
        if total > 0 && avail > 0 {
            break;
        }
    }
    (total, avail)
}

fn read_dsu_freqs() -> String {
    let Ok(text) = fs::read_to_string(DSU_TIS_NODE) else {
        return String::new();
    };
    text.lines()
        .filter_map(|l| l.split_whitespace().next())
        .collect::<Vec<_>>()
        .join(" ")
}

fn read_deep_sleep(uptime_sec: i64) -> i64 {
    if uptime_sec <= 0 {
        return -1;
    }
    let Ok(file) = File::open("/proc/timer_list") else {
        return -1;
    };
    for line in BufReader::new(file).lines().map_while(Result::ok) {
        if let Some(rest) = line.strip_prefix("now at ") {
            if let Some(ns_str) = rest.split_whitespace().next() {
                if let Ok(ns) = ns_str.parse::<i64>() {
                    let mono_sec = ns / 1_000_000_000;
                    if mono_sec >= 0 && mono_sec <= uptime_sec {
                        return uptime_sec - mono_sec;
                    }
                }
            }
            break;
        }
    }
    -1
}

fn detect_net_iface() -> String {
    // Primary: ip route get handles Android per-network policy routing tables.
    if let Ok(out) = Command::new("ip").args(["route", "get", "1.1.1.1"]).output() {
        if out.status.success() {
            let s = String::from_utf8_lossy(&out.stdout);
            let mut it = s.split_whitespace();
            while let Some(tok) = it.next() {
                if tok == "dev" {
                    if let Some(dev) = it.next() {
                        return dev.to_string();
                    }
                }
            }
        }
    }
    // Fallback: /proc/net/route default gateway (zero fork).
    if let Ok(file) = File::open("/proc/net/route") {
        for line in BufReader::new(file).lines().skip(1).map_while(Result::ok) {
            let cols: Vec<&str> = line.split_whitespace().collect();
            if cols.len() >= 2 && cols[1] == "00000000" {
                return cols[0].to_string();
            }
        }
    }
    String::new()
}

fn iface_to_net_type(dev: &str) -> &'static str {
    if dev.starts_with("wlan") || dev.starts_with("swlan") {
        "wifi"
    } else if dev.starts_with("rmnet") || dev.starts_with("ccmni") || dev.starts_with("pdp") {
        "cell"
    } else {
        "unknown"
    }
}

fn find_blk_queue() -> Option<&'static str> {
    if Path::new("/sys/block/sda/queue").is_dir() {
        Some("/sys/block/sda/queue")
    } else if Path::new("/sys/block/mmcblk0/queue").is_dir() {
        Some("/sys/block/mmcblk0/queue")
    } else {
        None
    }
}

fn parse_proc_version_date(pv: &str) -> String {
    if !pv.contains("bizarrekernel") {
        return String::new();
    }
    let toks: Vec<&str> = pv.split_whitespace().collect();
    for i in 0..toks.len() {
        let m = match toks[i] {
            "Jan" => "01",
            "Feb" => "02",
            "Mar" => "03",
            "Apr" => "04",
            "May" => "05",
            "Jun" => "06",
            "Jul" => "07",
            "Aug" => "08",
            "Sep" => "09",
            "Oct" => "10",
            "Nov" => "11",
            "Dec" => "12",
            _ => continue,
        };
        if i + 4 < toks.len() {
            let y = toks[i + 4];
            if y.len() == 4 && y.starts_with("20") && y.bytes().all(|b| b.is_ascii_digit()) {
                if let Ok(day) = toks[i + 1].parse::<u32>() {
                    return format!("{y}-{m}-{day:02}");
                }
            }
        }
    }
    String::new()
}

fn cmd_status() -> ExitCode {
    let conf = load_conf();

    let mut kver = read_str("/proc/sys/kernel/osrelease");
    if kver.is_empty() {
        kver = "Bizarre Kernel".to_string();
    }

    let cpu_lit_max_cfg_raw = conf_raw(&conf, "CPU_LIT_MAX");
    let cpu_big_max_cfg_raw = conf_raw(&conf, "CPU_BIG_MAX");

    let cpu_lit_max = read_num(&format!("{CPU0}/scaling_max_freq"), 0);
    let cpu_lit_min = read_num(&format!("{CPU0}/scaling_min_freq"), 0);
    let cpu_lit_cur = read_num(&format!("{CPU0}/scaling_cur_freq"), 0);
    let cpu_lit_gov = read_str(&format!("{CPU0}/scaling_governor"));
    let cpu_lit_govs = read_str(&format!("{CPU0}/scaling_available_governors"));
    let cpu_lit_freqs = read_str(&format!("{CPU0}/scaling_available_frequencies"));

    let cpu_big_max = read_num(&format!("{CPU4}/scaling_max_freq"), 0);
    let cpu_big_min = read_num(&format!("{CPU4}/scaling_min_freq"), 0);
    let cpu_big_cur = read_num(&format!("{CPU4}/scaling_cur_freq"), 0);
    let cpu_big_gov = read_str(&format!("{CPU4}/scaling_governor"));
    let cpu_big_govs = read_str(&format!("{CPU4}/scaling_available_governors"));
    let cpu_big_freqs = read_str(&format!("{CPU4}/scaling_available_frequencies"));

    let cpu_lit_max_cfg = if cpu_lit_max_cfg_raw.is_empty() {
        cpu_lit_max.to_string()
    } else {
        cpu_lit_max_cfg_raw
    };
    let cpu_big_max_cfg = if cpu_big_max_cfg_raw.is_empty() {
        cpu_big_max.to_string()
    } else {
        cpu_big_max_cfg_raw
    };

    let gpu_max = read_num(GPU_MAX_NODE, 0);
    let gpu_min = read_num(GPU_MIN_NODE, 0);
    let gpu_cur = read_num(GPU_CUR_NODE, 0);
    let gpu_gov_cur = read_str(GPU_GOV_NODE);
    let gpu_freqs = read_str(GPU_TABLE_NODE);

    let dsu_cur = read_num(DSU_CUR_NODE, 0);
    let dsu_live = read_bool(&format!("{PARAM_DIR}/dsu_oc"));
    let mut dsu_max = read_num(DSU_MAX_NODE, 0);
    if dsu_max == 0 {
        dsu_max = if dsu_live == 1 { 1_898_000 } else { 1_196_000 };
    }
    let dsu_freqs = read_dsu_freqs();

    let oc_live = read_bool(&format!("{PARAM_DIR}/oc"));
    let gpu_live = read_bool(&format!("{PARAM_DIR}/gpu_oc"));
    let thermal_live = read_bool(&format!("{PARAM_DIR}/thermal_oc"));

    let sup_oc = i64::from(is_writable(&format!("{PARAM_DIR}/oc")));
    let sup_gpu = i64::from(is_writable(&format!("{PARAM_DIR}/gpu_oc")));
    let sup_dsu = i64::from(is_writable(&format!("{PARAM_DIR}/dsu_oc")));
    let sup_thermal = i64::from(is_writable(&format!("{PARAM_DIR}/thermal_oc")));

    let uv_lit_cur = read_num("/sys/kernel/percent_margin/cpucl0_margin_percent", 0);
    let uv_big_cur = read_num("/sys/kernel/percent_margin/cpucl1_margin_percent", 0);
    let uv_dsu_cur = read_num("/sys/kernel/percent_margin/dsu_margin_percent", 0);
    let uv_gpu_cur = read_num("/sys/kernel/percent_margin/g3d_margin_percent", 0);

    let (t_big, t_lit, t_g3d) = read_thermal_zones();

    let bat_cap = read_num(BAT_CAP_NODE, 0);
    let bat_temp = read_num(BAT_TEMP_NODE, 0);
    let bat_curr = read_num(BAT_CURR_NODE, 0);
    let bat_stat = read_str(BAT_STAT_NODE);

    let (ram_total, ram_avail) = read_meminfo();

    let zram_total = read_num("/sys/block/zram0/disksize", 0);
    let (mut zram_used, mut zram_compr, mut zram_mem, mut zram_same, mut zram_recomp) =
        (0i64, 0i64, 0i64, 0i64, 0i64);
    if let Some(mm) = read_first_line("/sys/block/zram0/mm_stat") {
        let cols: Vec<&str> = mm.split_whitespace().collect();
        zram_used = cols.first().and_then(|v| v.parse().ok()).unwrap_or(0);
        zram_compr = cols.get(1).and_then(|v| v.parse().ok()).unwrap_or(0);
        zram_mem = cols.get(2).and_then(|v| v.parse().ok()).unwrap_or(0);
        zram_same = cols.get(5).and_then(|v| v.parse().ok()).unwrap_or(0);
        zram_recomp = cols.get(9).and_then(|v| v.parse().ok()).unwrap_or(0);
    }
    let zram_algo = read_first_line("/sys/block/zram0/comp_algorithm")
        .map(|s| parse_bracket_active(&s))
        .unwrap_or_default();
    let zram_recomp_algo = read_first_line("/sys/block/zram0/recomp_algorithm")
        .map(|s| parse_bracket_active(&s))
        .unwrap_or_default();
    let zram_auto_recomp = read_num("/sys/block/zram0/auto_recomp", 0);
    let zram_size = conf_raw(&conf, "ZRAM_SIZE");

    let uptime_sec = read_first_line("/proc/uptime")
        .and_then(|s| s.split_whitespace().next()?.split('.').next()?.parse::<i64>().ok())
        .unwrap_or(0);
    let deep_sleep_sec = read_deep_sleep(uptime_sec);

    let loadavg = read_first_line("/proc/loadavg")
        .map(|s| s.split_whitespace().take(3).collect::<Vec<_>>().join(" "))
        .unwrap_or_default();

    let (mut cpu_stat_total, mut cpu_stat_idle) = (0i64, 0i64);
    if let Some(st) = read_first_line("/proc/stat") {
        let cols: Vec<&str> = st.split_whitespace().collect();
        if cols.first() == Some(&"cpu") && cols.len() >= 9 {
            let nums: Vec<i64> = cols[1..9].iter().map(|v| v.parse().unwrap_or(0)).collect();
            cpu_stat_total = nums.iter().sum();
            cpu_stat_idle = nums[3] + nums[4];
        }
    }

    let net_type = iface_to_net_type(&detect_net_iface());
    let tcp_cur = read_str(TCP_CC_NODE);
    let tcp_avail = read_str(TCP_AVAIL_NODE);
    let qdisc_cur = read_str(QDISC_NODE);
    let qdisc_avail = "fq cake fq_codel codel sfq prio pfifo_fast";
    let tcp_cc_def = conf_raw(&conf, "TCP_CC");
    let qdisc_def = conf_raw(&conf, "QDISC");
    let wifi_tcp = conf_str(&conf, "WIFI_TCP", &tcp_cc_def);
    let wifi_qdisc = conf_str(&conf, "WIFI_QDISC", &qdisc_def);
    let cell_tcp = conf_str(&conf, "CELL_TCP", &tcp_cc_def);
    let cell_qdisc = conf_str(&conf, "CELL_QDISC", &qdisc_def);
    let tcp_fo_cur = read_num(TCP_FO_NODE, -1);
    let tcp_ecn_cur = read_num(TCP_ECN_NODE, -1);

    let mglru_cur = match read_first_line(MGLRU_NODE).as_deref().map(str::trim) {
        None => -1,
        Some("0" | "0x0000" | "0x0" | "n" | "N") => 0,
        Some(_) => 1,
    };
    let mglru_min_ttl_cur = read_num(MGLRU_TTL_NODE, -1);
    let bore_cur = read_num(BORE_NODE, -1);
    let bore_scale_cur = read_num(BORE_SCALE_NODE, -1);
    let uclamp_floor_cur = read_num(UCLAMP_FLOOR_NODE, -1);
    let pelt_mult_cur = read_num(PELT_MULT_NODE, -1);
    let wb_recomp_cur = match read_first_line(WB_RECOMP_NODE).as_deref().map(str::trim) {
        Some("Y" | "y" | "1") => 1,
        Some("N" | "n" | "0") => 0,
        _ => -1,
    };
    let wb_recomp_age_cur = read_num(WB_RECOMP_AGE_NODE, -1);
    let adios_override_cur = match read_first_line(ADIOS_OVERRIDE_NODE).as_deref().map(str::trim) {
        Some("Y" | "y" | "1") => 1,
        Some("N" | "n" | "0") => 0,
        _ => -1,
    };
    let ksm_cur = read_num(KSM_NODE, -1);
    let swappiness = read_num(SWAP_NODE, -1);
    let dirty_ratio = read_num(DIRTY_NODE, -1);
    let vfs_pressure = read_num(VFS_NODE, -1);

    let mut ra_cur = 0i64;
    let mut io_wb_cur = -1i64;
    let mut adios_rp_cur = -1i64;
    let mut io_cur = String::new();
    let mut io_avail = String::new();
    if let Some(qdir) = find_blk_queue() {
        ra_cur = read_num(&format!("{qdir}/read_ahead_kb"), 0);
        io_wb_cur = read_num(&format!("{qdir}/iosched/wb_triggered"), -1);
        adios_rp_cur = read_num(&format!("{qdir}/iosched/read_priority"), -1);
        if let Some(ios) = read_first_line(&format!("{qdir}/scheduler")) {
            io_cur = parse_bracket_active(&ios);
            io_avail = ios
                .chars()
                .filter(|c| !matches!(c, '[' | ']' | '"' | '\\'))
                .collect();
        }
    }

    let rolled_back = i64::from(Path::new(ROLLED_BACK).is_file());
    let wl_list = sanitize_wl(&conf_str(&conf, "WL_LIST", "wlan_rx_wake;NETLINK"));
    let wl_live = sanitize_wl(&read_str(WL_BLOCK_NODE));
    let wl_ver = read_str(WL_VER_NODE);

    let file_tag = read_str(OTA_TAG_FILE);
    let pv_tag = parse_proc_version_date(&read_str("/proc/version"));
    let ota_tag = match (file_tag.is_empty(), pv_tag.is_empty()) {
        (true, _) => pv_tag,
        (_, true) => file_tag,
        _ => {
            let fn8: String = file_tag.chars().filter(|c| c.is_ascii_digit()).take(8).collect();
            let pn8: String = pv_tag.chars().filter(|c| c.is_ascii_digit()).take(8).collect();
            if pn8.len() == 8 && fn8.len() == 8 && pn8 > fn8 {
                pv_tag
            } else {
                file_tag
            }
        }
    };

    let mut cores = String::with_capacity(256);
    for i in 0..8 {
        let on = if i == 0 {
            1
        } else {
            read_num(&format!("/sys/devices/system/cpu/cpu{i}/online"), 1)
        };
        let cmax = if i <= 3 { cpu_lit_max } else { cpu_big_max };
        let cfreq = if on == 1 {
            let f = read_num(
                &format!("/sys/devices/system/cpu/cpu{i}/cpufreq/scaling_cur_freq"),
                0,
            );
            if f > 0 {
                f
            } else if i <= 3 {
                cpu_lit_cur
            } else {
                cpu_big_cur
            }
        } else {
            0
        };
        if i > 0 {
            cores.push(',');
        }
        cores.push_str(&format!(
            "{{\"id\":{i},\"on\":{on},\"freq\":{cfreq},\"max\":{cmax}}}"
        ));
    }

    let mut prof_names: Vec<String> = Vec::new();
    if let Ok(entries) = fs::read_dir(PROF_DIR) {
        for entry in entries.flatten() {
            let path = entry.path();
            if path.is_file() && path.extension().and_then(|e| e.to_str()) == Some("env") {
                if let Some(stem) = path.file_stem().and_then(|s| s.to_str()) {
                    let clean = sanitize_prof(stem);
                    if !clean.is_empty() {
                        prof_names.push(clean);
                    }
                }
            }
        }
    }
    prof_names.sort();
    let custom_profiles = prof_names
        .iter()
        .map(|n| format!("\"{}\"", json_esc(n)))
        .collect::<Vec<_>>()
        .join(",");

    let oc = conf_num(&conf, "OC", 0);
    let gpu_oc = conf_num(&conf, "GPU_OC", 0);
    let dsu_oc = conf_num(&conf, "DSU_OC", 0);
    let thermal_oc = conf_num(&conf, "THERMAL_OC", 0);
    let gpu_gov = conf_str(&conf, "GPU_GOV", "Interactive");
    let uv_lit = conf_num(&conf, "UV_LIT", 0);
    let uv_big = conf_num(&conf, "UV_BIG", 0);
    let uv_dsu = conf_num(&conf, "UV_DSU", 0);
    let uv_gpu = conf_num(&conf, "UV_GPU", 0);
    let fast_charge = conf_num(&conf, "FAST_CHARGE", 0);
    let wl_block = conf_num(&conf, "WL_BLOCK", 0);
    let ota_variant = conf_str(&conf, "OTA_VARIANT", "ksu-susfs");
    let ota_enabled = conf_num(&conf, "OTA_ENABLED", 1);
    let boot_save = conf_num(&conf, "BOOT_SAVE", 1);
    let bootloop_guard = conf_num(&conf, "BOOTLOOP_GUARD", 1);
    let liquid_glass = conf_num(&conf, "LIQUID_GLASS", 0);
    let mglru_min_ttl = conf_num(&conf, "MGLRU_MIN_TTL", 1000);
    let bore_enabled = conf_num(&conf, "BORE_ENABLED", 1);
    let bore_scale = conf_num(&conf, "BORE_SCALE", 1280);
    let uclamp_floor = conf_num(&conf, "UCLAMP_FLOOR", 1);
    let pelt_mult = conf_num(&conf, "PELT_MULT", 2);
    let smooth_tune = conf_num(&conf, "SMOOTH_TUNE", 1);
    let wb_recomp_enabled = conf_num(&conf, "WB_RECOMP_ENABLED", 1);
    let wb_recomp_age = conf_num(&conf, "WB_RECOMP_AGE", 1800);
    let adios_read_prio = conf_num(&conf, "ADIOS_READ_PRIO", 8);
    let adios_init_override = conf_num(&conf, "ADIOS_INIT_OVERRIDE", 1);

    println!(
        "{{\"kernel\":\"{}\",\"rolled_back\":{},\"uptime_sec\":{},\"deep_sleep_sec\":{},\"cpu_stat_total\":{},\"cpu_stat_idle\":{},\"loadavg\":\"{}\",\"ram_total_kb\":{},\"ram_avail_kb\":{},\"zram_total_b\":{},\"zram_used_b\":{},\"zram_compr_b\":{},\"zram_mem_b\":{},\"zram_same_p\":{},\"zram_recomp_p\":{},\"zram_algo\":\"{}\",\"zram_recomp_algo\":\"{}\",\"zram_auto_recomp\":{},\"ZRAM_SIZE\":\"{}\",\"cpu_lit_max\":{},\"cpu_lit_max_cfg\":\"{}\",\"cpu_lit_min\":{},\"cpu_lit_cur\":{},\"cpu_lit_gov\":\"{}\",\"cpu_lit_govs\":\"{}\",\"cpu_lit_freqs\":\"{}\",\"cpu_big_max\":{},\"cpu_big_max_cfg\":\"{}\",\"cpu_big_min\":{},\"cpu_big_cur\":{},\"cpu_big_gov\":\"{}\",\"cpu_big_govs\":\"{}\",\"cpu_big_freqs\":\"{}\",\"cores\":[{}],\"gpu_max\":{},\"gpu_min\":{},\"gpu_cur\":{},\"gpu_gov_cur\":\"{}\",\"gpu_freqs\":\"{}\",\"dsu_max\":{},\"dsu_cur\":{},\"dsu_freqs\":\"{}\",\"t_big\":{},\"t_lit\":{},\"t_g3d\":{},\"bat_cap\":{},\"bat_temp\":{},\"bat_curr\":{},\"bat_stat\":\"{}\",\"oc_live\":{},\"gpu_live\":{},\"dsu_live\":{},\"thermal_live\":{},\"sup_oc\":{},\"sup_gpu\":{},\"sup_dsu\":{},\"sup_thermal\":{},\"uv_lit_cur\":{},\"uv_big_cur\":{},\"uv_dsu_cur\":{},\"uv_gpu_cur\":{},\"net_type\":\"{}\",\"tcp_cur\":\"{}\",\"tcp_avail\":\"{}\",\"qdisc_cur\":\"{}\",\"qdisc_avail\":\"{}\",\"wifi_tcp\":\"{}\",\"wifi_qdisc\":\"{}\",\"cell_tcp\":\"{}\",\"cell_qdisc\":\"{}\",\"tcp_fo_cur\":{},\"tcp_ecn_cur\":{},\"mglru_cur\":{},\"mglru_min_ttl_cur\":{},\"bore_cur\":{},\"bore_scale_cur\":{},\"uclamp_floor_cur\":{},\"pelt_mult_cur\":{},\"wb_recomp_cur\":{},\"wb_recomp_age_cur\":{},\"io_wb_cur\":{},\"adios_rp_cur\":{},\"adios_override_cur\":{},\"ksm_cur\":{},\"swappiness\":{},\"dirty_ratio\":{},\"vfs_pressure\":{},\"io_cur\":\"{}\",\"io_avail\":\"{}\",\"ra_cur\":{},\"wl_live\":\"{}\",\"wl_ver\":\"{}\",\"wl_top\":[],\"custom_profiles\":[{}],\"OC\":{},\"GPU_OC\":{},\"DSU_OC\":{},\"THERMAL_OC\":{},\"GPU_GOV\":\"{}\",\"UV_LIT\":{},\"UV_BIG\":{},\"UV_DSU\":{},\"UV_GPU\":{},\"FAST_CHARGE\":{},\"WL_BLOCK\":{},\"WL_LIST\":\"{}\",\"OTA_VARIANT\":\"{}\",\"OTA_ENABLED\":{},\"OTA_TAG\":\"{}\",\"BOOT_SAVE\":{},\"BOOTLOOP_GUARD\":{},\"LIQUID_GLASS\":{},\"MGLRU_MIN_TTL\":{},\"BORE_ENABLED\":{},\"BORE_SCALE\":{},\"UCLAMP_FLOOR\":{},\"PELT_MULT\":{},\"SMOOTH_TUNE\":{},\"WB_RECOMP_ENABLED\":{},\"WB_RECOMP_AGE\":{},\"ADIOS_READ_PRIO\":{},\"ADIOS_INIT_OVERRIDE\":{}}}",
        json_esc(&kver),
        rolled_back,
        uptime_sec,
        deep_sleep_sec,
        cpu_stat_total,
        cpu_stat_idle,
        json_esc(&loadavg),
        ram_total,
        ram_avail,
        zram_total,
        zram_used,
        zram_compr,
        zram_mem,
        zram_same,
        zram_recomp,
        json_esc(&zram_algo),
        json_esc(&zram_recomp_algo),
        zram_auto_recomp,
        json_esc(&zram_size),
        cpu_lit_max,
        json_esc(&cpu_lit_max_cfg),
        cpu_lit_min,
        cpu_lit_cur,
        json_esc(&cpu_lit_gov),
        json_esc(&cpu_lit_govs),
        json_esc(&cpu_lit_freqs),
        cpu_big_max,
        json_esc(&cpu_big_max_cfg),
        cpu_big_min,
        cpu_big_cur,
        json_esc(&cpu_big_gov),
        json_esc(&cpu_big_govs),
        json_esc(&cpu_big_freqs),
        cores,
        gpu_max,
        gpu_min,
        gpu_cur,
        json_esc(&gpu_gov_cur),
        json_esc(&gpu_freqs),
        dsu_max,
        dsu_cur,
        json_esc(&dsu_freqs),
        t_big,
        t_lit,
        t_g3d,
        bat_cap,
        bat_temp,
        bat_curr,
        json_esc(&bat_stat),
        oc_live,
        gpu_live,
        dsu_live,
        thermal_live,
        sup_oc,
        sup_gpu,
        sup_dsu,
        sup_thermal,
        uv_lit_cur,
        uv_big_cur,
        uv_dsu_cur,
        uv_gpu_cur,
        net_type,
        json_esc(&tcp_cur),
        json_esc(&tcp_avail),
        json_esc(&qdisc_cur),
        qdisc_avail,
        json_esc(&wifi_tcp),
        json_esc(&wifi_qdisc),
        json_esc(&cell_tcp),
        json_esc(&cell_qdisc),
        tcp_fo_cur,
        tcp_ecn_cur,
        mglru_cur,
        mglru_min_ttl_cur,
        bore_cur,
        bore_scale_cur,
        uclamp_floor_cur,
        pelt_mult_cur,
        wb_recomp_cur,
        wb_recomp_age_cur,
        io_wb_cur,
        adios_rp_cur,
        adios_override_cur,
        ksm_cur,
        swappiness,
        dirty_ratio,
        vfs_pressure,
        json_esc(&io_cur),
        json_esc(&io_avail),
        ra_cur,
        json_esc(&wl_live),
        json_esc(&wl_ver),
        custom_profiles,
        oc,
        gpu_oc,
        dsu_oc,
        thermal_oc,
        json_esc(&gpu_gov),
        uv_lit,
        uv_big,
        uv_dsu,
        uv_gpu,
        fast_charge,
        wl_block,
        json_esc(&wl_list),
        json_esc(&ota_variant),
        ota_enabled,
        json_esc(&ota_tag),
        boot_save,
        bootloop_guard,
        liquid_glass,
        mglru_min_ttl,
        bore_enabled,
        bore_scale,
        uclamp_floor,
        pelt_mult,
        smooth_tune,
        wb_recomp_enabled,
        wb_recomp_age,
        adios_read_prio,
        adios_init_override,
    );
    ExitCode::SUCCESS
}

fn cmd_core_set(args: &[String]) -> ExitCode {
    let cid = args.first().map(String::as_str).unwrap_or("");
    let val = if args.get(1).map(String::as_str) == Some("1") {
        "1"
    } else {
        "0"
    };
    if !matches!(cid, "1" | "2" | "3" | "4" | "5" | "6" | "7") {
        eprintln!("Invalid core: {cid}");
        return ExitCode::from(1);
    }
    let _ = write_val(&format!("/sys/devices/system/cpu/cpu{cid}/online"), val);
    ExitCode::SUCCESS
}

fn cmd_cores_preset(args: &[String]) -> ExitCode {
    let preset = args.first().map(String::as_str).unwrap_or("");
    let mask: [(&str, &str); 7] = match preset {
        "all" => [
            ("1", "1"),
            ("2", "1"),
            ("3", "1"),
            ("4", "1"),
            ("5", "1"),
            ("6", "1"),
            ("7", "1"),
        ],
        "little" => [
            ("1", "1"),
            ("2", "1"),
            ("3", "1"),
            ("4", "0"),
            ("5", "0"),
            ("6", "0"),
            ("7", "0"),
        ],
        "halfbig" => [
            ("1", "1"),
            ("2", "1"),
            ("3", "1"),
            ("4", "1"),
            ("5", "1"),
            ("6", "0"),
            ("7", "0"),
        ],
        _ => {
            eprintln!("Invalid preset: {preset}");
            return ExitCode::from(1);
        }
    };
    for (id, val) in mask {
        let _ = write_val(&format!("/sys/devices/system/cpu/cpu{id}/online"), val);
    }
    ExitCode::SUCCESS
}

fn cmd_set_cluster_max(args: &[String]) -> ExitCode {
    let pol = args.first().map(String::as_str).unwrap_or("");
    let freq = args.get(1).map(|s| sanitize_digits(s)).unwrap_or_default();
    let mode = args.get(2).map(String::as_str).unwrap_or("persist");

    let (pdir, ckey) = match pol {
        "0" => (CPU0, "CPU_LIT_MAX"),
        "4" => (CPU4, "CPU_BIG_MAX"),
        _ => {
            eprintln!("Invalid cluster: {pol}");
            return ExitCode::from(1);
        }
    };

    if freq.is_empty() || freq == "0" {
        if mode != "test" {
            let _ = set_conf_key(ckey, "");
        }
        let conf = load_conf();
        let oc = if conf_num(&conf, "OC", 0) == 1 { "1" } else { "0" };
        let _ = write_val(&format!("{PARAM_DIR}/oc"), oc);
        return ExitCode::SUCCESS;
    }

    let avail = read_str(&format!("{pdir}/scaling_available_frequencies"));
    if !avail.split_whitespace().any(|t| t == freq) {
        eprintln!("Invalid freq: {freq}");
        return ExitCode::from(1);
    }
    if mode != "test" {
        let _ = set_conf_key(ckey, &freq);
    }
    let _ = write_val(&format!("{pdir}/scaling_max_freq"), &freq);
    ExitCode::SUCCESS
}

fn cmd_set_domain_max(args: &[String]) -> ExitCode {
    let dom = args.first().map(String::as_str).unwrap_or("");
    let freq = args.get(1).map(|s| sanitize_digits(s)).unwrap_or_default();
    let mode = args.get(2).map(String::as_str).unwrap_or("persist");

    if freq.is_empty() {
        eprintln!("Invalid freq");
        return ExitCode::from(1);
    }

    match dom {
        "gpu" => {
            let avail = read_str(GPU_TABLE_NODE);
            if !avail.split_whitespace().any(|t| t == freq) {
                eprintln!("Invalid GPU freq: {freq}");
                return ExitCode::from(1);
            }
            if mode != "test" {
                let _ = set_conf_key("GPU_MAX", &freq);
            }
            let _ = write_val(GPU_MAX_NODE, &freq);
            ExitCode::SUCCESS
        }
        "dsu" => {
            let avail = format!("{} 1196000 1898000", read_dsu_freqs());
            if !avail.split_whitespace().any(|t| t == freq) {
                eprintln!("Invalid DSU freq: {freq}");
                return ExitCode::from(1);
            }
            if mode != "test" {
                let _ = set_conf_key("DSU_MAX", &freq);
            }
            let _ = write_val(DSU_MAX_NODE, &freq);
            ExitCode::SUCCESS
        }
        _ => {
            eprintln!("Invalid domain: {dom}");
            ExitCode::from(1)
        }
    }
}

fn enforce_cpu_max_once() {
    let (t_big, _, _) = read_thermal_zones();
    if t_big >= THERMAL_GUARD_MC {
        return;
    }
    let conf = load_conf();
    let lit = sanitize_digits(&conf_raw(&conf, "CPU_LIT_MAX"));
    let big = sanitize_digits(&conf_raw(&conf, "CPU_BIG_MAX"));

    if !lit.is_empty() && lit != "0" {
        let p = format!("{CPU0}/scaling_max_freq");
        if is_writable(&p) && read_str(&p).trim() != lit {
            let _ = write_val(&p, &lit);
        }
    }
    if !big.is_empty() && big != "0" {
        let p = format!("{CPU4}/scaling_max_freq");
        if is_writable(&p) && read_str(&p).trim() != big {
            let _ = write_val(&p, &big);
        }
    }
}

fn cmd_daemon(args: &[String]) -> ExitCode {
    let apply_sh = args
        .first()
        .cloned()
        .unwrap_or_else(|| "/data/adb/modules/bizarre_companion/apply.sh".to_string());
    let mut last_net = String::new();
    loop {
        let cur_net = detect_net_iface();
        if !cur_net.is_empty() && cur_net != last_net {
            if Path::new(&apply_sh).is_file() {
                let _ = Command::new("/system/bin/sh")
                    .args([&apply_sh, "net_sync"])
                    .status();
            }
            last_net = cur_net;
        }
        enforce_cpu_max_once();
        thread::sleep(Duration::from_secs(15));
    }
}

fn main() -> ExitCode {
    let args: Vec<String> = env::args().skip(1).collect();
    let cmd = args.first().map(String::as_str).unwrap_or("status");
    let rest = if args.len() > 1 { &args[1..] } else { &[] };
    match cmd {
        "status" => cmd_status(),
        "core_set" => cmd_core_set(rest),
        "cores_preset" => cmd_cores_preset(rest),
        "set_cluster_max" => cmd_set_cluster_max(rest),
        "set_domain_max" => cmd_set_domain_max(rest),
        "enforce_cpu_max" => {
            enforce_cpu_max_once();
            ExitCode::SUCCESS
        }
        "daemon" => cmd_daemon(rest),
        _ => ExitCode::from(2),
    }
}
