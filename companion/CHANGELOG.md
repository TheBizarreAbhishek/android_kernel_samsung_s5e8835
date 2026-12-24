# Bizarre Kernel Companion

## v2.1.2 (2026-12-24)
- **Full-screen OTA Flashing Console:** Live AnyKernel3 flashing logs, download progress bar (`MB / MB • %`), and single **Flash → Reboot Now** button.
- **Flash Local Kernel (.zip):** Pick and flash downloaded AnyKernel3 `.zip` files directly from `/sdcard/Download` or `/sdcard`.
- **Automatic CDN Retries:** Fast `-T 10` retries across GitHub CDN mirrors with live error logs.
- **Safe OC Default:** Turning CPU OC ON now defaults to **Safe OC** (`2112 MHz` A55 / `2592 MHz` A78); press & hold core boxes to switch up to Peak OC (`2210 / 2704 MHz`).
- **True `Boot Save` Toggle:** When OFF, the phone always boots cleanly on **Stock** defaults.
- **User Manual:** Added quick guide inside **Settings → User Manual**.
- **Performance & Smoothness:** Eliminated idle 120Hz redraws (`0%` idle CPU), instant cached startup paint, `~328 ms` status script, and 6-hour background OTA check throttling.
- **Stock Profile Rename:** Renamed `Stock Balanced` to `Stock`.
