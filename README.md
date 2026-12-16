# AK820 Pro for macOS

Native SwiftUI app for the AJAZZ AK820 Pro. Requires macOS 13+ and the Xcode command line tools.

## Build and run

```
./build.sh
open "build/AK820 Pro.app"
```

## Features

| Feature | Connection | Status |
|---|---|---|
| Clock sync (manual and on plug-in) | USB cable | protocol confirmed |
| Lighting: 20 effects, colour, rainbow, brightness, speed, direction | USB cable | protocol confirmed |
| Sleep timer | USB cable | protocol confirmed |
| Screen image / GIF upload | USB cable | experimental, untested |
| Profiles, per-app lighting, lights off on lock | USB cable | uses lighting command |
| Battery level | Bluetooth | standard battery service |
| Menu bar item | any | |

The keyboard only accepts settings over the USB cable with its switch set to wired.

## Files

- `Protocol.swift`: packet layouts
- `KeyboardHID.swift`: IOKit HID transport (interfaces 0xFF13 and 0xFF68)
- `BLEMonitor.swift`: battery over Bluetooth
- `ScreenImage.swift`: image/GIF to RGB565 screen blob
- `Keyboard.swift`: app state, automations, persistence
- `Theme.swift`, `ContentView.swift`, `AK820App.swift`: UI
