# Bizarre Kernel Companion

## v2.2.2 (2026-12-28)
- 🎉 **Get Ready for the Massive New Year Kernel Update (Jan 1, 2027)!** This Companion prepares full controls for our biggest Bizarre Kernel drop yet — **ADIOS 3.3.0 + Samsung UFS Write Booster (boot default)**, **3-Stage ZRAM (`lz4kd` + `zstd 1.5.2` on Little cores + compressed Stage-3 writeback)**, **BORE 5.1.0**, **PELT 16 ms**, **Top-App Uclamp Floor**, **MGLRU Keep-Alive**, and a critical **Samsung `smaps` NULL-pointer panic fix**!
- **RAM Plus Safety Fix:** Preserves Samsung's `backing_dev` across ZRAM resize/reset operations so Stage-3 writeback stays intact.
- **Full Companion Redesign:** Clean Tune tab groups, new **`Advance`** tab with inline backport controls, rounded-square **`Little` / `Big` / `Telemetry`** collapsible cards, offline Hero banner, compact **`Governors`** sheet, swipe-down dismiss for all sheets, and plain-English **`(i)` info tags** across every tab and all 6 Profiles (`Stock`, `Smooth`, `Battery`, `Gaming`, `Benchmark MAX`, `Custom`).
- **Smarter OTA:** Skips drafts/prereleases, protects `ota_tag` from CI test zips, checks kernel updates silently on **every launch**, and refreshes the KSU description badge every **12 hours** (plus boot retry).

## v2.2.1 (2026-12-28)
- **UI & Usability Redesign:** Reorganized Tune tab into clean groups, renamed `Cores` tab to **`Advance`** (with inline `Scheduler`, `Storage & I/O`, and `Memory & ZRAM` sections), added collapsible rounded-square **`Little` / `Big` / `Telemetry`** dropdown cards, offline Hero banner background, compact **`Governors`** bottom sheet, and universal swipe-down-to-dismiss gestures on all bottom sheets.
- **Plain-English `(i)` Info Tags:** Added tappable info buttons across Tune, Advance, Network, Settings, and all 6 Profile Presets (`Stock`, `Smooth`, `Battery`, `Gaming`, `Benchmark MAX`, `Custom`); fixed `Governors` & `ZRAM` row alignment (removed invalid nested buttons).
- **Updated Profiles:** Modernized presets (`Stock`, `Smooth`, `Battery`, `Gaming`, `Benchmark MAX`, `Custom`) wired with new backports and directly tappable cards.
- **OTA Reliability Fixes:** Skips drafts/prereleases in API fallbacks, prevents CI test zips (`YYYY-MM-DD-<run_id>`) from overwriting `ota_tag`, checks kernel OTA silently on **every Companion launch**, and runs background `module.prop` badge refresh every **12 hours** (plus boot retry).

## v2.2.0 (2026-12-28)
- **Advanced Backports Sheet (Power Users):** Added full live controls for `Top-App Uclamp Floor`, `PELT Half-Life` (`8/16/32 ms`), `BORE Burst Scale`, `I/O Scheduler` (with live `WB ON` badge), `ADIOS Read Priority`, `ADIOS Boot Default` (`init` PID 1 redirect), `Read-Ahead`, `Stage-3 ZRAM Writeback` + Cold Age (`15/30/60 min`), `Swappiness`, and `MGLRU` — with graceful fallback on older kernels.
- **Tune Tab Backport Controls:** Added `Exynos 1380 Smooth` (`SMOOTH_TUNE`), `BORE Scheduler` (`BORE_ENABLED`), and `MGLRU Keep-Alive` (`MGLRU_MIN_TTL`).
- **ZRAM `lz4kd` Auto-Upgrade:** Prefers `lz4kd` over `lz4` whenever supported by the running kernel, even when disksize is already at the selected GB value.
- **Rust Backend Parity (122 Keys):** Full JSON schema sync between `apply.sh` and `bizarre-companion`.
- **Updated User Manual:** Documents `ADIOS 3.3.0 + Samsung UFS Write Booster`, `Stage-3 ZRAM`, `BORE 5.1.0`, `PELT 16ms`, `sched_uclamp_floor`, and `MGLRU min_ttl_ms`.

## v2.1.7 (2026-12-26)
- **Maintenance & OTA Sync:** Synced Companion release with `2026-12-26` kernel baseline.

## v2.1.6 (2026-12-25)
- **120Hz Liquid Glass Redesign (Light & Dark):** Removed per-card/full-page `backdrop-filter` blur thrashing for silky 120 FPS; added crystalline translucent glass surfaces with specular top rims and airy pastel mesh in Light mode.
- **Directional Tab Slide + Swipe Navigation:** Added GPU-only `paneInRight` / `paneInLeft` tab animations and passive horizontal swipe gestures (`Tune ↔ Cores ↔ Network ↔ Settings`).
- **Wider Rounded Glass Nav Bar:** Full pill (`border-radius: 999px`) floating capsule spanning evenly across all 4 tabs.
- **Kernel Variant Auto-Detect + Bottom Sheet:** Automatically detects the running kernel variant from `uname -r` (default `ksu-susfs`) and replaces the native dropdown with a Material 3 bottom sheet picker.
- **Updated User Manual:** Refreshed in-app guide to match One UI split rows, ZRAM sheet, row-wise Cores, Rust backend, and silent background OTA updates.

## v2.1.5 (2026-12-25)
- **Kernel OTA Tag Detection Fix:** Prefers the newer of saved `ota_tag` and live `/proc/version` build date in both shell (`apply.sh`) and Rust (`bizarre-companion`) backends, preventing false update badges when a newer kernel is flashed manually.

## v2.1.4 (2026-12-25)
- **Zero-Dependency Rust Backend (`bizarre-companion`):** Static ARM64 musl binary for fast direct sysfs/proc `status` polling, zero-fork background daemon (`net_sync` + thermal-guarded CPU max enforcement), and atomic `config.env` updates with graceful shell fallback.
- **Material 3 + Light/Dark UI Redesign:** Clean borderless cards, crisp Matte Material 3 default, distinct frosted Liquid Glass mode, Light/Dark theme toggle, and exact NoMount Suite dock (matte) / floating capsule (glass) nav bar.
- **Samsung One UI Split Rows:** Added vertical divider + tap-to-open bottom sheets for **CPU OC** (Big/Little tabs), **GPU OC**, **DSU OC**, **Undervolt** (with master toggle & restore), and **Wakelock Blocker**, plus compact **ZRAM** sheet row.
- **Row-wise Cores & Telemetry:** Replaced chunky grid boxes with full-width toggle rows (`CPU 0–7`) and clean Telemetry list rows; removed hold-to-open gesture from core rows.
- **CPU Big/Little Max Persistence Fix:** Preserves `CPU_LIT_MAX` / `CPU_BIG_MAX` across UI status refreshes and re-enforces caps every 15s when `BIG < 75°C`.
- **Background Kernel OTA Badge Fix:** Retries after boot until network is ready, uses direct `releases/latest/download/ota.json` with API fallback + `User-Agent`, pure POSIX tag comparison, atomic `module.prop` update, and keeps the update badge until the kernel is updated. Removed auto-popup modal on app open.

## v2.1.3 (2026-12-24)
- **GPU & DSU Max Cap Sheets:** Tap the **GPU Overclock** or **DSU Overclock** label to cap max frequency (`1536 MHz Safe OC` default for DSU, up to `1872/1898 MHz` peak; `221–1053 MHz` for GPU).
- **ZRAM Size Slider (Tune Tab):** Resize ZRAM between `2–8 GB` live with a low-RAM safety guard and exact 64-bit byte sizing, preserving `lz4 → zstd` multi-compression.
- **Live ZRAM Multi-Comp Stats:** View Hot→Cold pipeline, compression ratio, recompressed cold pages, and total RAM saved.
- **ZRAM & Uptime Read Fix:** Fixed `ZRAM --` (`0` used) display bug caused by empty `IFS` parsing on `mm_stat`.
- **Stability & OC/UV Safety:** Auto-resets CPU/DSU UV to `0%` when OC is enabled; defaults UV presets to `-1%`.
- **New OTA Variants:** Added `bakasu`, `bakasu-susfs`, `sukisu`, and `sukisu-susfs`.

## v2.1.2 (2026-12-24)
- **Full-screen OTA Flashing Console:** Live AnyKernel3 flashing logs, download progress bar (`MB / MB • %`), and single **Flash → Reboot Now** button.
- **Flash Local Kernel (.zip):** Pick and flash downloaded AnyKernel3 `.zip` files directly from `/sdcard/Download` or `/sdcard`.
- **Automatic CDN Retries:** Fast `-T 10` retries across GitHub CDN mirrors with live error logs.
- **Safe OC Default:** Turning CPU OC ON now defaults to **Safe OC** (`2112 MHz` A55 / `2592 MHz` A78); press & hold core boxes to switch up to Peak OC (`2210 / 2704 MHz`).
- **True `Boot Save` Toggle:** When OFF, the phone always boots cleanly on **Stock** defaults.
- **User Manual:** Added quick guide inside **Settings → User Manual**.
- **Performance & Smoothness:** Eliminated idle 120Hz redraws (`0%` idle CPU), instant cached startup paint, `~328 ms` status script, and 6-hour background OTA check throttling.
- **Stock Profile Rename:** Renamed `Stock Balanced` to `Stock`.
