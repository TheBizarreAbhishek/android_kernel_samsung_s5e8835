![Bizarre Kernel Banner](assets/bizarre_kernel_banner.jpg)

# Bizarre Kernel — Custom Kernel for Samsung Exynos 1380 (`s5e8835`)

[![Build Status](https://img.shields.io/github/actions/workflow/status/TheBizarreAbhishek/android_kernel_samsung_s5e8835/build-kernels.yml?branch=android13-5.15&style=for-the-badge&logo=github)](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/actions)
[![Kernel](https://img.shields.io/badge/Linux-5.15.227%20GKI-2563eb?style=for-the-badge&logo=linux&logoColor=white)](https://android.googlesource.com/kernel/common/)
[![Architecture](https://img.shields.io/badge/Arch-ARM64-ea580c?style=for-the-badge&logo=arm&logoColor=white)](https://developer.arm.com/)
[![Platform](https://img.shields.io/badge/One%20UI-6--9%20(Android%2014--17)-16a34a?style=for-the-badge&logo=android&logoColor=white)](https://source.android.com/)
[![SoC](https://img.shields.io/badge/SoC-Exynos%201380%20(s5e8835)-6d28d9?style=for-the-badge)](https://semiconductor.samsung.com/processor/mobile-processor/exynos-1380/)

**Bizarre Kernel** is a high-performance, KABI-safe **Samsung custom kernel** engineered for **Exynos 1380 (`s5e8835`)** Galaxy smartphones and tablets running **One UI 6, 7, 8, and 9 (Android 14–17)**. It combines mainline Linux backports (**EEVDF**, **BORE 5.1.0**, **ADIOS 3.3.0 + Samsung UFS Write Booster**, **MGLRU**, **BBRv3**, **3-Stage ZRAM `LZ4KD → Zstd 1.5.2 → Compressed Writeback`**) with opt-in **CPU/GPU/DSU overclocking**, **undervolting**, **KernelSU / KernelSU-Next / BakaSU / SukiSU + SUSFS**, and **Kali NetHunter** support — while booting cleanly at stock voltages and frequencies for universal silicon stability.

---

## Verified Live Benchmarks (`SM-M356B` / Galaxy M35 5G)

All numbers below are measured live on hardware (not synthetic estimates):

| Subsystem | Bizarre Kernel | Stock Reference | Notes |
| :--- | :---: | :---: | :--- |
| **ZRAM Compression Ratio** | **`5.52×` raw (`5.24×` eff.)** | `~2.8×–3.2×` (`lzo-rle`) | `2.39 GB → 432.9 MB` (`455.8 MB` w/ overhead; **`~1.93 GB` RAM saved**) |
| **Stage-2 `zstd` Sweep** | **`1.62 s` (Little cores)** | N/A | `478,539` pages recompressed off-screen, zero Big-core heat spike |
| **Stage-3 UFS Writeback** | **`~3.83×` compressed (`0.27 s`)** | Uncompressed / stock | `143,800` objects (`~561.7 MB`) stored in **`146.8 MB`** on UFS |
| **UFS Write (`128 MiB` `dd`)** | **`380 MB/s` peak / `314 MB/s` avg** | `280 MB/s` avg (`ssg`) | `adios 3.3.0` + dynamic Samsung `blk_sec_wb` (`4×` faster than ADIOS w/o WB) |
| **UFS Read (`128 MiB` `dd`)** | **`327 MB/s`** | `301 MB/s` (`ssg`) | `adios_init_override=1` defaults to `adios` at boot |

---

## Supported Devices (`Exynos 1380` / `s5e8835`)

Built as a universal **Android 13-5.15 GKI** kernel targeting all Samsung `s5e8835` devices on **One UI 6–9 (Android 14–17)**, GSIs, and custom ROMs:

* **Samsung Galaxy M35 5G** (`SM-M356B` / `m35x`) — primary hardware-verified device
* **Samsung Galaxy A54 5G** (`SM-A546` / `a54x`)
* **Samsung Galaxy A35 5G** (`SM-A356` / `a35x`)
* **Samsung Galaxy F54 5G** (`SM-E546` / `m54x`)
* **Samsung Galaxy M54 5G** (`SM-M546` / `m54x`)
* **Samsung Galaxy Tab S9 FE / S9 FE+** (`SM-X510` / `SM-X610`)

> Always keep a backup of your current `boot.img` before flashing on a new firmware build or untested variant.

---

## Bizarre Kernel Companion (`v2.2.2`)

Flash **`Bizarre-Companion-v2.2.2.zip`** from [Releases](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases) in **KernelSU / KernelSU-Next / Magisk / APatch** and open its WebUI (also supported in MMRL). **Every core kernel feature and backport works without Companion** — the module adds live controls, telemetry, profiles, and OTA updates:

* **`Tune`:** Hero banner with directly tappable Profile Picker (`Stock`, `Smooth`, `Battery`, `Gaming`, `Benchmark MAX`, `Custom` + saved snapshots), live temp strip (`A55` / `A78` / `GPU` / `Bat`), `CPU` / `GPU` / `DSU` OC & `+5°C` thermal toggles, compact **`Governors`** sheet (7 CPU + 6 GPU governors), **Undervolt** (`0%` to `-5%` per rail), **Wakelock Blocker**, and **ZRAM** sheet (live `2–8 GB` slider when RAM Plus is OFF; automatic `base + RAM Plus` breakdown and safety lock when RAM Plus is ON so `LO_FLAGS_AUTOCLEAR` never breaks `backing_dev`).
* **`Advance`:** Two rounded-square collapsible **`Little` / `Big`** cluster dropdowns (`CPU 0–7` live hotplug & freq), collapsible **`Telemetry`** card (`CPU Load %`, `Deep Sleep %`, `Battery`, `RAM`, `ZRAM`, `Uptime`), and inline backport controls for **`Scheduler`** (`Smooth Tune`, `BORE`, `uclamp_floor`, `PELT`, `BORE Burst Scale`), **`Storage & I/O`** (`I/O Scheduler` + live `WB` badge, `ADIOS Read Priority`, `ADIOS Boot Default`, `Read-Ahead`), and **`Memory & ZRAM`** (`MGLRU`, `MGLRU Keep-Alive`, `Stage-3 Writeback`, `Writeback Cold Age`, `Swappiness`).
* **`Network`:** Separate **Wi-Fi (`wlan0`)** and **Cellular (`rmnet`)** profiles for `TCP Congestion Control` (`bbr3`, `cubic`, `reno`) and qdiscs (`fq`, `cake`, `fq_codel`, `codel`, `sfq`, `prio`, `pfifo_fast`), plus `TCP Fast Open` and `TCP ECN`.
* **`Settings`:** Silent **Kernel OTA** checked automatically on **every Companion launch** plus a **12-hour background KernelSU description badge** (SHA-256 verified, draft/prerelease safe, local `.zip` flashing), `Boot Save` / `Test Mode`, **`Bootloop Guard (45s)`**, optional **`Liquid Glass UI`**, plain-English **`(i)` info tags** across all tabs & profiles, swipe-down-to-dismiss sheets, **User Manual**, `USB Fast Charge (900 mA)`, and 2-tap `Reset to Stock`.

---

## Performance & Clocks at a Glance

Bizarre Kernel boots at **100% stock clocks, stock GPU DVFS, stock thermals, and stock `0%` voltages** by default for universal silicon stability and smooth 120Hz UI animations. Overclocking, `+5°C` thermal headroom, and undervolting are **opt-in** via **Bizarre Kernel Companion**, runtime sysfs toggles, or kernel boot parameter.

| Domain | Default (Stock) | Optional OC (`exynos_oc_tune`) | Benefit |
| :--- | :---: | :---: | :--- |
| **Big CPU (`Cortex-A78`)** | `2.40 GHz` (`2400 MHz`) | `2.70 GHz` (`2704 MHz`) | Universal boot stability; optional peak burst |
| **Little CPU (`Cortex-A55`)** | `2.00 GHz` (`2002 MHz`) | `2.21 GHz` (`2210 MHz`) | Stock efficiency; optional UI/background boost |
| **GPU (`Mali-G68 MP5`)** | `949 MHz` (Stock DVFS) | `1053 MHz` (`booster`) | Jitter-free stock UI animations; optional gaming OC |
| **DSU Interconnect** | `1196 MHz` (`1.20 GHz`) | `1898 MHz` (`1.90 GHz`) | Lower cache/cluster latency when OC enabled |
| **Thermal Limits** | `75°C` / `85°C` CPU (`88°C` GPU) | `80°C` / `90°C` CPU (`93°C` GPU) | Safe stock thermals; optional `+5°C` headroom |

---

## Key Features & Linux Backports

### <ins>CPU Scheduling, UI Smoothness & Gaming</ins>
* **EEVDF CPU Scheduler (Linux 6.6 Backport + 6.8 Fixes, KABI-Safe):** Replaces legacy CFS heuristics with Earliest Eligible Virtual Deadline First scheduling (`avg_vruntime`, `vlag`, augmented RB-tree deadline picking), including Linux 6.8 `place_entity()` lag overflow fixes while preserving full `vendor_dlkm` / `ems.ko` KABI compatibility.
* **BORE 5.1.0 Scheduler (KABI-Safe):** Burst-Oriented Response Enhancer layered on EEVDF using reserved `task_struct` space for snappy foreground, scrolling, and app-launch bursts, tunable live via `/proc/sys/kernel/sched_bore*`.
* **PELT 16 ms & Toggleable `sched_uclamp_floor`:** Defaults to `sched_pelt_multiplier=2` (`16 ms` half-life) for faster frequency ramp-up, paired with `sched_uclamp_floor=1` to lock a `10%` `top-app` `uclamp.min` floor even after Samsung PowerHAL resets it.
* **Sultan's CASS + Schedutil Runnable Boost:** Capacity Aware Superset Scheduler (`CONFIG_SCHED_CASS`) paired with Linux 6.5 `cpu_util_cfs_boost()` optimizes Little/Big cluster placement under multi-task contention.
* **Sultan's SBalance IRQ Balancer (KABI-Safe):** Automatically distributes hardware interrupts across Little cores (`0–3`) using an external `last_cpu` table to prevent `CPU0` bottlenecks and gaming micro-stutters.
* **Opt-In Overclocking & `+5°C` Thermal Headroom:** Unlock **Big `2.70 GHz`**, **Little `2.21 GHz`**, **DSU `1898 MHz`**, **GPU `1053 MHz`**, and `+5°C` thermal limits live via Companion or `/sys/module/exynos_oc_tune/parameters/`.
* **PC Emulation Ready (`NTSYNC` + `futex_waitv`):** Native `NTSYNC` driver plus backported **`futex_waitv` (`futex2`)** syscall from Linux 5.16 for Wine/Winlator emulation.

### <ins>Storage, I/O & Crypto</ins>
* **ADIOS 3.3.0 + Dynamic Samsung UFS Write Booster:** Backported **ADIOS 3.3.0** resolves Samsung's non-GPL `blk_sec_wb.ko` symbols (`find_module` + `kallsyms_lookup_name` + `__nocfi`) to trigger real **UFS SLC Write Booster** (`380 MB/s` peak / `314 MB/s` avg write, `327 MB/s` read vs `ssg` `280 MB/s` / `301 MB/s`). Defaults to **`adios`** at boot by redirecting only `init` (`pid 1`) `ssg` writes (`adios_init_override=1`), while manual switching to `ssg` always works.
* **ARM64 Crypto & Filesystem Acceleration:** Optimized `clear_page`, `memcmp`, `AES CE CCM`/`NEON`, Linux 6.12 4-way PMULL-interleaved `CRC32`/`CRC32C` + `crc32_be`, `512 KB` read-ahead, tuned `F2FS` latency, `NTFS3`, `exFAT`, and `SMB`/`CIFS`.
* **Optional Extra `.ko` Modules:** `BTRFS`, `SQUASHFS` (`xattr`, `zlib`, `lz4`, `zstd`), `CIFS`, `macvlan`, `USB_SERIAL` (`CH341`, `CP210X`, `FTDI`, `PL2303`), `joydev`, and `usbtv` packaged automatically via AnyKernel3.
* **Low-Latency Networking (`BBRv3` + `FQ` / `CAKE`):** Google BBRv3 congestion control with Fair Queuing and `SCH_CAKE` reduces ping spikes on Wi-Fi and 5G.

### <ins>3-Stage ZRAM & Memory Management</ins>
* **3-Stage ZRAM (`LZ4KD` → `Zstd 1.5.2` → Compressed Writeback):**
  1. **Stage 1 (`lz4kd`):** Fast primary compressor for active page faults.
  2. **Stage 2 (`zstd 1.5.2`, Linux 6.12):** One-shot screen-off recompression (`30 s` delay) scheduled on **Little cores via `system_power_efficient_wq`** (no Big-core heat spikes), delivering **`5.40×–5.52×`** live ratios.
  3. **Stage 3 (`ZRAM_WB_RECOMP`):** Moves cold `ZRAM_RECOMP` pages (`ac_time >= 30 min`, oldest `zram->list` LRU priority, Samsung PPR leak-fixed) compressed onto Samsung `RAM Plus` / `backing_dev` (**`~3.83×` smaller UFS writes**), with **zero overhead when `RAM Plus` is OFF**.
* **Samsung `smaps` NULL `g_zram` Panic Fix:** Guards all 6 Samsung `zram_writeback_oem_func` callbacks (`READ_ONCE`/`WRITE_ONCE` + `!zram` / `!zram->table` checks) so reading `/proc/<pid>/smaps` never panics when `backing_dev` is `none`.
* **MGLRU 6.6 + `min_ttl_ms=1000` + `zsmalloc` / Compaction Backports:** Multi-Gen LRU (keeping `LRU_GEN_STATS` off for GKI `pglist_data` KABI compatibility), Linux 6.6 cold-page fast path, Linux 6.8 `VM_SPECIAL` skip, `zsmalloc` `copy_page()` migration, and `fast_isolate_freepages()` tuning reduce reloads and allocation stalls.
* **Low-Overhead Defaults:** `SLAB_MERGE_DEFAULT` and `UBSAN` disabled; keeps stock `HZ=250` for full Exynos `vendor_dlkm` compatibility.

### <ins>Battery, Thermals & Efficiency</ins>
* **Lazy RCU (`CONFIG_RCU_LAZY`):** Batches non-urgent RCU callbacks on idle CPUs to cut background wakeups and standby drain.
* **Boeffla Wakelock Blocker (`v1.1.0`):** Blocks noisy kernel wakelocks (e.g. `wlan_rx_wake;NETLINK`) via sysfs, Companion, or FKM/EXKM.
* **USB Force Fast Charge (`900 mA`):** Optional sysfs toggle to boost PC/SDP USB charging from `500 mA` to `900 mA`.
* **Unthrottled Screen-On Charging & Faster Deep Sleep:** Strips Samsung diagnostic log spam, trims `s2idle` wakeup overhead, and cuts process freeze timeout to `1 s`.

### <ins>Root, Privacy & Kali NetHunter</ins>
* **Multi-Root Support:** Built-in variants for **KernelSU**, **KernelSU-Next**, **BakaSU**, and **SukiSU-Ultra / Nova**, each available with or without **SUSFS** stealth integration (plus `clean`, `permissive`, and experimental `apatch`).
* **Banking / UPI Friendly & Knox Bypass:** SUSFS hides root and mounts cleanly; disables restrictive `DEFEX`, `PROCA`, and `FIVE` checks; includes native **WireGuard VPN** and hotspot/tethering bypass.
* **Kali NetHunter Ready (Rooted Variants):** Built-in `mac80211` (with `wiphy_work` compat shim) plus auto-loaded `.ko` drivers for **RTL8812AU/8821AU/8814AU** (`88XXau.ko`), **AR9271** (`ath9k_htc.ko`), **RT2800/RT3070/RT5370/RT73/RT2500**, **RTL8187L**, **USB Bluetooth** (`btusb`, `btrtl`, `btintel`, `btbcm`), **USB HID / BadUSB**, **RNDIS/ECM/NCM**, **SDR**, and full chroot namespaces via zero-config `ak3-helper`.

---

## Release Variants

Pre-built AnyKernel3 flashable `.zip` packages are published on the [Releases](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases) page:

| Variant | Root Engine | SUSFS Stealth | Best Suited For |
| :--- | :---: | :---: | :--- |
| **`ksu-susfs`** | KernelSU | Yes | Daily use with root + banking/UPI hiding *(Recommended)* |
| **`ksunext-susfs`** | KernelSU-Next | Yes | KernelSU-Next users wanting full root hiding |
| **`bakasu-susfs`** | BakaSU | Yes | BakaSU users wanting full root hiding |
| **`sukisu-susfs`** | SukiSU-Ultra / Nova | Yes | SukiSU users wanting full root hiding |
| **`ksu`** | KernelSU | No | Standard KernelSU without SUSFS |
| **`ksunext`** | KernelSU-Next | No | Standard KernelSU-Next without SUSFS |
| **`bakasu`** | BakaSU | No | Standard BakaSU without SUSFS |
| **`sukisu`** | SukiSU-Ultra / Nova | No | Standard SukiSU without SUSFS |
| **`clean`** | None | No | Unrooted users wanting all kernel, I/O, and ZRAM upgrades |
| **`permissive`** | None | No | Testing GSIs or ROM ports requiring SELinux Permissive |
| **`apatch`** *(Experimental)* | APatch *(user-patched)* | No | Built without KSU (`UH`/`RKP`/`KDP`/`CFI_CLANG` disabled) for APatch testing |

> **Experimental APatch Note:** Flash `bizarrekernel-apatch-*.zip` first, then patch your own `boot.img` in **APatch Manager** with your private SuperKey. Never mix APatch with KernelSU variants on the same boot image.

---

## Installation

1. Download your preferred `.zip` variant from [Releases](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases).
2. Flash the `.zip` in **TWRP / OrangeFox Recovery** or via **Kernel Flasher / Franco Kernel Manager / Bizarre Kernel Companion**. *No `/data` wipe required.*
3. *(Optional)* Flash **`Bizarre-Companion-v2.2.2.zip`** in your root manager for live tuning, profiles, and silent OTA updates.
4. Reboot and enjoy.

---

## Optional Post-Boot Tuning (Root)

```sh
# Overclock toggles (0 = stock defaults, 1 = OC enabled)
echo 1 > /sys/module/exynos_oc_tune/parameters/oc          # Little 2.21 / Big 2.70 GHz
echo 1 > /sys/module/exynos_oc_tune/parameters/gpu_oc      # GPU 1053 MHz
echo 1 > /sys/module/exynos_oc_tune/parameters/dsu_oc      # DSU 1898 MHz
echo 1 > /sys/module/exynos_oc_tune/parameters/thermal_oc  # +5°C thermal headroom

# Safe -2% undervolt (test at stock clocks first)
for f in cpucl0 cpucl1 dsu g3d; do echo -2 > /sys/kernel/percent_margin/${f}_margin_percent; done

# Boeffla Wakelock Blocker (never block PowerManagerService, alarmtimer, KeyEvents, or usb)
echo "wlan_rx_wake;NETLINK" > /sys/class/misc/boeffla_wakelock_blocker/wakelock_blocker

# USB Force Fast Charge (900 mA on PC USB ports)
echo 1 > /sys/class/power_supply/battery/usb_fast_charge

# Scheduler, MGLRU, I/O & 3-Stage ZRAM sysctls (defaults already tuned)
echo 1 > /proc/sys/kernel/sched_bore
echo 1 > /proc/sys/kernel/sched_uclamp_floor
echo 2 > /proc/sys/kernel/sched_pelt_multiplier            # 2=16ms default, 1=32ms stock
echo 1000 > /sys/kernel/mm/lru_gen/min_ttl_ms
echo adios > /sys/block/sda/queue/scheduler
echo 1 > /sys/module/elevator/parameters/adios_init_override
echo 1 > /sys/module/zram/parameters/wb_recomp_enabled     # active only when RAM Plus / backing_dev is ON
echo 1800 > /sys/module/zram/parameters/wb_recomp_min_age_s
```

To boot directly at OC clocks + `booster` GPU governor, append `exynos_oc_tune.enable_oc=1` to kernel cmdline.

---

## FAQ

**Does Bizarre Kernel work without the Companion app?**
Yes. **ADIOS 3.3.0 + UFS Write Booster**, **3-Stage ZRAM (`lz4kd → zstd 1.5.2 → compressed writeback`)**, **BORE 5.1.0**, **PELT 16 ms**, **Top-App Uclamp Floor**, and **MGLRU (`min_ttl_ms=1000`)** are all enabled by default in the kernel.

**Does 3-Stage ZRAM work with Samsung RAM Plus ON and OFF?**
Yes. When **RAM Plus is ON**, Samsung attaches `backing_dev` and Stage-3 compressed writeback activates automatically (Companion locks the ZRAM slider so `LO_FLAGS_AUTOCLEAR` never destroys `backing_dev`). When **RAM Plus is OFF**, Stage-1+2 run purely in RAM with zero UFS wear and live `2–8 GB` resizing works in Companion.

**Does Stage-3 writeback cause lag while using the phone?**
No. `zram_comp_writeback()` only runs after the screen turns off (`30 s` delay) on Little cores and cancels immediately when the screen turns on (`panel unblanked`).

**Will flashing wipe my data?**
No. AnyKernel3 patches only the kernel image and optional `.ko` modules — `/data` is never touched.

**Which variant should I flash for banking and UPI apps?**
Choose any **`+susfs`** variant (`ksu-susfs` recommended) for root + stealth hiding, or **`clean`** if you don't need root.

---

## Build Specifications

* **Platform:** Samsung Exynos 1380 (`s5e8835`)
* **Kernel Base:** Linux Android Common Kernel `5.15.227` (GKI)
* **Architecture:** ARM64 (`arm64-v8a`)
* **Compiler:** Google Clang LLVM `r450784d` (ThinLTO + CFI)
* **Packaging:** AnyKernel3

---

## Credits

* **Linux Kernel & AOSP**
* **Samsung Open Source Release Center (OSRC)**
* **osm0sis** — AnyKernel3
* **tiann** — KernelSU | **rifsxd & Team** — KernelSU-Next | **BakaSU & SukiSU Teams**
* **simonpunk** — SUSFS
* **Sultan Alsawaf** — CASS & SBalance IRQ Balancer
* **firelzrd** — BORE Scheduler | **Linux MM / ZRAM / ADIOS Contributors**

---

<p align="center">
  <b>Crafted with ❤️ by <a href="https://github.com/TheBizarreAbhishek">Abhishek Babu (@TheBizarreAbhishek)</a></b>
</p>
