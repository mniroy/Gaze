# MenuBarScrcpy

A macOS Menu Bar application to control Scrcpy.

## Features
- Lives in the Menu Bar (Agent app).
- Connects to Android devices via Wired or Wireless (TCP/IP) ADB.
- Refreshes ADB connection.
- Modern SwiftUI Interface.

## Prerequisites
You must have `scrcpy` and `adb` installed.
```bash
brew install scrcpy android-platform-tools
```

## How to Build and Run
1. Run the build script:
   ```bash
   ./scripts/create_bundle.sh
   ```
   *This script tries to find `scrcpy` and `adb` on your system and bundle them into the app.*
2. The output `MenuBarScrcpy.app` will be standalone (mostly).
3. If the script fails to find scrcpy, ensure it is installed via `brew install scrcpy`.

## Features
- **Standalone**: Can bundle `scrcpy` and `adb` for use on machines without Homebrew.
- **Wireless First**: Defaults to TCP/IP connection.

- For wireless connections, connect your device via USB first, then enable Wireless mode in the app (or run `adb tcpip 5555` manually if needed).
