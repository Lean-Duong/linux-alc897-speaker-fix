# Sửa lỗi loa Realtek ALC897 không được nhận / câm trên Linux (cổng 3.5mm xanh dương)

![Hero](hero.png)

[English](README.md) | **Tiếng Việt**

Hướng dẫn chẩn đoán và sửa lỗi loa trên máy tính để bàn Linux (PipeWire + WirePlumber) khi loa 2.0 cắm vào **cổng 3.5mm màu xanh dương (Line In)** ở sau thùng máy và không được nhận / không phát ra tiếng.

## Triệu chứng

- Loa 2.0 cắm cổng 3.5mm phía sau PC, vùng cổng màu **xanh dương**.
- Trên Windows loa vẫn kêu bình thường (driver Realtek tự đảo cổng).
- Trên Linux: **loa ngoài không được nhận và không phát ra tiếng**; âm thanh mặc định lại phát ra màn hình HDMI/DisplayPort.

## Phần cứng / môi trường

Cách sửa áp dụng cho mọi mainboard để bàn dùng codec **Realtek ALC897**. Địa chỉ PCI, số thứ tự card và phiên bản kernel có thể khác nhau tùy máy.

| Thành phần | Giá trị |
|---|---|
| Audio onboard | HDA controller với codec Realtek **ALC897** |
| Codec | Realtek ALC897 — vendor ID `0x10ec0897` (subsystem ID dùng wildcard trong patch) |
| Card ALSA | `card <N>` (`hw:<N>`) — thường là `HD-Audio Generic` |
| Audio GPU (tùy chọn) | HDMI/DisplayPort audio (thường trở thành sink mặc định) |
| Kernel | Linux có `snd-hda-intel` và `CONFIG_SND_HDA_PATCH_LOADER` |
| Audio server | PipeWire + WirePlumber (tương thích PulseAudio) |
| Loa | Loa 2.0, jack 3.5mm TRS, cắm cổng Line In (xanh dương) |

## Chẩn đoán

Kiểm tra trạng thái jack và card (thay `<card>` bằng số card ALSA của bạn):

```bash
cat /proc/asound/cards
aplay -l
pactl list short cards
pactl list short sinks
pactl get-default-sink
amixer -c <card> controls | grep -i jack
amixer -c <card> cget iface=CARD,name='Line Jack'       # cổng xanh dương
amixer -c <card> cget iface=CARD,name='Line Out Jack'   # cổng xanh lá
```

Kết quả thường gặp:

- `Line Jack = on` (có thiết bị cắm ở cổng xanh dương — Line In)
- `Line Out Jack = off` (cổng xanh lá — Line Out — bỏ trống)
- `Front Headphone Jack = off`
- Card PipeWire chỉ ở profile `input:analog-stereo`; profile `output:analog-stereo` báo `available: no` vì không có Line Out.
- Sink mặc định là `alsa_output.pci-*.hdmi-stereo` → âm thanh đẩy ra màn hình.
- `/proc/asound/card<card>/codec#0` cho thấy pin mặc định từ BIOS:
  - `0x14` = Line Out (xanh lá)
  - `0x1a` = Line In (xanh dương)
  - `0x1b` = Headphone Out (trước máy)

=> **Nguyên nhân:** Linux không tự đảo (retask) cổng xanh dương thành Line Out như driver Realtek trên Windows. Loa đang cắm vào đầu vào (Line In) nên không được nhận là thiết bị phát và không phát ra tiếng; âm thanh mặc định lại đi ra HDMI/DisplayPort của màn hình.

## Cách sửa

### 1. Đảo chức năng 2 cổng bằng HDA pin config (boot override)

Ghi đè pin config của codec ALC897:

- `0x1a` (cổng xanh dương) → `0x01014010` — Line Out (jack 1/8", assoc 1, seq 0)
- `0x14` (cổng xanh lá) → `0x0181303f` — Line In

Tạo 2 file:

`/lib/firmware/hda-jack-retask.fw`
```
[codec]
0x10ec0897 0 0

[pincfg]
0x1a 0x01014010
0x14 0x0181303f
```

> Giá trị thứ hai trên dòng `[codec]` là subsystem ID. `0` là wildcard: bỏ qua kiểm tra subsystem, nên patch chạy được trên mọi mainboard dùng ALC897. Muốn giới hạn cho đúng một bo mạch, thay `0` bằng giá trị đọc từ `/sys/class/sound/hwC<card>D0/subsystem_id`.

`/etc/modprobe.d/hda-jack-retask.conf`
```
options snd-hda-intel patch=hda-jack-retask.fw,hda-jack-retask.fw,hda-jack-retask.fw,hda-jack-retask.fw
```

File trong repo: [`firmware/hda-jack-retask.fw`](firmware/hda-jack-retask.fw), [`modprobe/hda-jack-retask.conf`](modprobe/hda-jack-retask.conf).

Cài tự động:

```bash
sudo ./scripts/install-boot-override.sh
sudo reboot
```

Sau khi khởi động lại, kiểm tra:

```bash
journalctl -k -b | grep -i "patch firmware"
amixer -c <card> cget iface=CARD,name='Line Out Jack'   # -> on (cổng xanh dương)
cat /proc/asound/card<card>/codec#0 | grep -A2 "Node 0x1a"
```

Log kernel sẽ báo `line_outs=1 (0x1a/0x0/0x0/0x0/0x0)` và `Line=0x14`.

### 2. Đặt đầu ra mặc định là loa analog

```bash
./scripts/set-default-sink.sh
```

Script tự dò sink analog PCI và số card ALC897 (có thể ghi đè bằng `SINK=...` / `CARD=...`). Script sẽ:

- đặt card profile `output:analog-stereo+input:analog-stereo`
- đặt sink analog vừa dò làm đầu ra mặc định
- mở khóa `Master`, `Front`, `Headphone` trên card ALC897 và đặt volume 85%
- chuyển các stream đang phát sang loa analog

### 3. Kiểm tra stereo

```bash
python3 scripts/make-stereo-test.py /tmp/stereo-test.wav
pw-play /tmp/stereo-test.wav
```

- 2 giây âm trầm 440Hz chỉ ở kênh **trái**
- 2 giây âm cao 880Hz chỉ ở kênh **phải**
- lặp lại 5 lần

Nếu nghe rõ cả hai âm thì cả 2 kênh loa hoạt động bình thường.

## Hoàn tác

```bash
sudo ./scripts/uninstall-boot-override.sh
sudo reboot
```

Hoặc xóa thủ công:

```bash
sudo rm -f /lib/firmware/hda-jack-retask.fw /etc/modprobe.d/hda-jack-retask.conf
```

## Lưu ý

- Sau khi retask, **cổng xanh dương là Line Out** và **cổng xanh lá là Line In**. Giữ loa cắm cổng xanh dương; nếu cắm sang cổng xanh lá sẽ không có tiếng.
- Thay đổi chỉ áp dụng cho Linux (firmware patch + modprobe); Windows vẫn dùng driver Realtek riêng như cũ.
- Trạng thái thiết bị mặc định của PipeWire/WirePlumber được lưu trong `~/.local/state/wireplumber/default-nodes` và `default-routes`.
