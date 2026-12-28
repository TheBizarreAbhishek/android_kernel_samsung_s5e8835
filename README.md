![Bizarre Kernel Banner](assets/bizarre_kernel_banner.jpg)

# Bizarre Kernel — Samsung Exynos 1380 (`s5e8835`)

[![Build Status](https://img.shields.io/github/actions/workflow/status/TheBizarreAbhishek/android_kernel_samsung_s5e8835/build-kernels.yml?branch=android13-5.15&style=for-the-badge&logo=github)](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/actions)
[![Kernel](https://img.shields.io/badge/Linux-5.15.227%20GKI-2563eb?style=for-the-badge&logo=linux&logoColor=white)](https://android.googlesource.com/kernel/common/)
[![Architecture](https://img.shields.io/badge/Arch-ARM64-ea580c?style=for-the-badge&logo=arm&logoColor=white)](https://developer.arm.com/)
[![Platform](https://img.shields.io/badge/One%20UI-9.x-16a34a?style=for-the-badge&logo=android&logoColor=white)](https://source.android.com/)
[![SoC](https://img.shields.io/badge/SoC-Exynos%201380%20(s5e8835)-6d28d9?style=for-the-badge)](https://semiconductor.samsung.com/processor/mobile-processor/exynos-1380/)

**Bizarre Kernel** is a high-performance, all-round custom kernel built for **all Samsung Exynos 1380 (`s5e8835`)** smartphones and tablets. Designed primarily for **speed, gaming performance, and smooth 120Hz responsiveness**, it pairs safe CPU/GPU overclocking with smart memory management and clean thermal headroom so your device stays fast without unnecessary heat or drain.

---

## Bizarre Kernel Companion (`v2.1.7`)

Flash the **`Bizarre-Companion-<DATE>.zip`** module from [Releases](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases) in **KernelSU / KernelSU-Next / Magisk** and open its WebUI (also supported in MMRL):

* **`Tune`:** Tappable Profile Picker (`Stock`, `Balanced UV`, `Gaming`, `Battery Saver`, `Benchmark MAX`, `Custom` + saved snapshots), live temp strip (`A55` / `A78` / `GPU` / `Bat`), `CPU` / `GPU` / `DSU` OC & `+5°C` thermal toggles, all **7 CPU** & **6 GPU** governor dropdowns, collapsible **Undervolt** sliders (`0%` to `-5%` per rail), collapsible **Wakelock Blocker**, **ZRAM** (`2–8 GB` live resize + `lz4kd → zstd` stats), **`Exynos 1380 Smooth`**, **`BORE Scheduler`**, **`MGLRU Keep-Alive`**, and **`Advanced Backports`** sheet (`ADIOS+WB`, `read_priority`, `ADIOS` boot default, `Read-Ahead`, `PELT` half-life, `BORE` burst scale, `uclamp_floor`, `Stage-3 ZRAM` writeback & cold age, `Swappiness`, `MGLRU`).
* **`Cores`:** Row-wise **8-core live hotplug list** (`CPU 0..7` live frequency & online/offline toggle), live `CPU Load %`, `Deep Sleep %`, `Battery`, `RAM`, `ZRAM`, and `Uptime & Load`.
* **`Network`:** Separate **Wi-Fi (`wlan0`)** and **Cellular (`rmnet`)** profiles for `TCP Congestion Control` (`bbr3`, `cubic`, `reno`) and all compiled packet schedulers (`fq`, `cake`, `fq_codel`, `codel`, `sfq`, `prio`, `pfifo_fast`), plus `TCP Fast Open` and `TCP ECN`.
* **`Settings`:** Silent background **Kernel OTA Checker** (with SHA-256 verification & local `.zip` flashing), `Boot Save` / `Test Mode`, **`Bootloop Protection (45s)`**, optional **`Liquid Glass UI`** theme, **User Manual**, `USB Fast Charge (900 mA)`, and 2-tap `Reset to Stock`.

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

## Key Features

### <ins>Performance, Tuning & Gaming</ins>
* **Stock Defaults for Universal Stability:** Boots at stock CPU/GPU/DSU frequencies, stock GPU DVFS governor/thresholds (for stutter-free 120Hz app animations), and `0%` voltage margin so every Exynos 1380 unit boots reliably without silicon-lottery crashes.
* **Opt-In Overclocking & `+5°C` Thermal Headroom:** Power users can opt into **Big `2.70 GHz`**, **Little `2.21 GHz`**, **DSU `1898 MHz`**, **GPU `1053 MHz`**, and `+5°C` thermal limits via `exynos_oc_tune.enable_oc=1` in kernel cmdline.
* **EEVDF CPU Scheduler (Linux 6.6 Backport + 6.8 Fixes, KABI-Safe):** Replaces legacy CFS heuristics with Earliest Eligible Virtual Deadline First scheduling (`avg_vruntime`, `vlag`, and augmented RB-tree deadline picking), including Linux 6.8 `place_entity()` lag overflow fixes and earlier-deadline preemption while preserving full `vendor_dlkm` / `ems.ko` KABI compatibility.
* **BORE 5.1.0 Scheduler (KABI-Safe):** Burst-Oriented Response Enhancer layered on EEVDF using reserved `task_struct` space for snappy foreground/UI burst responsiveness, with live runtime sysctl controls under `/proc/sys/kernel/sched_bore*`.
* **PELT 16ms & Toggleable `sched_uclamp_floor`:** Defaults to a `16ms` PELT half-life (`sched_pelt_multiplier=2`) for faster frequency ramp-up, paired with a toggleable `sched_uclamp_floor` sysctl (default `1`) that enforces a `10%` `top-app` `uclamp.min` floor even after PowerHAL resets it.
* **Sultan's CASS + Schedutil Runnable Boost:** Capacity Aware Superset Scheduler (`CONFIG_SCHED_CASS`) optimizes task placement across Little (`A55`) and Big (`A78`) clusters, paired with Linux 6.5 `cpu_util_cfs_boost()` for instant frequency ramp under multi-task contention.
* **Sultan's SBalance IRQ Balancer (KABI-Safe):** Automatically balances hardware interrupts across Little cores (`0–3`) using an external `last_cpu` table (preserving full stock vendor DLKM KABI compatibility), preventing `CPU0` bottlenecks and reducing gaming/UI micro-stutters.
* **ADIOS 3.3.0 I/O Scheduler + Dynamic Samsung UFS Write Booster:** Backported **ADIOS 3.3.0** (5.15 API + NULL `rq->elv.priv[0]` guard) dynamically binds to Samsung's `blk_sec_wb.ko` (`kallsyms_lookup_name` + `__nocfi` + module refcount) for full **UFS SLC Write Booster** speed (**`380 MB/s` peak / `314 MB/s` avg write, `327 MB/s` read** vs `ssg` `280 MB/s` / `301 MB/s` live on `SM-M356B`). Defaults to **`adios`** at boot by redirecting only `init` (`pid 1`) `ssg` writes (`adios_init_override=1`), while users/Companion/FKM can still switch back to `ssg` anytime. Paired with `512 KB` read-ahead, tuned `F2FS` latency, `NTFS3` + `exFAT` + `SMB`/`CIFS`, and optimized ARM64 routines (`clear_page`, `memcmp`, `AES CE CCM`/`NEON`, and Linux 6.12 4-way PMULL-interleaved `CRC32`/`CRC32C` + `crc32_be`).
* **PC Emulation Ready (`NTSYNC` + `futex_waitv`):** Native `NTSYNC` driver plus backported **`futex_waitv` (`futex2`)** syscall from Linux 5.16 for smoother Windows/Wine/Winlator emulation.
* **Low-Overhead Kernel Defaults:** `SLAB_MERGE_DEFAULT` and `UBSAN` disabled (KABI-safe; CFI abort handler remains in `kernel/cfi.c`; keeps stock `HZ=250` for Exynos `vendor_dlkm` compatibility).
* **Optional Extra `.ko` Modules:** `BTRFS`, `SQUASHFS` (`xattr`, `zlib`, `lz4`, `zstd`), `CIFS`, `macvlan`, `USB_SERIAL` (`CH341`, `CP210X`, `FTDI`, `PL2303`), `joydev`, and `usbtv` packaged automatically in AnyKernel3.
* **Low-Latency Networking (`BBRv3` + `FQ` / `CAKE`):** Google BBRv3 congestion control with Fair Queuing and `SCH_CAKE` qdisc support reduces ping spikes in online games and stabilizes Wi-Fi/5G speeds.

### <ins>Memory & Multitasking</ins>
* **3-Stage ZRAM (`LZ4KD` → `Zstd 1.5.2` → Compressed Writeback):** Defaults to **`lz4kd`** as the hot primary compressor for fast page faults, upgrades Zstd to **1.5.2 (Linux 6.12)** for cold background recompression (`4.11×–4.46×` compression ratio measured live on `SM-M356B`), and supports **Stage-3 compressed writeback** of cold `ZRAM_RECOMP` pages (`ac_time >= 30 min`, Samsung PPR-safe, zero LRU leaks) directly into `RAM Plus` / `backing_dev` via `ZRAM_WB_RECOMP` tracking — with `ZRAM_MEMORY_TRACKING` enabled and **zero overhead when `RAM Plus` is off**.
* **Fewer App Reloads (`MGLRU` 6.6 + `min_ttl_ms=1000` + `KSM`):** Multi-Gen LRU memory management with Linux 6.6 cold-page fast path, Linux 6.8 `VM_SPECIAL` VMA skip, and a `1000 ms` default `min_ttl_ms` working-set protection keeps more apps alive with less scroll jank (`LRU_GEN_STATS` kept off for GKI `pglist_data` KABI compatibility).
* **ZRAM & Memory Compaction Backports (Linux 6.4/6.6):** `zsmalloc` `copy_page()` migration, early empty-zspage exit, and minimum-waste chain sizing paired with `mm/compaction` `fast_isolate_freepages()` target filtering and `cc->order` cap to reduce allocation stalls.
* **Automatic Memory Defragmentation:** Compacts fragmented memory blocks during idle screen-off states to maintain long-term smoothness across multi-day uptime.

### <ins>Daily Balance & Efficiency</ins>
* **Smart Core Scheduling:** Steers low-priority background work to the efficiency Little cores (`A55`), keeping the Big cores (`A78`) ready for foreground apps and games.
* **Lazy RCU (`CONFIG_RCU_LAZY`):** Enabled by default to batch non-urgent RCU callbacks on idle CPUs, reducing background wakeups and standby power draw.
* **Boeffla Wakelock Blocker (`v1.1.0`):** Lets users block noisy kernel wakelocks via `/sys/class/misc/boeffla_wakelock_blocker/wakelock_blocker` (or FKM/EXKM) to cut overnight idle battery drain by 30–60% without breaking system wakelocks.
* **USB Force Fast Charge (`900 mA`):** Optional sysfs toggle (`/sys/class/power_supply/battery/usb_fast_charge`) to boost PC/SDP USB charging from 500 mA to 900 mA.
* **Unthrottled Screen-On Charging:** Keeps full fast-charging speeds active even while using the phone with the screen turned on.
* **Clean Kernel Overhead:** Strips Samsung diagnostic log spam, trims unnecessary `s2idle` wakeup overhead, and reduces Android process freeze timeout to `1s` for faster deep sleep and cooler idle temperatures.

### <ins>Root, Privacy & Freedom</ins>
* **KernelSU & KernelSU-Next Support:** Built-in kernel-level root management with granular per-app control.
* **SUSFS Stealth Integration:** Hides root, mounts, and modifications cleanly for banking apps, UPI payments, and work profiles.
* **Knox Restrictions Removed:** Disables restrictive Samsung security modules (`DEFEX`, `PROCA`, `FIVE`) for seamless root and module compatibility.
* **Built-In WireGuard & Hotspot Freedom:** Native in-kernel WireGuard VPN support and carrier tethering/hotspot restriction bypass.

### <ins>Kali NetHunter Support (Rooted Variants)</ins>
All rooted variants (`ksu`, `ksunext`, `ksu-susfs`, `ksunext-susfs`) ship with NetHunter kernel support and systemless module auto-loading via AnyKernel3 (`ak3-helper`):

* **External USB Wi-Fi (Monitor Mode & Injection):** Built-in `mac80211` (with `wiphy_work` compat shim for stock `vendor_dlkm/cfg80211`) plus stripped `.ko` modules for **Realtek RTL8812AU/8821AU/8814AU** (`88XXau.ko`), **Atheros AR9271** (`ath9k_htc.ko`), **Ralink RT2800/RT3070/RT5370/RT73/RT2500** (`rt2800usb.ko`, `rt73usb.ko`, `rt2500usb.ko`), and **Realtek RTL8187L** (`rtl8187.ko`).
* **External USB Bluetooth & PAN:** `btusb.ko`, `btrtl.ko`, `btintel.ko`, and `btbcm.ko` with `BT_RFCOMM`, `BT_BNEP`, and `BT_HIDP`.
* **USB HID / BadUSB & Mass Storage:** `CONFIG_USB_CONFIGFS_F_HID=y` (`/dev/hidg0` & `/dev/hidg1`), `USB_CONFIGFS_MASS_STORAGE=y`, `RNDIS` / `ECM` / `NCM`, `USB_ACM`, and `USB_SERIAL`.
* **Chroot & SDR Framework:** Full namespace/IPC support (`SYSVIPC`, `POSIX_MQUEUE`, `USER_NS`, `PID_NS`, `NET_NS`) and `MEDIA_SDR_SUPPORT=y`.
* **Zero-Config `ak3-helper` Module:** Automatically installs and loads all external `.ko` modules on boot (compatible with KernelSU v3.x, KernelSU-Next, and Magisk) and auto-patches NetHunter's `chrootmgr` (modern Android FUSE storage check) and `usbarsenal` (Samsung USB HAL).

---

## Compatibility

* **Supported Platform:** All Samsung devices powered by the **Exynos 1380** SoC (Codename: **`s5e8835`**)
* **OS / ROM Support:** **One UI 9.x** (`Android 17`), as well as GSIs and custom ROMs

---

## Release Variants

Pre-built AnyKernel3 flashable `.zip` packages are published on the [Releases](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases) page:

| Variant | Root Engine | SUSFS Stealth | Best Suited For |
| :--- | :---: | :---: | :--- |
| **`ksu-susfs`** | KernelSU | Yes | Daily use with root + banking/UPI app hiding *(Recommended)* |
| **`ksunext-susfs`** | KernelSU-Next | Yes | KernelSU-Next users wanting full root hiding support |
| **`ksu`** | KernelSU | No | Standard KernelSU without SUSFS |
| **`ksunext`** | KernelSU-Next | No | Standard KernelSU-Next without SUSFS |
| **`clean`** | None | No | Unrooted users wanting all performance, OC, and memory upgrades |
| **`permissive`** | None | No | Testing GSIs or ROM ports that require SELinux Permissive |
| **`apatch`** *(Experimental)* | APatch *(user-patched)* | No | Built without KSU and with `UH`/`RKP`/`KDP`/`CFI_CLANG` disabled for APatch/KernelPatch testing |

> **Experimental APatch Note:** Flash `Bizarre-Kernel-apatch-*.zip` (AnyKernel3) first, then patch **your device's own `boot.img`** in the **APatch Manager** app using your own private **SuperKey**. Never mix APatch with KernelSU / KernelSU-Next on the same boot image. Because `CONFIG_UH`/`RKP`/`KDP`/`CFI_CLANG` are disabled on this experimental build, always keep a stock `boot.img` backup handy before testing.

---

## Installation

1. Download your preferred `.zip` variant from [Releases](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases).
2. Flash the `.zip` using **TWRP / OrangeFox Recovery** or a root flasher app (**Kernel Flasher** / **Franco Kernel Manager**).
   *No `/data` wipe is required.*
3. Reboot and enjoy.

---

## Optional Post-Boot Tuning (Root)

### 1. Userspace Overclock (`exynos_oc_tune`) & Undervolting (`percent_margin`)
Bizarre Kernel exposes all OC OPP steps (`2.21 / 2.70 GHz` CPU, `1053 MHz` GPU, `1898 MHz` DSU) silently while booting at **100% stock clocks, stock GPU DVFS, stock thermals, and `0%` voltage** for silicon-wide stability.

**Live runtime OC toggles (root, no reboot needed):**

```sh
# CPU OC (2.21 GHz LITTLE / 2.70 GHz BIG); use 0 for stock (2.00 / 2.40 GHz)
echo 1 > /sys/module/exynos_oc_tune/parameters/oc

# GPU OC (1053 MHz); use 0 for stock (949 MHz)
echo 1 > /sys/module/exynos_oc_tune/parameters/gpu_oc

# DSU OC (1898 MHz); use 0 for stock (1196 MHz)
echo 1 > /sys/module/exynos_oc_tune/parameters/dsu_oc

# +5°C thermal headroom (BIG/LITTLE/G3D); use 0 to restore stock trip temps
echo 1 > /sys/module/exynos_oc_tune/parameters/thermal_oc
```

**Safe `-2%` undervolting (root):**

```sh
for f in cpucl0 cpucl1 dsu g3d; do echo -2 > /sys/kernel/percent_margin/${f}_margin_percent; done
```

To start at full OC clocks + `booster` GPU governor from boot, append `exynos_oc_tune.enable_oc=1` to your boot image kernel cmdline (or use **Franco Kernel Manager / EXKM**).

> **Safety Tip:** Test OC and `-2` undervolt manually in a root shell first under gaming/benchmark load. Only add these lines to your KernelSU `service.sh` (e.g., `/data/adb/service.d/bizarre_tune.sh`) once confirmed stable on your chip.

### 2. Boeffla Wakelock Blocker
Block noisy kernel wakelocks to reduce overnight idle drain using **Franco Kernel Manager / EXKM**, or via root shell:

```sh
echo "wlan_rx_wake;NETLINK" > /sys/class/misc/boeffla_wakelock_blocker/wakelock_blocker
```

> **Safety Tip:** Check your top wakelocks in BetterBatteryStats / FKM first. **Never block** core wakelocks such as `PowerManagerService.WakeLocks`, `alarmtimer`, `KeyEvents`, or `usb`.

### 3. USB Force Fast Charge (`900 mA`)
Boost PC/SDP USB charging from stock `500 mA` to `900 mA`:

```sh
echo 1 > /sys/class/power_supply/battery/usb_fast_charge
```

### 4. Scheduler, MGLRU & I/O Sysctls
Most responsiveness tunings are enabled by default and toggleable live (or via **Bizarre Kernel Companion → Tune**):

```sh
# BORE burst-oriented scheduler (1=ON default, 0=stock EEVDF)
echo 1 > /proc/sys/kernel/sched_bore

# 10% top-app uclamp.min floor enforced against PowerHAL resets (1=ON default, 0=OFF)
echo 1 > /proc/sys/kernel/sched_uclamp_floor

# PELT half-life multiplier (2=16ms default, 1=32ms stock)
echo 2 > /proc/sys/kernel/sched_pelt_multiplier

# MGLRU working-set protection in ms (1000 default, 0=aggressive reclaim)
echo 1000 > /sys/kernel/mm/lru_gen/min_ttl_ms

# Switch block I/O scheduler (e.g. adios, ssg, mq-deadline, kyber, bfq)
echo adios > /sys/block/sda/queue/scheduler

# Stage-3 ZRAM compressed writeback (only active when RAM Plus / backing_dev is ON)
echo 1 > /sys/module/zram/parameters/wb_recomp_enabled
echo 1800 > /sys/module/zram/parameters/wb_recomp_min_age_s  # min idle age in seconds (e.g. 900=15m, 3600=1h)

# Toggle init (pid 1) ssg -> adios boot redirect (1=ON default, 0=keep stock init.rc ssg)
echo 1 > /sys/module/elevator/parameters/adios_init_override
```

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
* **tiann** — KernelSU
* **rifsxd & KernelSU-Next Team** — KernelSU-Next
* **simonpunk** — SUSFS
* **Sultan Alsawaf** — SBalance IRQ Balancer
* **Linux MM / ZRAM Contributors**

---

<p align="center">
  <b>Crafted with ❤️ by <a href="https://github.com/TheBizarreAbhishek">Abhishek Babu (@TheBizarreAbhishek)</a></b>
</p>
