#!/bin/sh
# Remove the ALC897 boot override (run as root: sudo ./scripts/uninstall-boot-override.sh)
set -e

if [ "$(id -u)" -ne 0 ]; then
  echo "Please run as root (sudo)." >&2
  exit 1
fi

rm -f /lib/firmware/hda-jack-retask.fw /etc/modprobe.d/hda-jack-retask.conf
echo "Boot override removed. Reboot to restore the BIOS default pin configuration."
