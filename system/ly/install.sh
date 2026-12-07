#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "✗ Run with sudo: sudo bash $0" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "-> Installing and configuring Ly display manager..."
pacman -S --needed --noconfirm ly

# Backup existing config once and install our own config.ini
mkdir -p /etc/ly
if [[ -f /etc/ly/config.ini && ! -f /etc/ly/config.ini.bak ]]; then
  cp /etc/ly/config.ini /etc/ly/config.ini.bak
fi
install -o root -g root -m 644 "$SCRIPT_DIR/config.ini" /etc/ly/config.ini

# Disable conflicting display managers if present
systemctl disable greetd.service sddm.service gdm.service lightdm.service 2>/dev/null || true

# Enable the unit variant provided by Arch's ly package
if grep -q 'ly@.service' < <(systemctl list-unit-files 'ly@.service' 2>/dev/null); then
  systemctl disable getty@tty2.service 2>/dev/null || true
  systemctl enable ly@tty2.service
else
  systemctl disable getty@tty2.service 2>/dev/null || true
  systemctl enable ly.service
fi

echo "✓ Ly display manager configured."
