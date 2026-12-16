# AJAZZ AK820 Pro USB protocol

Recovered from the AJAZZ Windows driver v1.0.0.5 (`DeviceDriver.exe`, decompiled with Ghidra) and AJAZZ's `TFTTimeSync.app`, cross-checked with [gusleig/ajazz-ak820-pro-mac](https://github.com/gusleig/ajazz-ak820-pro-mac). Function addresses refer to `DeviceDriver.exe` v1.0.0.5.

Status labels: **confirmed** = tested on hardware from macOS; **decoded** = read from the driver, not yet tested.

## Device

| Mode | VID:PID | Interface used |
|---|---|---|
| USB cable | `0C45:8009` or `0C45:800A` | vendor interfaces below |
| 2.4 GHz dongle | `0C45:FDFD` | `MI_03`, usage page `0xFF60` (different framing, see end) |
| Bluetooth LE | `0C45:FEFE` ("AK820 5.1-3") | none: no configuration channel |

macOS keeps the keyboard and consumer interfaces for itself. The two vendor interfaces on the wired keyboard can be opened from user space:

| Interface | Usage page | Reports | Role |
|---|---|---|---|
| 3 | `0xFF13` | 64 B input, output, feature | commands |
| 2 | `0xFF68` | 64 B input, 4096 B output | bulk data (screen) |

All reports are unnumbered (report ID `0x00`).

## Command channel (`0xFF13`)

- Send a 64-byte packet with SET_FEATURE, wait 35 ms (`cmd_delaytime` in `rgb-keyboard.xml`), then read GET_FEATURE (64 B) as a handshake.
- Control packet: `[0]=04 [1]=command [2]=b2 [8]=b8`, rest zero.

| Command | Meaning |
|---|---|
| `18` | start transaction |
| `02` | commit |
| `F0` | save / finish |
| `28` | clock preamble (`b8=01`) |
| `13` | lighting mode preamble (`b8=01`) |
| `17` | sleep preamble (`b2=01 b8=01`) |
| `72` | screen upload preamble |
| `11` / `27` | key table, base / Fn layer |
| `23` | saved per-key colour table |
| `19` / `15` | macro upload |
| `20` | live per-key frame |
| `F5` | read back per-key colours |

### Clock (confirmed)

`04 18` → `04 28 [8]=01` → data → `04 F0` (TFTTimeSync ends with `04 02` instead; both work).

Data: `00 01 5A YY MM DD hh mm ss 00 DOW`, `[62]=AA [63]=55`. `YY` = year - 2000, `DOW` 1 = Monday ... 7 = Sunday.

### Lighting mode (confirmed)

`04 18` → `04 13 [8]=01` → data → `04 F0`.

Data: `[0]=mode [1..3]=R G B [8]=rainbow [9]=brightness 0-5 [10]=speed 0-5 [11]=direction [14]=55 [15]=AA`.

Modes `00`-`13`: off, static, single on, single off, glittering, falling, colourful, breath, spectrum, outward, scrolling, rolling, rotating, explode, launch, ripples, flowing, pulsating, tilt, shuttle. Directions: 0 left, 1 down, 2 up, 3 right. Mode `80` = custom per-key colours. "Off" is sent as single-on with brightness 0, "static" as breath with speed 0.

### Sleep timer (confirmed by gusleig)

`04 18` → `04 17 [2]=01 [8]=01` → data `[8]=code [62]=AA [63]=55`. Codes: 0 never, 1 = 1 min, 2 = 5 min, 3 = 30 min.

## Screen upload (confirmed, fcn `0x422980`)

1. feature `04 18`
2. feature `04 72 <slot> 00 00 00 00 00 <n_lo> <n_hi>`: slot = 1, n = number of 4 KB chunks
3. n times: output report on `0xFF68` = 4096 bytes, then **wait for the keyboard's 64-byte input report** before the next chunk (the driver allows 300 ms)
4. feature `04 02`

Data blob, padded with `FF` to a multiple of 4096:

| Offset | Content |
|---|---|
| 0 | frame count (1-140) |
| 1 + i | frame i delay in ms / 2 |
| 256 + i x 32768 | frame i: 128 x 128 pixels, RGB565 little-endian |

A still image is 9 chunks. Sending chunks without waiting for the reply makes the keyboard stop partway while the host reports success.

Limits used by the driver's editor: up to 140 frames, 30-500 ms per frame.

## Live per-key colours (decoded, fcn `0x427e10` / `0x4329e0`)

Never saved to the keyboard's memory; used by the driver for music mode and real-time lighting. Fast sender (fcn `0x44f0c0`): 5 ms gaps, data reports 2 ms apart.

`04 20 [8]=08` → 512 bytes as 8 feature reports → `04 02`.

Data: sequential 4-byte entries `[index, R, G, B]`, up to 128 keys, rest zero. `index` = `light_index` from `rgb-keyboard.xml`. If a control packet's readback has byte 3 = `FF`, the driver sends it again.

## Saved per-key colours (decoded, fcn `0x44b900` + `0x44ba10`)

1. Lighting mode packet with `[0]=80` (custom) and `[9]=brightness`, inside `18` / `13` / `02` / `F0`.
2. `04 18` → `04 23 [8]=09` → 576-byte table → `04 02` → `04 F0`.

Table: `[index, R, G, B]` at offset `index x 4`; bytes 574-575 = `AA 55`.

## Key remapping and Fn layer (decoded, fcn `0x418420`)

`04 18` → `04 11 [8]=09` (base layer) or `04 27 [8]=09` (Fn layer) → 576-byte table (9 x 64) → `04 02` → `04 F0`.

The whole table is sent each time. 4 bytes per key at offset `index x 4`; an all-zero entry keeps the key's default. Bytes 574-575 = `AA 55`.

| Entry | Meaning |
|---|---|
| `02 mods usage 00` | keyboard key with HID modifier bitmask (modifier only: `02 mask 00 00`) |
| `03 lo hi 00` | consumer usage, e.g. `CD` play/pause, `B5` next, `B6` previous, `B7` stop, `E9` volume up, `EA` volume down, `E2` mute |
| `01 xx btn 00` | mouse: `01 01` left, `01 02`, `01 03`, `01 04` buttons, `01 08` / `01 10` back / forward, `03 01` / `03 FF` wheel |
| `06 macro mode count` | run macro number `macro`, repeat mode and count |
| `05 02 param 00` | special function (lighting / Fn) |
| `05 03 00 00` | likely disable key |

Shortcut examples from the driver: Win+D `02 08 07`, Win+E `02 08 08`, Win+L `02 08 0F`, Ctrl+W `02 01 1A`, Alt+Tab `02 04 2B`, Ctrl+C / V / X `02 01 06` / `19` / `1B`.

## Macros (decoded, fcn `0x42d6f0`)

`04 19` → `04 15 [8]=N` → 30 ms → N x 64 bytes → 30 ms → `04 02`.

| Offset | Content |
|---|---|
| `000`-`18F` | index: 100 macros x 4 bytes, u16 little-endian offset of the macro's block, or `FF FF FF FF` if empty |
| block | u16 event count, 6 bytes padding, then 4-byte events |
| last 2 bytes of the last packet | `AA 55` |

| Event | Bytes |
|---|---|
| key down | `00 00 usage B0` |
| key up | `00 00 usage 30` |
| mouse button down | `00 00 btn 90` (btn 1, 4, 2) |
| mouse button up | `00 00 btn 10` |
| delay | `lo hi 00 50` (ms, minimum 10) |

## Music rhythm (decoded, fcn `0x4333e0`)

The keyboard does not analyse audio. The driver captures the computer's audio output (WASAPI loopback), computes a spectrum grid, colours each key and streams the result through the live per-key channel on a timer. Over the 2.4 GHz dongle it sends 32 column heights instead (fcn `0x432c20`).

## Bluetooth (tested, no channel)

- The BLE HID descriptor has only input reports plus the 3-bit LED output report: no feature or vendor output reports.
- GATT services: Device Information (`180A`), Battery (`180F`), Scan Parameters (`1813`) and a vendor service `FEE0` / `FEE1` (read, write, write without response, no notify).
- Writes to `FEE1` are accepted but had no effect in every framing tried (USB 64-byte, dongle 32/33-byte, with and without a leading `00`), and reads are always empty.
- Battery level is available from the standard Battery service.

## 2.4 GHz dongle (decoded, not supported)

Fcn `0x44f5f0`: 33-byte output reports (`00` + 32 bytes), checksum = byte sum stored at byte 32, the keyboard echoes the first bytes. Examples: battery query `20 01`, time `0C 10 00 00 <slot> 5A YY MM DD hh mm ss 00 DOW` with `AA 55` at bytes 17-18 of the payload.
