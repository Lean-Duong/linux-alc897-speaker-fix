# Fix: Realtek ALC897 speakers not recognized / no sound on Linux (blue 3.5mm jack)

![Hero](hero.png)

**English** | [Tiếng Việt](README.vi.md)

Guide to diagnosing and fixing a common desktop Linux issue (PipeWire + WirePlumber) where 2.0 speakers are plugged into the rear **blue 3.5mm jack (Line In)** and are not recognized / produce no sound.

## Symptoms

- 2.0 speakers connected to the rear 3.5mm jack, in the **blue** port area.
- On Windows the speakers work normally (the Realtek driver retasks the jack automatically).
- On Linux, the **external speakers are not recognized and produce no sound**; the default audio output goes to the HDMI/DisplayPort monitor instead.

## Hardware / environment

This fix applies to any desktop motherboard using a **Realtek ALC897** codec. Exact PCI addresses, card indices and kernel versions vary by machine.

| Component | Value |
|---|---|
| Onboard audio | HDA controller with Realtek **ALC897** codec |
| Codec | Realtek ALC897 — vendor ID `0x10ec0897` (subsystem ID wildcarded in the patch) |
| ALSA card | `card <N>` (`hw:<N>`) — usually `HD-Audio Generic` |
| GPU audio (optional) | HDMI/DisplayPort audio (often becomes the default sink) |
| Kernel | Linux with `snd-hda-intel` and `CONFIG_SND_HDA_PATCH_LOADER` |
| Audio server | PipeWire + WirePlumber (PulseAudio-compatible) |
| Speakers | 2.0 speakers, 3.5mm TRS plug, plugged into the rear blue Line In jack |

## Diagnosis

Check jack and card state (replace `<card>` with your ALSA card number):

```bash
cat /proc/asound/cards
aplay -l
pactl list short cards
pactl list short sinks
pactl get-default-sink
amixer -c <card> controls | grep -i jack
amixer -c <card> cget iface=CARD,name='Line Jack'       # blue jack
amixer -c <card> cget iface=CARD,name='Line Out Jack'   # green jack
```

Typical findings:

- `Line Jack = on` (something is plugged into the blue Line In jack)
- `Line Out Jack = off` (green Line Out jack is empty)
- `Front Headphone Jack = off`
- PipeWire card is only on profile `input:analog-stereo`; profile `output:analog-stereo` reports `available: no` because there is no Line Out.
- The default sink is `alsa_output.pci-*.hdmi-stereo` → audio is being sent to the monitor.
- `/proc/asound/card<card>/codec#0` shows the BIOS default pin configs:
  - `0x14` = Line Out (green)
  - `0x1a` = Line In (blue)
  - `0x1b` = Headphone Out (front)

=> **Root cause:** Linux does not retask the blue jack into Line Out like the Realtek driver on Windows. The speakers are plugged into an input, so they are not recognized as a playback device and produce no sound; the default output goes to the monitor over HDMI/DisplayPort.

## Fix

### 1. Retask the two jacks with HDA pin config (boot override)

Override the ALC897 pin configs:

- `0x1a` (blue jack) → `0x01014010` — Line Out (1/8" jack, assoc 1, seq 0)
- `0x14` (green jack) → `0x0181303f` — Line In

Create two files:

`/lib/firmware/hda-jack-retask.fw`
```
[codec]
0x10ec0897 0 0

[pincfg]
0x1a 0x01014010
0x14 0x0181303f
```

> The second value on the `[codec]` line is the subsystem ID. `0` is a wildcard: the subsystem check is skipped, so the patch works on any motherboard with an ALC897. To restrict it to one specific board, replace `0` with the value from `/sys/class/sound/hwC<card>D0/subsystem_id`.

`/etc/modprobe.d/hda-jack-retask.conf`
```
options snd-hda-intel patch=hda-jack-retask.fw,hda-jack-retask.fw,hda-jack-retask.fw,hda-jack-retask.fw
```

Files in this repo: [`firmware/hda-jack-retask.fw`](firmware/hda-jack-retask.fw), [`modprobe/hda-jack-retask.conf`](modprobe/hda-jack-retask.conf).

Install automatically:

```bash
sudo ./scripts/install-boot-override.sh
sudo reboot
```

After rebooting, verify:

```bash
journalctl -k -b | grep -i "patch firmware"
amixer -c <card> cget iface=CARD,name='Line Out Jack'   # -> on (blue jack)
cat /proc/asound/card<card>/codec#0 | grep -A2 "Node 0x1a"
```

The kernel log should report `line_outs=1 (0x1a/0x0/0x0/0x0/0x0)` and `Line=0x14`.

### 2. Set the analog speakers as the default output

```bash
./scripts/set-default-sink.sh
```

The script auto-detects the PCI analog sink and the ALC897 card index (override with `SINK=...` / `CARD=...` if needed). It will:

- set the card profile to `output:analog-stereo+input:analog-stereo`
- set the detected analog sink as the default output
- unmute `Master`, `Front`, `Headphone` on the ALC897 card and set volume to 85%
- move currently playing streams to the analog output

### 3. Stereo test

```bash
python3 scripts/make-stereo-test.py /tmp/stereo-test.wav
pw-play /tmp/stereo-test.wav
```

- 2 seconds of a low 440Hz tone on the **left** channel only
- 2 seconds of a high 880Hz tone on the **right** channel only
- repeated 5 times

If both tones are clearly audible, both speaker channels work normally.

## Revert

```bash
sudo ./scripts/uninstall-boot-override.sh
sudo reboot
```

Or manually:

```bash
sudo rm -f /lib/firmware/hda-jack-retask.fw /etc/modprobe.d/hda-jack-retask.conf
```

## Notes

- After retasking, the **blue jack is Line Out** and the **green jack is Line In**. Keep the speakers plugged into the blue jack; the green jack will no longer output sound.
- The change only applies to Linux (firmware patch + modprobe); Windows keeps using its own Realtek driver as before.
- PipeWire/WirePlumber default device state is stored in `~/.local/state/wireplumber/default-nodes` and `default-routes`.
