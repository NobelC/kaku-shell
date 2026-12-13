# kaku-shell

> A modular desktop built on **Arch Linux**, the *scrollable-tiling* compositor **Niri**, and **QML** widgets in **Quickshell**, unified under a Japanese industrial neo-brutalist visual language and a dynamic palette generated from every wallpaper with **Matugen**.

>If something goes wrong or the graphical session freezes, switch to a text console (TTY) using Ctrl + Alt + F3 (or Ctrl + Alt + F2), log in, and check the logs or revert the last change before opening an issue in the repository.

The visual philosophy is very deliberate: ninety-degree corners, bold two- or three-pixel frames, solid offset shadows with no blur, bilingual technical labels, and block-segmented gauges. This same grammar governs the compositor, the Quickshell bar and panels, the session manager, the terminal, the editor, the file manager, the media player, the GTK themes, and the system boot sequence, making the desktop behave as a single, coherent instrument.

---

## Table of Contents

- [Repository Architecture](#repository-architecture)
- [Requirements and Dependencies](#requirements-and-dependencies)
- [Installation](#installation)
- [Dotfiles and Script Management](#dotfiles-and-script-management)
  - [Packages and Sync](#packages-and-sync)
- [Keyboard Shortcuts](#keyboard-shortcuts)
- [Local Configuration and Privacy](#local-configuration-and-privacy)
- [Credits](#credits)

---

## Repository Architecture

The project separates user configuration, automation, system-level components, and the package inventory so the environment stays reproducible and easy to maintain.

```
.
├── config/        # GNU Stow packages: Niri, Quickshell, Matugen, Ghostty,
│                  # Zsh, Neovim, Yazi, mpv, btop, GTK, user systemd, etc.
├── scripts/       # Executable utilities: installer, linker, wallpapers,
│                  # power, screen capture, Spicetify, AppImages...
├── system/        # System-level pieces: pacman hooks, Ly, Limine,
│                  # GRUB and Plymouth themes, udev rules, net-trust.
├── packages/      # Explicit lists for pacman, AUR, and installed AppImages.
└── .gitignore
```

- **`config/`** holds the packages organized for **GNU Stow**, mirroring the target directory structure (`~/.config/...`), so every file edited in the repository is reflected on the system instantly through the symlink.
- **`scripts/`** brings together the executable utilities and environment management tools: the system installer, the package/script linker, wallpaper selection, power/multi-monitor management, and Spicetify and AppImage support.
- **`system/`** houses the system-level pieces: pacman hooks, independent installers for `ly` and `limine`, and auxiliary modules such as the microphone LED or `net-trust`.
- **`packages/`** stores the explicit lists of official-repository and AUR packages, plus the installed-AppImages registry, to back up and replicate the machine's state.

GNU Stow symlinks each package from `config/` into the user's home directory and its subpaths, avoiding duplicate files and letting you edit the configuration directly inside the repository while the changes are reflected on the system instantly.

---

## Requirements and Dependencies

Bringing up the full environment on Arch Linux requires an up-to-date base system along with the desktop's core pieces and utilities.

- **Compositor and shell:** [Niri](https://github.com/YaLTeR/niri) as the *scrollable-tiling* Wayland compositor and [Quickshell](https://github.com/outfoxxed/quickshell) for the bar, panels, launcher, lock screen, and notifications.
- **Dynamic color and linking:** [Matugen](https://github.com/InioX/matugen) to extract and propagate palettes from the wallpaper, and **GNU Stow** to manage the symlinks.
- **Package and AUR management:** `pacman` for official repositories and `paru` for AUR packages (the installer builds it if it isn't already present).
- **Typography and cursor:** `JetBrainsMono Nerd Font` and `Noto Sans CJK JP` (both in `pacman.txt`) for the technical, bilingual typography, the `Anton` display font, and the `Hackneyed-Dark` cursor theme (AUR).
- **Daily-driver tools:** Ghostty, Zsh, Neovim (NvChad), Yazi, btop, and mpv, plus system utilities such as `systemd` (user services), PipeWire/WirePlumber, `udiskie`, and filesystem or boot tooling depending on your setup (BTRFS, EFI, GRUB, Plymouth).

All official and AUR dependencies are listed explicitly in [`packages/pacman.txt`](packages/pacman.txt) and [`packages/paru.txt`](packages/paru.txt), and are installed automatically by the installation script.

---

## Installation

> ⚠️ This repository assumes Arch Linux (or a `pacman`-compatible derivative) with a working Wayland environment. Review the scripts or run `--dry-run` before installing.

1. Clone the repository into any directory of your choice:

   ```bash
   git clone https://github.com/NobelC/kaku-shell.git
   cd kaku-shell
   ```

2. *(Optional)* Preview all actions without modifying your system (no `sudo` required):

   ```bash
   bash install.sh --dry-run --minimal
   ```

3. Run the installer (requires `sudo`): it installs packages from `pacman.txt`/`paru.txt`, links dotfiles via `auto-stow` (creating `.bak` backups of existing files), initializes the user environment, and optionally sets up system modules.

   ```bash
   # Full installation (interactive prompts for sync hook, Ly, and Limine)
   sudo bash install.sh

   # Minimal installation (Niri + Quickshell dotfiles & packages only; skips system modules, Spicetify, Ly, and Limine)
   sudo bash install.sh --minimal
   ```

| Flag | Description |
|---|---|
| `--dry-run` | Prints every action without modifying the system (can run without `sudo`). |
| `--minimal` | Installs only Niri/Quickshell dotfiles and packages; skips system modules (`net-trust`, `mic-led`), Spicetify, Ly, and Limine. |
| `--with-sync` | Enables the `pacman` hook that auto-updates `packages/pacman.txt` and `paru.txt`. |
| `--no-sync` | Skips the `pacman` auto-sync hook without prompting. |

---

## Dotfiles and Script Management

| Command | Description |
|---|---|
| `auto-stow` | Links every package under `config/` with GNU Stow (backing up conflicts as `.bak`) and re-validates script permissions/links. |
| `auto-stow <package>` | Re-links a single specific package only (e.g. `auto-stow zsh`). |
| `auto-permission-add [script]` | Validates the syntax and links only the given script into `~/.local/bin/`; with no arguments, it checks every script in the repository. |

### Packages and Sync

| Command | Description |
|---|---|
| `sync-packages` | Exports the lists of explicitly installed packages (excluding dependencies) to `pacman.txt`/`paru.txt`. Auto-sync on every `pacman`/`paru` transaction is optional and can be enabled during install via `--with-sync`. |

---

## Keyboard Shortcuts

> `Mod` is the *Super* key (⊞). You can pull up the full list at any time with the compositor's native hotkey overlay.

| Shortcut | Action |
|---|---|
| `Mod + Shift + /` | Show Niri's hotkey overlay |
| `Mod + Enter` | Open terminal (Ghostty) |
| `Mod + Alt + B` | Open browser |
| `Mod + F` | Open file manager (Yazi) in a terminal |
| `Mod + W` | Open system monitor (btop) in a terminal |
| `Mod + Space` | Toggle the application launcher |
| `Mod + Alt + L` | Lock session |
| `Mod + Shift + W` | Toggle the wallpaper picker |
| `Mod + M` | Toggle the media playback panel |
| `Mod + P` | Toggle privacy mode |
| `Mod + Shift + P` | Toggle the performance panel |
| `Mod + V` | Toggle the clipboard panel |
| `Mod + Q` | Close window (smart, depending on the app) |
| `Mod + O` | Toggle the overview |
| `Mod + Alt + F` | Maximize column |
| `Mod + Shift + F` | Fullscreen |
| `Mod + C` | Center column |
| `Mod + R` / `Mod + Shift + R` | Cycle preset column widths (forward/back) |
| `Mod + -` / `Mod + =` | Shrink / widen column |
| `Mod + Shift + -` / `Mod + Shift + =` | Shrink / grow window height |
| `Mod + Alt + V` | Toggle floating window |
| `Mod + Shift + V` | Switch focus between floating and tiled |
| `Mod + Alt + W` | Toggle tabbed display for the column |
| `Mod + [` / `Mod + ]` | Expel or consume window left/right |
| `Mod` + arrows or `H/J/K/L` | Move focus between columns and windows |
| `Mod + Ctrl` + arrows or `H/J/K/L` | Move columns and windows |
| `Mod + 1..9` | Go to workspace *n* |
| `Mod + Ctrl + 1..9` | Move column to workspace *n* |
| `Mod + U` / `Mod + I` | Next / previous workspace |
| `Mod + Tab` | Return to the previous workspace |
| `Print Screen` | Capture a region |
| `Ctrl + Print Screen` | Capture the full screen |
| `Alt + Print Screen` | Capture the focused window |
| `Shift + Print Screen` | Record a region as video |
| `Mod + Alt + P` | Power off monitors |
| `Mod + Shift + E` | Exit the Niri session |

Keyboard media keys (volume, brightness, playback, microphone) work natively, even while the session is locked.

---

## Local Configuration and Privacy

Personal data and machine-specific settings should be kept **outside the repository** to avoid leaking them when publishing. The files ignored locally by Git include:

- Git identity (name and email), defined in a local `~/.gitconfig` instead of being versioned inside the repository.
- Shell-specific functions, aliases, and variables, loaded from `~/.config/zsh/local.zsh` (outside the tree managed by Stow).

If you clone the repository on another machine, simply create your own equivalent local files without modifying the files tracked by Git; it's likewise a good idea to carefully review each repository update in case it conflicts with a local change you've made.

---

## Credits

