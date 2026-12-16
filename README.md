# AK820 Pro for macOS

A native macOS app for the **AJAZZ AK820 Pro** keyboard (tri-mode, 0.85" colour screen, RGB). AJAZZ only ships a Windows driver; this app talks to the keyboard directly over USB from a Mac, with no Windows, no virtual machine and no kernel extension.

Everything the app sends to the keyboard was recovered by reverse engineering AJAZZ's own software:

- **AJAZZ AK820 Pro Windows driver v1.0.0.5** (`DeviceDriver.exe`), decompiled with Ghidra
- **TFTTimeSync.app**, AJAZZ's small macOS clock-sync tool for a related model
- cross-checked with [gusleig/ajazz-ak820-pro-mac](https://github.com/gusleig/ajazz-ak820-pro-mac) (MIT), which first showed that the configuration interface is reachable from macOS

The full packet-level protocol is in [docs/PROTOCOL.md](docs/PROTOCOL.md).

> Not affiliated with AJAZZ. Use at your own risk; settings are written to the keyboard's own memory.

## What the Windows driver can do

The AJAZZ driver (v1.0.0.5) offers:

- Lighting: 20 effects, colour, brightness, speed, direction
- Per-key custom lighting and real-time lighting
- Music rhythm lighting (reacts to the computer's audio)
- TFT screen: upload images and GIFs (128 x 128, up to 140 frames), clock sync
- Key remapping (base layer and Fn layer): keys, media keys, mouse buttons, shortcuts, macros
- Macro recorder (up to 100 macros, key and mouse events with delays)
- Sleep timer, key response time, Fn switch, Windows key lock
- Keyboard reset, factory reset, firmware update

## What this app does

### Change on the keyboard (USB cable)

| Area | What you can change | Status |
|---|---|---|
| **Clock** | Sync to the Mac, set any date and time, auto-sync on plug-in, after wake, hourly | Working |
| **Lighting** | 20 effects, colour (presets or picker), rainbow, brightness 0-5, speed 0-5, direction | Working |
| **Lights on / off** | Toggle from the app, menu bar, hotkey or Shortcuts | Working |
| **Screen: image / GIF** | Upload PNG, JPG or GIF with an animated preview; files outside the limits are rejected | Working |
| **Screen: info card** | Dashboard (time, date, connection, battery, Caps Lock), CPU and RAM, now playing with album art, weather | Working (uses the screen upload) |
| **Sleep timer** | Never, 1, 5 or 30 minutes | Working |
| **Music mode** | Equaliser bars from the Mac's audio: Spectrum, My colour, Pulse | New, testing |
| **Caps Lock indicator** | Caps key lights white while Caps Lock is on | New, testing |
| **Key remapping, Fn layer** | Decoded, editor not built yet | Planned |
| **Macros** | Decoded, recorder not built yet | Planned |
| **Saved per-key colours** | Decoded, editor not built yet | Planned |

Music mode and the Caps indicator use the keyboard's live per-key channel, which is never saved to the keyboard's memory.

### App features

- **Profiles**: save lighting setups, apply them in one click, export to a JSON file anywhere, import files
- **Automation**:
  - lights off when the Mac locks, back on when it unlocks
  - lighting profile per app (switches when the app in front changes)
  - night mode (dim or off between chosen hours)
  - status colours: green while the camera or microphone is in use, red otherwise
- **Battery**: coloured ring (green, yellow, red) and a low-battery notification at 20 %, read over Bluetooth
- **Launch at login** (on by default, can be turned off)
- **Global hotkeys**:

  | Keys | Action |
  |---|---|
  | ⌃⌥L | Lights on / off |
  | ⌃⌥P | Next profile |
  | ⌃⌥S | Sync clock |
  | ⌃⌥N | Night mode on / off |

- **Shortcuts app and Terminal**: `ak820://` links, for example in a Shortcuts "Open URLs" action or with `open "ak820://sync"`

  | Link | Action |
  |---|---|
  | `ak820://sync` | Sync the clock |
  | `ak820://lights/on`, `/off`, `/toggle` | Lights |
  | `ak820://profile/NAME`, `ak820://profile/next` | Apply a profile |
  | `ak820://night/on`, `/off` | Night mode |
  | `ak820://info` | Refresh the info screen |

- **Activity log**: every command sent, connection events and errors, exportable as a text file
- **Menu bar item** with status, battery and quick actions

## Connection modes

| Mode | Settings | Battery level |
|---|---|---|
| USB cable, switch on wired | All features | Not reported |
| Bluetooth | Not possible: the keyboard exposes no configuration channel over Bluetooth | Yes |
| 2.4 GHz dongle | Not supported yet (uses a different packet format) | No |

Settings are stored on the keyboard, so you can configure over the cable and then go back to Bluetooth.

## Requirements

- macOS 13 Ventura or later, Apple Silicon or Intel
- Xcode Command Line Tools (`xcode-select --install`)
- AJAZZ AK820 Pro (USB IDs `0C45:8009` / `0C45:800A`)

## Build and run

```
git clone <this repo>
cd AK820App
./build.sh
cp -R "build/AK820 Pro.app" /Applications/
open "/Applications/AK820 Pro.app"
```

`build.sh` builds a release binary with Swift Package Manager, wraps it in an app bundle and signs it ad hoc.

### Permissions macOS may ask for

| Permission | Used for |
|---|---|
| Bluetooth | Battery level |
| Screen Recording | Music mode (this is how macOS lets apps capture system audio) |
| Automation (Music, Spotify) | Now-playing card on the screen |
| Notifications | Low-battery alert |
| Login Items | Launch at login |

## Project layout

| File | Purpose |
|---|---|
| `Protocol.swift` | Packet layouts |
| `KeyboardHID.swift` | IOKit HID transport (vendor interfaces `0xFF13` and `0xFF68`) |
| `KeyLayout.swift` | The 81 keys, indices and positions, from the driver's `rgb-keyboard.xml` |
| `LiveFrames.swift` | Live per-key frames (music, Caps indicator, test) |
| `AudioCapture.swift` | System audio capture and spectrum (ScreenCaptureKit, Accelerate) |
| `ScreenImage.swift` | Image / GIF validation and conversion to the screen format |
| `InfoScreen.swift` | Info cards (dashboard, system stats, now playing, weather) |
| `BLEMonitor.swift` | Battery over Bluetooth |
| `MediaMonitor.swift` | Camera and microphone in-use detection |
| `HotKeys.swift` | Global hotkeys |
| `Keyboard.swift` | App state, automations, profiles, log |
| `Theme.swift`, `ContentView.swift`, `AK820App.swift` | User interface |

## Credits

- Protocol recovered from AJAZZ's Windows driver and TFTTimeSync.app
- [gusleig/ajazz-ak820-pro-mac](https://github.com/gusleig/ajazz-ak820-pro-mac) for the first working macOS framing
- Community projects referenced there: gohv/EPOMAKER-Ajazz-AK820-Pro, TaxMachine/ajazz-keyboard-software-linux, Aiacos/ajazz-control-center
- Weather from [Open-Meteo](https://open-meteo.com)
