# Changelog

All notable changes to `neo-brutalism-desktop` are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-04

Initial stable release of the Arch Linux + Niri + Quickshell neo-brutalist desktop environment.

### Added

#### Wayland Compositor & Session (`Niri`)
- Modular Niri configuration (`01-input`, `02-outputs`, `03-layout`, `05-window-rules`, `06-binds-system`, `07-binds-user`, `08-startup`).
- Neo-brutalist window geometry: `0px` corner radius, `3px` active borders, solid hard offset shadows (`softness 0`), and `prefer-no-csd`.
- Window rules for portals, floating TUI popups (`tui.float`, `tui.popup`), KeePassXC screen-capture blocking, media players, and dialogs.
- Overview backdrop integration with blurred wallpaper layer and smart window closing (`smart-close`).

#### Desktop Shell & UI (`Quickshell`)
- **Top Bar & Screen Frame (`Bar.qml`, `ScreenFrame.qml`, `BarDrawer.qml`):** Full-screen `2px` frame seamlessly joined with the top bar, dynamic drawer seam cutouts, and multi-monitor bar visibility control.
- **Dashboard (`DashboardMenu.qml`):** Mechanical `FlipDigit` clock, year countdown, live CPU/RAM/Disk segmented resource meters, interactive monthly calendar, host telemetry, and laptop lid policy selector (`AUTO` / `AWAKE` / `SUSPEND`).
- **Audio Control (`AudioMenu.qml`, `Audio.qml`):** PipeWire/WirePlumber master output and microphone sliders, physical output switcher, virtual audio buses (`Stream-Share`, `Music-Bus`), input selector, and grouped per-application volume controls.
- **Display Management (`DisplayMenu.qml`, `DisplayStudio.qml`, `display-manager`):** Multi-monitor layout, resolution/refresh mode, scale, rotation, primary display selection, `wl-mirror` mirroring, HDMI audio auto-switching, and window layout save/restore across clamshell and hotplug events.
- **Notifications (`NotificationMenu.qml`, `NotificationPopups.qml`, `Notifications.qml`):** Persistent notification history, interactive actions, click-to-focus window matching in Niri, manual Do Not Disturb, and scheduled DND rules (days + time range).
- **Capture & Recording (`CaptureMenu.qml`, `CaptureFlash.qml`, `screen-capture`):** Region, window, and fullscreen screenshots with shutter flash overlay, plus hardware-accelerated H.264 VA-API screen recording (`60 FPS`) and GIF recording.
- **Fixed-Size OSD (`Osd.qml`):** Bottom-docked neo-brutalist OSD for volume, audio device switch, brightness, Caps Lock, keyboard layout, and Privacy Mode, with fixed bar-mode width and hard offset shadow.
- **Overlays & Launchers:** Application launcher (`Launcher.qml`), Wayland session lock screen (`LockScreen.qml`, `LockSurface.qml`), wallpaper picker (`WallpaperPicker.qml`), clipboard manager (`ClipboardMenu.qml` + `cliphist`), performance monitor (`PerformanceMenu.qml`), media menu (`MediaMenu.qml`, `NowPlaying.qml`), and bottom `RibbonDock`.
- **Connectivity & Utilities:** Wi-Fi drawer (`WifiMenu.qml`), Bluetooth drawer (`BluetoothMenu.qml`), Battery & `powerprofilesctl` menu (`BatteryMenu.qml`), Night Light (`NightLight.qml` + `wlsunset`), and IP-geolocated Open-Meteo weather service (`Weather.qml`).
- **Reusable Neo-Brutalist Primitives:** `ChamferButton`, `FlipDigit`, `HalftonePattern`, `BarModuleHalftone`, `HankoStamp`, `HazardStripe`, `VerticalStamp`, and `ScrollList`.

#### Dynamic Theming (`Matugen`)
- Single-source wallpaper palette generation (`set-wallpaper`) synced automatically across:
  - Quickshell (`colors.json`)
  - Niri (`colors.kdl`)
  - Ghostty (`ghostty-theme` with live `SIGUSR2` reload)
  - Neovim / NvChad (`nvchad-colors.lua` with live `libuv` watcher)
  - `btop`, `Yazi`, `mpv` (`uosc` + `quality-menu`), GTK 3/4, OpenSnitch (`neo-brutal.qss`), and Spicetify.
- Dedicated wallpaper repository (`neo-brutalism-wallpapers`) with editable credits metadata.

#### Security, Privacy & Hardware Automation
- **NetTrust (`net-trust`, `net-trust-apply`, `90-net-trust`):** Automatic NetworkManager dispatcher + `firewalld` trust zones (`trust-high`, `trust-med`, `trust-low`), MAC randomization policies, DNS-over-TLS control, OpenSnitch daemon sync, and timed temporary port passes (`SSH`, `Syncthing`, `LocalSend`).
- **Privacy Mode (`privacy-mode`):** One-key toggle that mutes all microphones, enables Do Not Disturb, and injects dynamic Niri `block-out-from "screen-capture"` rules for sensitive apps.
- **Hardware & Power Scripts:**
  - `smart-brightness`: Internal backlight (`brightnessctl`) with a strict `5%` minimum floor + external monitor DDC/CI (`ddcutil`) support.
  - `smart-lid` & `smart-idle`: Systemd user services for clamshell handling, music/recording awake guards, and idle management.
  - `mic-toggle` + udev rule (`90-micmute-led.rules`): Hardware microphone mute LED synchronization.
  - PipeWire RNNoise noise-suppressed virtual microphone (`10-rnnoise.conf`) and WirePlumber output priority rules.

#### Tooling, Shell & System Installers
- Modular Zsh setup (`conf.d/`), compiled completion/tool caches (`fzf`, `zoxide`, `dircolors`), Yazi plugins (`full-border`, `smart-enter`), Neovim (`NvChad` + `obsidian.nvim` + `conform.nvim`), and Zen Browser sharp-corner CSS.
- Automation scripts: `auto-stow`, `auto-permission-add` (with `shellcheck`/`bash -n` validation), `neo-template` (modular override profiles), `appimage` manager, `sync-packages`, `sync-branches`, and `scripts/_tests/smoke.sh`.
- System installers: `install.sh`, `system/limine/install.sh`, `system/ly/install.sh`, and pacman hooks (`98-spicetify-spotify.hook`, `99-arch-niri-sync.hook`).
