#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "✗ Run with sudo: sudo bash $0" >&2
  exit 1
fi

if [[ ! -d /sys/firmware/efi ]]; then
  echo "✗ UEFI firmware not detected. This installer supports UEFI systems only." >&2
  exit 1
fi

echo "-> Installing Limine and efibootmgr..."
pacman -S --needed --noconfirm limine efibootmgr

# Detect mounted EFI System Partition (vfat)
ESP=""
for mount_point in /boot /efi /boot/efi; do
  if [[ "$(findmnt -n -o FSTYPE "$mount_point" 2>/dev/null || true)" == "vfat" ]]; then
    ESP="$mount_point"
    break
  fi
done

if [[ -z "$ESP" ]]; then
  echo "✗ Could not find a mounted vfat EFI partition at /boot, /efi, or /boot/efi." >&2
  exit 1
fi

ESP_DEV="$(findmnt -n -o SOURCE "$ESP")"
ESP_DISK="/dev/$(lsblk -ndo PKNAME "$ESP_DEV")"
ESP_PART="$(lsblk -ndo PARTN "$ESP_DEV")"

# Deploy Limine UEFI binary
mkdir -p "$ESP/EFI/limine" "$ESP/limine"
cp /usr/share/limine/BOOTX64.EFI "$ESP/EFI/limine/BOOTX64.EFI"

# Copy kernel and initramfs into ESP if /boot is not the ESP
if [[ "$ESP" == "/boot" ]]; then
  BOOT_PREFIX="boot():"
else
  cp -f /boot/vmlinuz-linux "$ESP/limine/vmlinuz-linux"
  cp -f /boot/initramfs-linux.img "$ESP/limine/initramfs-linux.img"
  [[ -f /boot/initramfs-linux-fallback.img ]] && cp -f /boot/initramfs-linux-fallback.img "$ESP/limine/initramfs-linux-fallback.img"
  BOOT_PREFIX="boot():/limine"

  # Keep ESP kernel copies synced on linux updates
  mkdir -p /etc/pacman.d/hooks
  cat <<HOOK_EOF >| /etc/pacman.d/hooks/99-limine-sync.hook
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = linux
Target = limine

[Action]
Description = Syncing kernel, initramfs, and Limine EFI binary to $ESP...
When = PostTransaction
Exec = /usr/bin/bash -c 'cp -f /usr/share/limine/BOOTX64.EFI "$ESP/EFI/limine/BOOTX64.EFI"; cp -f /boot/vmlinuz-linux "$ESP/limine/vmlinuz-linux"; cp -f /boot/initramfs-linux.img "$ESP/limine/initramfs-linux.img"; [ -f /boot/initramfs-linux-fallback.img ] && cp -f /boot/initramfs-linux-fallback.img "$ESP/limine/initramfs-linux-fallback.img" || true'
HOOK_EOF
fi

# Build clean kernel cmdline from current boot (strip GRUB/Plymouth flags)
CLEAN_CMDLINE="$(
  python3 - <<'PY'
from pathlib import Path
tokens = Path("/proc/cmdline").read_text().strip().split()
cleaned = [
    t for t in tokens
    if not t.startswith(("BOOT_IMAGE=", "initrd=", "plymouth."))
    and t != "splash"
]
print(" ".join(cleaned))
PY
)"

# Generate base limine.conf without custom theming
cat <<CONF_EOF >| "$ESP/limine/limine.conf"
timeout: 3

/Arch Linux
    protocol: linux
    path: ${BOOT_PREFIX}/vmlinuz-linux
    cmdline: ${CLEAN_CMDLINE}
    module_path: ${BOOT_PREFIX}/initramfs-linux.img
CONF_EOF

if [[ -f /boot/initramfs-linux-fallback.img ]]; then
  cat <<FALLBACK_EOF >> "$ESP/limine/limine.conf"

/Arch Linux (fallback)
    protocol: linux
    path: ${BOOT_PREFIX}/vmlinuz-linux
    cmdline: ${CLEAN_CMDLINE}
    module_path: ${BOOT_PREFIX}/initramfs-linux-fallback.img
FALLBACK_EOF
fi

# Register UEFI entry if missing and prioritize Limine
if ! grep -qi '\\EFI\\limine\\BOOTX64.EFI' < <(efibootmgr -v 2>/dev/null); then
  efibootmgr --create \
    --disk "$ESP_DISK" \
    --part "$ESP_PART" \
    --label "Limine" \
    --loader '\EFI\limine\BOOTX64.EFI' \
    --unicode >/dev/null
fi

echo "✓ Limine installed on $ESP ($ESP_DEV) and base limine.conf generated."
