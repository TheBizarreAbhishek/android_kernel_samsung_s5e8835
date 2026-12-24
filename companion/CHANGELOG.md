# Bizarre Kernel Companion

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
