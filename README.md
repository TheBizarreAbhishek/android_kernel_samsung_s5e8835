![Bizarre Kernel](assets/bizarre_kernel_banner.jpg)

# Bizarre Kernel

[![Build Status](https://img.shields.io/github/actions/workflow/status/TheBizarreAbhishek/android_kernel_samsung_s5e8835/build-kernels.yml?branch=android13-5.15&style=for-the-badge&logo=github)](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/actions)
[![Kernel](https://img.shields.io/badge/Linux-5.15.227%20GKI-2563eb?style=for-the-badge&logo=linux&logoColor=white)](https://android.googlesource.com/kernel/common/)
[![Architecture](https://img.shields.io/badge/Arch-ARM64-ea580c?style=for-the-badge&logo=arm&logoColor=white)](https://developer.arm.com/)
[![Platform](https://img.shields.io/badge/One%20UI-6--9%20(Android%2014--17)-16a34a?style=for-the-badge&logo=android&logoColor=white)](https://source.android.com/)
[![SoC](https://img.shields.io/badge/SoC-Exynos%201380%20(s5e8835)-6d28d9?style=for-the-badge)](https://semiconductor.samsung.com/processor/mobile-processor/exynos-1380/)

Custom `android13-5.15` GKI kernel for Samsung Exynos 1380 (`s5e8835`), targeting One UI 6–9 (Android 14–17).

Boots at stock clocks, voltages, and thermals by default. OC, undervolt, and extra tuning are opt-in via **Bizarre Kernel Companion** or sysfs. Back up your stock `boot.img` before flashing on a new firmware build.

## Key Features

**<ins>Scheduler & Performance</ins>**
- EEVDF backport (Linux 6.6 + 6.8 lag overflow fixes, KABI-safe)
- BORE 5.1.0 layered on EEVDF with live `/proc/sys/kernel/sched_bore*` knobs
- CASS + schedutil runnable boost + SBalance IRQ balancer on little cores
- 16 ms PELT default (`sched_pelt_multiplier=2`) and toggleable 10% top-app `uclamp` floor
- Opt-in OC (`exynos_oc_tune`): Big `2.70 GHz`, Little `2.21 GHz`, DSU `1898 MHz`, GPU `1053 MHz`, `+5°C` thermal limits
- Undervolt up to `-5%` per rail via `/sys/kernel/percent_margin/`
- NTSYNC and `futex_waitv` (futex2) backport for Wine/Winlator

**<ins>Memory & ZRAM</ins>**
- 3-stage ZRAM: `lz4kd` (default) → `zstd 1.5.2` screen-off recompress on little cores → compressed writeback (`ZRAM_WB_RECOMP`) when RAM Plus is enabled
- MGLRU (Linux 6.6, `min_ttl_ms=1000`) and `zsmalloc` / compaction backports
- Fixed Samsung `smaps` NULL `g_zram` panic when `backing_dev` is disabled

**<ins>Storage, Network & Battery</ins>**
- ADIOS 3.3.0 default I/O scheduler with dynamic Samsung `blk_sec_wb` UFS write booster
- 512 KB read-ahead, ARM64 AES CE/NEON & PMULL CRC32 acceleration
- BBRv3, FQ/CAKE, WireGuard, TTL/HL target for hotspot tethering
- `CONFIG_RCU_LAZY`, Boeffla wakelock blocker, USB fast charge (`900 mA`)
- NTFS3, exFAT, and packaged modules for BTRFS, SquashFS, CIFS, `macvlan`, USB serial, `joydev`, and `usbtv`

**<ins>Root, Privacy & NetHunter</ins>**
- Variants for KernelSU, KernelSU-Next, BakaSU, and SukiSU-Nova (with/without SUSFS v2.4.0)
- Baseband-guard (`CONFIG_BBG`) protecting EFS/modem partitions; DEFEX, PROCA, and FIVE disabled
- SELinux `fake_state` fixes across KSU+SUSFS variants
- Kali NetHunter support: `mac80211`, USB Wi-Fi/BT/SDR/HID drivers, and `ak3-helper`

## Variants

Available on [Releases](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases):

| Variant | Root | SUSFS | Notes |
| :--- | :---: | :---: | :--- |
| `ksu-susfs` | KernelSU | Yes | Daily driver with hiding |
| `ksunext-susfs` | KernelSU-Next | Yes | Stable KSU-Next + SUSFS |
| `ksunext-dev-susfs` | KSU-Next (`dev`) | Yes | `pershoot` `dev-susfs` branch |
| `bakasu-susfs` | BakaSU | Yes | Multi-manager includes SukiSU-Nova |
| `sukisu-susfs` | SukiSU-Nova | Yes | Built from Forgejo `builtin` branch |
| `ksu` / `ksunext` / `bakasu` / `sukisu` | Yes | No | Standard rooted builds |
| `clean` | None | No | Unrooted, enforcing (use this for Magisk) |
| `permissive` | None | No | Unrooted, SELinux permissive |
| `apatch` | APatch | No | Experimental, not tested yet (`UH`/`RKP`/`KDP`/`CFI` off) |

For `apatch`, flash the zip first, then patch your `boot.img` in APatch Manager. Do not mix APatch and KSU on the same boot image. Recommended manager links are included in each release's notes.

## Flashing

1. Download your variant zip from [Releases](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835/releases).
2. Flash in TWRP / OrangeFox or FKM / Kernel Flasher (no data wipe needed).
3. *(Optional)* Install `Bizarre-Companion-*.zip` in your root manager for profiles, live tuning, ZRAM/RAM Plus handling, network settings, and OTA checks.
4. Reboot.

## Optional Sysfs Tuning

```sh
# Overclock toggles (0 = stock, 1 = OC)
echo 1 > /sys/module/exynos_oc_tune/parameters/oc
echo 1 > /sys/module/exynos_oc_tune/parameters/gpu_oc
echo 1 > /sys/module/exynos_oc_tune/parameters/dsu_oc
echo 1 > /sys/module/exynos_oc_tune/parameters/thermal_oc

# Example -2% undervolt (test at stock clocks first)
for f in cpucl0 cpucl1 dsu g3d; do echo -2 > /sys/kernel/percent_margin/${f}_margin_percent; done

# Wakelock blocker
echo "wlan_rx_wake;NETLINK" > /sys/class/misc/boeffla_wakelock_blocker/wakelock_blocker

# USB fast charge (900 mA)
echo 1 > /sys/class/power_supply/battery/usb_fast_charge
```

Add `exynos_oc_tune.enable_oc=1` to cmdline if you want OC active at boot.

## Credits

Linux Kernel & AOSP · Samsung OSRC · osm0sis (AnyKernel3) · tiann (KernelSU) · KernelSU-Next · BakaSU · SukiSU-Nova · simonpunk (SUSFS) · Sultan Alsawaf (CASS / SBalance) · firelzrd (BORE) · ADIOS & ZRAM contributors

Maintained by [Abhishek Babu](https://github.com/TheBizarreAbhishek)
