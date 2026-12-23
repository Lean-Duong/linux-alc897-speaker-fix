#!/bin/sh
# Set the PCI analog output (ALC897) as the default sink.
# Run as a regular user. Auto-detects the sink/card; override with SINK=... CARD=...
set -e

if [ -z "$SINK" ]; then
  SINK=$(pactl list short sinks | awk '$2 ~ /^alsa_output\.pci-.*\.analog-stereo$/ {print $2; exit}')
fi
if [ -z "$SINK" ]; then
  echo "No PCI analog sink found. Check 'pactl list short sinks' and set SINK=..." >&2
  exit 1
fi

if [ -z "$CARD" ]; then
  CARD=$(printf '%s\n' "$SINK" | sed -E 's/^alsa_output\.(.*)\.analog-stereo$/alsa_card.\1/')
fi

pactl set-card-profile "$CARD" output:analog-stereo+input:analog-stereo
pactl set-default-sink "$SINK"
pactl set-sink-mute "$SINK" 0
pactl set-sink-volume "$SINK" 85%

# Unmute the ALSA mixer on the card that exposes a Realtek ALC897 codec
for codec in /proc/asound/card*/codec#*; do
  [ -f "$codec" ] || continue
  if grep -q "Realtek ALC897" "$codec" 2>/dev/null; then
    idx=$(printf '%s\n' "$codec" | sed -E 's#^/proc/asound/card([0-9]+)/.*#\1#')
    if command -v amixer >/dev/null 2>&1; then
      amixer -c "$idx" sset Master 100% unmute >/dev/null 2>&1 || true
      amixer -c "$idx" sset Front 100% unmute >/dev/null 2>&1 || true
      amixer -c "$idx" sset Headphone 100% unmute >/dev/null 2>&1 || true
    fi
    break
  fi
done

# Move currently playing streams to the analog sink
SINK_ID=$(pactl list short sinks | awk -v s="$SINK" '$2==s {print $1; exit}')
if [ -n "$SINK_ID" ]; then
  for id in $(pactl list short sink-inputs | awk '{print $1}'); do
    pactl move-sink-input "$id" "$SINK_ID" 2>/dev/null || true
  done
fi

echo "Default output set to: $SINK"
