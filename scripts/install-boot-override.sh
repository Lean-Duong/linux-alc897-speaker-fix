#!/bin/sh
# Install the ALC897 boot override (run as root: sudo ./scripts/install-boot-override.sh)
set -e

if [ "$(id -u)" -ne 0 ]; then
  echo "Please run as root (sudo)." >&2
  exit 1
fi

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)

install -Dm644 "$REPO_DIR/firmware/hda-jack-retask.fw" /lib/firmware/hda-jack-retask.fw
install -Dm644 "$REPO_DIR/modprobe/hda-jack-retask.conf" /etc/modprobe.d/hda-jack-retask.conf

echo "Installed:"
echo "  /lib/firmware/hda-jack-retask.fw"
echo "  /etc/modprobe.d/hda-jack-retask.conf"
echo "Reboot to apply."
