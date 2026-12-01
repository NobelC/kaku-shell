#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "✗ Run with sudo: sudo bash $0" >&2
  exit 1
fi

REAL_USER="${SUDO_USER:-}"
if [[ -z "$REAL_USER" || "$REAL_USER" == "root" ]]; then
  echo "✗ Run using 'sudo' from a regular user account." >&2
  exit 1
fi

REAL_HOME="$(getent passwd "$REAL_USER" | cut -d: -f6)"
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGES_DIR="$DOTFILES_DIR/packages"
SCRIPTS_DIR="$DOTFILES_DIR/scripts"

run_as_user() {
  sudo -u "$REAL_USER" HOME="$REAL_HOME" "$@"
}

read_pkg_list() {
  local file="$1"
  [[ -f "$file" ]] || return 0
  sed -E 's/#.*$//; s/^[[:space:]]+//; s/[[:space:]]+$//' "$file" | grep -v '^$' || true
}

install_pacman_hook() {
  mkdir -p /etc/pacman.d/hooks
  sed -e "s|@USER@|$REAL_USER|g" -e "s|@SCRIPTS_DIR@|$SCRIPTS_DIR|g" \
    "$DOTFILES_DIR/system/pacman-hooks/99-arch-niri-sync.hook" > /etc/pacman.d/hooks/99-arch-niri-sync.hook
  chmod 644 /etc/pacman.d/hooks/99-arch-niri-sync.hook
}

install_system_modules() {
  echo "-> Installing system modules (net-trust, mic-led)..."
  [[ -f "$DOTFILES_DIR/system/net-trust/install.sh" ]] && SUDO_USER="$REAL_USER" bash "$DOTFILES_DIR/system/net-trust/install.sh"
  [[ -f "$DOTFILES_DIR/system/mic-led/install.sh" ]] && bash "$DOTFILES_DIR/system/mic-led/install.sh"
}

install_spicetify() {
  if ! command -v spicetify >/dev/null 2>&1 || [[ ! -d /opt/spotify ]]; then
    return 0
  fi
  echo "-> Configuring Spicetify..."
  chmod a+wr /opt/spotify
  chmod a+wr /opt/spotify/Apps -R
  run_as_user bash "$SCRIPTS_DIR/setup-spicetify" || true

  if [[ -f "$DOTFILES_DIR/system/pacman-hooks/98-spicetify-spotify.hook" ]]; then
    mkdir -p /etc/pacman.d/hooks
    sed -e "s|@USER@|$REAL_USER|g" -e "s|@HOME@|$REAL_HOME|g" -e "s|@SCRIPTS_DIR@|$SCRIPTS_DIR|g" \
      "$DOTFILES_DIR/system/pacman-hooks/98-spicetify-spotify.hook" \
      > /etc/pacman.d/hooks/98-spicetify-spotify.hook
    chmod 644 /etc/pacman.d/hooks/98-spicetify-spotify.hook
  fi
}

echo "============================================================"
echo "  neo-brutalism-desktop // dotfiles setup ($REAL_USER)"
echo "============================================================"

# Install official packages
mapfile -t PACMAN_PKGS < <(read_pkg_list "$PACKAGES_DIR/pacman.txt")
if [[ ${#PACMAN_PKGS[@]} -gt 0 ]]; then
  echo "-> [1/4] Installing pacman packages (${#PACMAN_PKGS[@]})..."
  pacman -Syu --needed --noconfirm "${PACMAN_PKGS[@]}"
fi

# Install paru if missing
if ! command -v paru &>/dev/null; then
  echo "-> [2/4] Installing paru from AUR..."
  pacman -S --needed --noconfirm base-devel git
  TMP_PARU="/tmp/paru-build-$REAL_USER"
  rm -rf "$TMP_PARU"
  run_as_user git clone https://aur.archlinux.org/paru.git "$TMP_PARU"
  (cd "$TMP_PARU" && run_as_user makepkg -si --noconfirm)
  rm -rf "$TMP_PARU"
fi

# Install AUR packages
mapfile -t PARU_PKGS < <(read_pkg_list "$PACKAGES_DIR/paru.txt")
if [[ ${#PARU_PKGS[@]} -gt 0 ]]; then
  echo "-> [3/4] Installing AUR packages (${#PARU_PKGS[@]})..."
  run_as_user paru -S --needed --noconfirm "${PARU_PKGS[@]}"
fi

# Link dotfiles and scripts
echo "-> [4/4] Linking dotfiles and scripts..."
run_as_user bash "$SCRIPTS_DIR/auto-stow"

install_pacman_hook
run_as_user bash "$SCRIPTS_DIR/sync-packages"
install_system_modules
install_spicetify

systemctl enable --now NetworkManager bluetooth power-profiles-daemon 2>/dev/null || true

echo "✓ Dotfiles setup completed."
