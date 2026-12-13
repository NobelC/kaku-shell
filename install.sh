#!/usr/bin/env bash
set -euo pipefail

# CLI flags for dry-run, minimal install, and optional pacman sync hook
DRY_RUN=false
MINIMAL=false
SYNC_HOOK_MODE="ask" # ask | yes | no

usage() {
  cat <<'USAGE'
Usage: sudo bash install.sh [OPTIONS]

Options:
  --dry-run     Print actions without modifying the system (can run without sudo)
  --minimal     Install only Niri/Quickshell dotfiles & packages (skip system modules, Spicetify, Ly, Limine)
  --with-sync   Install pacman hook to auto-sync packages/pacman.txt and paru.txt
  --no-sync     Skip pacman auto-sync hook without prompting
  -h, --help    Show this help message
USAGE
}

for arg in "$@"; do
  case "$arg" in
    --dry-run)   DRY_RUN=true ;;
    --minimal)   MINIMAL=true ;;
    --with-sync) SYNC_HOOK_MODE="yes" ;;
    --no-sync)   SYNC_HOOK_MODE="no" ;;
    -h|--help)   usage; exit 0 ;;
    *)
      echo "✗ Unknown option: $arg" >&2
      usage >&2
      exit 1
      ;;
  esac
done

# Allow --dry-run without root so users can preview safely
if [[ "$DRY_RUN" == false && $EUID -ne 0 ]]; then
  echo "✗ Run with sudo: sudo bash $0" >&2
  exit 1
fi

if [[ "$DRY_RUN" == true && $EUID -ne 0 ]]; then
  REAL_USER="$(id -un)"
else
  REAL_USER="${SUDO_USER:-}"
  if [[ -z "$REAL_USER" || "$REAL_USER" == "root" ]]; then
    echo "✗ Run using 'sudo' from a regular user account." >&2
    exit 1
  fi
fi

REAL_HOME="$(getent passwd "$REAL_USER" | cut -d: -f6)"
# Resolve repository root dynamically even when invoked via symlink
DOTFILES_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
PACKAGES_DIR="$DOTFILES_DIR/packages"
SCRIPTS_DIR="$DOTFILES_DIR/scripts"
WALLPAPERS_REPO="https://github.com/NobelC/neo-brutalism-wallpapers.git"

# Wrapper to support --dry-run cleanly
run_cmd() {
  if [[ "$DRY_RUN" == true ]]; then
    echo "[DRY-RUN] $*"
  else
    "$@"
  fi
}

run_as_user() {
  if [[ "$DRY_RUN" == true ]]; then
    echo "[DRY-RUN] (as $REAL_USER) $*"
  else
    sudo -u "$REAL_USER" HOME="$REAL_HOME" PATH="$REAL_HOME/.local/bin:$PATH" "$@"
  fi
}

read_pkg_list() {
  local file="$1"
  [[ -f "$file" ]] || return 0
  sed -E 's/#.*$//; s/^[[:space:]]+//; s/[[:space:]]+$//' "$file" | grep -v '^$' || true
}

install_pacman_hook() {
  local should_install=false

  if [[ "$SYNC_HOOK_MODE" == "yes" ]]; then
    should_install=true
  elif [[ "$SYNC_HOOK_MODE" == "ask" && "$MINIMAL" == false && -t 0 ]]; then
    local ans_sync=""
    read -r -p "Enable pacman hook to auto-sync packages/pacman.txt & paru.txt? [y/N]: " ans_sync || true
    [[ "${ans_sync,,}" == "y" || "${ans_sync,,}" == "yes" ]] && should_install=true
  fi

  if [[ "$should_install" == false ]]; then
    echo "-> Skipping pacman auto-sync hook (use --with-sync to enable)."
    return 0
  fi

  echo "-> Installing pacman auto-sync hook..."
  if [[ "$DRY_RUN" == true ]]; then
    echo "[DRY-RUN] Install /etc/pacman.d/hooks/99-arch-niri-sync.hook -> $SCRIPTS_DIR/sync-packages"
    return 0
  fi

  mkdir -p /etc/pacman.d/hooks
  sed -e "s|@USER@|$REAL_USER|g" -e "s|@SCRIPTS_DIR@|$SCRIPTS_DIR|g" \
    "$DOTFILES_DIR/system/pacman-hooks/99-arch-niri-sync.hook" > /etc/pacman.d/hooks/99-arch-niri-sync.hook
  chmod 644 /etc/pacman.d/hooks/99-arch-niri-sync.hook
  run_as_user bash "$SCRIPTS_DIR/sync-packages"
}

install_system_modules() {
  echo "-> Installing system modules (net-trust, mic-led)..."
  [[ -f "$DOTFILES_DIR/system/net-trust/install.sh" ]] && run_cmd env SUDO_USER="$REAL_USER" bash "$DOTFILES_DIR/system/net-trust/install.sh"
  [[ -f "$DOTFILES_DIR/system/mic-led/install.sh" ]] && run_cmd bash "$DOTFILES_DIR/system/mic-led/install.sh"
}

install_spicetify() {
  if ! command -v spicetify >/dev/null 2>&1 || [[ ! -d /opt/spotify ]]; then
    return 0
  fi
  echo "-> Configuring Spicetify..."
  run_cmd chmod a+wr /opt/spotify
  run_cmd chmod a+wr /opt/spotify/Apps -R
  run_as_user bash "$SCRIPTS_DIR/setup-spicetify" || true

  if [[ -f "$DOTFILES_DIR/system/pacman-hooks/98-spicetify-spotify.hook" ]]; then
    if [[ "$DRY_RUN" == true ]]; then
      echo "[DRY-RUN] Install /etc/pacman.d/hooks/98-spicetify-spotify.hook"
      return 0
    fi
    mkdir -p /etc/pacman.d/hooks
    sed -e "s|@USER@|$REAL_USER|g" -e "s|@HOME@|$REAL_HOME|g" -e "s|@SCRIPTS_DIR@|$SCRIPTS_DIR|g" \
      "$DOTFILES_DIR/system/pacman-hooks/98-spicetify-spotify.hook" \
      > /etc/pacman.d/hooks/98-spicetify-spotify.hook
    chmod 644 /etc/pacman.d/hooks/98-spicetify-spotify.hook
  fi
}

install_default_wallpapers() {
  local wp_dir="$1"
  local tmp_wp="/tmp/kaku-wallpapers-$REAL_USER"

  echo "-> Fetching default wallpapers from neo-brutalism-wallpapers..."
  if [[ "$DRY_RUN" == true ]]; then
    echo "[DRY-RUN] Clone $WALLPAPERS_REPO and copy wallpapers into $wp_dir"
    return 0
  fi

  rm -rf "$tmp_wp"
  if run_as_user git clone --depth 1 "$WALLPAPERS_REPO" "$tmp_wp" >/dev/null 2>&1; then
    find "$tmp_wp" -maxdepth 1 -type f \
      \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.avif' \) \
      -exec cp -n {} "$wp_dir/" \;
    rm -rf "$tmp_wp"
  else
    echo "WARN: Could not clone $WALLPAPERS_REPO (offline or unreachable)." >&2
  fi
}

setup_user_environment() {
  echo "-> Initializing user directories, PATH, state files, and default wallpapers..."
  local state_qs="$REAL_HOME/.local/state/quickshell"
  local state_matugen="$REAL_HOME/.local/state/matugen"
  local wp_dir="$REAL_HOME/Pictures/Wallpapers"

  run_as_user mkdir -p \
    "$REAL_HOME/.local/bin" \
    "$REAL_HOME/.config/environment.d" \
    "$REAL_HOME/.config/niri" \
    "$state_qs" \
    "$state_matugen" \
    "$wp_dir"

  # Ensure privacy-rules.kdl and colors.kdl exist to prevent niri validation errors
  run_as_user touch "$REAL_HOME/.config/niri/privacy-rules.kdl"
  run_as_user touch "$state_matugen/colors.kdl"

  if [[ "$DRY_RUN" == true ]]; then
    echo "[DRY-RUN] Configure ~/.local/bin in environment.d and .bashrc"
    echo "[DRY-RUN] Initialize Quickshell state files, wallpaper symlink, Matugen palette, and zsh shell"
    install_default_wallpapers "$wp_dir"
    return 0
  fi

  # Ensure ~/.local/bin is available to systemd, Niri, Quickshell, and bash
  # shellcheck disable=SC2016
  printf 'PATH=%s/.local/bin:$PATH\n' "$REAL_HOME" > "$REAL_HOME/.config/environment.d/10-local-bin.conf"
  # shellcheck disable=SC2016
  if [[ -f "$REAL_HOME/.bashrc" ]]; then
    grep -qxF 'export PATH="$HOME/.local/bin:$PATH"' "$REAL_HOME/.bashrc" || \
      echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$REAL_HOME/.bashrc"
  else
    echo 'export PATH="$HOME/.local/bin:$PATH"' > "$REAL_HOME/.bashrc"
  fi

  # Initialize Quickshell state files if missing
  for f in packages.json capture.json wallpaper-presets.json launcher-usage.json launcher-meta.json; do
    [[ -s "$state_qs/$f" ]] || printf '{}\n' > "$state_qs/$f"
  done
  [[ -s "$state_qs/wallpaper-favorites.json" ]] || printf '[]\n' > "$state_qs/wallpaper-favorites.json"
  [[ -s "$state_qs/night-light" ]] || printf 'off:4000\n' > "$state_qs/night-light"
  [[ -s "$state_qs/privacy-mode" ]] || printf '0\n' > "$state_qs/privacy-mode"

  # Ensure Niri colors.kdl points to current user matugen state
  touch "$state_matugen/colors.kdl"
  ln -sf "$state_matugen/colors.kdl" "$REAL_HOME/.config/niri/colors.kdl"

  # Download default wallpapers from repository
  install_default_wallpapers "$wp_dir"

  # Fix ownership before running matugen as regular user
  chown -R "$REAL_USER:$REAL_USER" \
    "$REAL_HOME/.local/state" \
    "$REAL_HOME/.local/bin" \
    "$REAL_HOME/.config" \
    "$wp_dir" \
    "$REAL_HOME/.bashrc"

  # Select first available wallpaper if current-wallpaper is unset or broken
  local default_wp
  default_wp="$(find "$wp_dir" -maxdepth 1 -type f \
    \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.avif' \) \
    | sort | head -n 1 || true)"

  if [[ -n "$default_wp" && ! -f "$state_qs/current-wallpaper" ]]; then
    run_as_user ln -sf "$default_wp" "$state_qs/current-wallpaper"
  fi

  # Generate initial Matugen palette
  if command -v matugen >/dev/null 2>&1; then
    if [[ -n "$default_wp" ]]; then
      run_as_user matugen image "$default_wp" -t scheme-vibrant --source-color-index 0 >/dev/null 2>&1 || \
        run_as_user matugen color hex "#e93816" -t scheme-vibrant >/dev/null 2>&1 || true
    else
      run_as_user matugen color hex "#e93816" -t scheme-vibrant >/dev/null 2>&1 || true
    fi
  fi

  # Switch default login shell to zsh using a valid path from /etc/shells
  local zsh_bin
  zsh_bin="$(grep -E '/bin/zsh$' /etc/shells | head -n 1 || true)"
  if [[ -n "$zsh_bin" ]]; then
    chsh -s "$zsh_bin" "$REAL_USER" >/dev/null 2>&1 || true
  fi
}

prompt_optional_components() {
  # Skip prompts if running non-interactively
  [[ -t 0 ]] || return 0

  echo ""
  echo "============================================================"
  echo "  Optional System Components"
  echo "============================================================"

  if [[ -f "$DOTFILES_DIR/system/ly/install.sh" ]]; then
    local ans_ly=""
    read -r -p "Install and configure Ly display manager? [y/N]: " ans_ly || true
    if [[ "${ans_ly,,}" == "y" || "${ans_ly,,}" == "yes" ]]; then
      run_cmd bash "$DOTFILES_DIR/system/ly/install.sh"
    fi
  fi

  if [[ -f "$DOTFILES_DIR/system/limine/install.sh" ]]; then
    local ans_limine=""
    read -r -p "Install and configure Limine bootloader? [y/N]: " ans_limine || true
    if [[ "${ans_limine,,}" == "y" || "${ans_limine,,}" == "yes" ]]; then
      run_cmd bash "$DOTFILES_DIR/system/limine/install.sh"
    fi
  fi
}

echo "============================================================"
echo "  kaku-shell // dotfiles setup ($REAL_USER)"
echo "  mode: minimal=$MINIMAL | dry-run=$DRY_RUN | sync-hook=$SYNC_HOOK_MODE"
echo "============================================================"

# Install official packages
mapfile -t PACMAN_PKGS < <(read_pkg_list "$PACKAGES_DIR/pacman.txt")
if [[ ${#PACMAN_PKGS[@]} -gt 0 ]]; then
  echo "-> [1/4] Installing pacman packages (${#PACMAN_PKGS[@]})..."
  run_cmd pacman -Syu --needed --noconfirm "${PACMAN_PKGS[@]}"
fi

# Install paru if missing
if ! command -v paru &>/dev/null; then
  echo "-> [2/4] Installing paru from AUR..."
  run_cmd pacman -S --needed --noconfirm base-devel git
  TMP_PARU="/tmp/paru-build-$REAL_USER"
  run_cmd rm -rf "$TMP_PARU"
  run_as_user git clone https://aur.archlinux.org/paru.git "$TMP_PARU"
  if [[ "$DRY_RUN" == true ]]; then
    echo "[DRY-RUN] (cd $TMP_PARU && makepkg -si --noconfirm)"
  else
    (cd "$TMP_PARU" && run_as_user makepkg -si --noconfirm)
  fi
  run_cmd rm -rf "$TMP_PARU"
fi

# Install AUR packages (skip -debug and paru-bin conflicts)
mapfile -t PARU_PKGS < <(read_pkg_list "$PACKAGES_DIR/paru.txt" | grep -vE '(-debug$|^paru-bin$)' || true)
if [[ ${#PARU_PKGS[@]} -gt 0 ]]; then
  echo "-> [3/4] Installing AUR packages (${#PARU_PKGS[@]})..."
  run_as_user paru -S --needed --noconfirm "${PARU_PKGS[@]}"
fi

# Link dotfiles and scripts (with automatic .bak backup)
echo "-> [4/4] Linking dotfiles and scripts..."
run_as_user bash "$SCRIPTS_DIR/auto-stow"

setup_user_environment
install_pacman_hook

if [[ "$MINIMAL" == false ]]; then
  install_system_modules
  install_spicetify
  run_cmd systemctl enable --now NetworkManager bluetooth power-profiles-daemon 2>/dev/null || true
  prompt_optional_components
else
  echo "-> [MINIMAL] Skipping system modules (net-trust, mic-led), Spicetify, Ly, and Limine."
fi

echo "-> Updating font cache..."
run_as_user fc-cache -f "$REAL_HOME/.local/share/fonts" 2>/dev/null || true

# Enable Syncthing user service automatically on login
systemctl --user --machine="${REAL_USER}@.host" enable --now syncthing.service 2>/dev/null || \
  systemctl --global enable syncthing.service 2>/dev/null || true

echo "✓ Dotfiles setup completed."
