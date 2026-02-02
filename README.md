# Gaze

Gaze is a minimalist macOS menu bar application for mirroring and controlling your Android device. It acts as a lightweight wrapper around `scrcpy` and `adb`, creating a seamless and portable experience without requiring terminal commands.

## Features

- **Menu Bar Intergration**: lives quietly in your menu bar.
- **Wireless Mirroring**: easily connect to devices over TCP/IP.
- **Device Management**: save commonly used devices (IP/Serial) for one-click access.
- **Quick Controls**: access Power, Home, Back, and Volume controls directly from the device list.
- **Minimalist Window**: mirroring window is borderless and stays on top of other windows.
- **Portable**: the application bundles specifically patched versions of `scrcpy` and `adb`, allowing it to run on Macs without Homebrew dependencies.

## Installation

### Building from Source

Requirements:
- macOS 13.0+
- Xcode 14+ (for Swift 5.7+)
- Python 3 (for bundling script)
- Homebrew (to fetch initial dependencies for bundling)

1. Clone the repository:
   ```bash
   git clone https://github.com/royyanwicaksono/Gaze.git
   cd Gaze
   ```

2. Install dependencies (needed for the build script):
   ```bash
   brew install scrcpy adb ffmpeg libusb sdl2
   ```

3. Run the build script:
   ```bash
   ./scripts/create_bundle.sh
   ```

4. The application `Gaze.app` will be created in the root directory.

## Usage

1. Launch `Gaze.app`.
2. Click the menu bar icon.
3. Click the **Gear** icon to open settings.
4. Add your device:
   - **Name**: A label for your device (e.g., "Pixel 7").
   - **IP**: The local IP address (and port) of your Android device (e.g., `192.168.1.50:5555`).
5. Ensure your Android device has **Wireless Debugging** enabled or is running `adb tcpip 5555` via USB first.
6. Click the **Play** button next to your saved device in the list to start mirroring.
7. Click the **Stop** button or the stop icon to end the session.

### Moving the Window
The mirroring window is borderless. To move it, **Cmd + Click & Drag** anywhere on the window.

## Credits

This project relies heavily on the amazing work of the [Genymobile](https://github.com/Genymobile) team:

- [scrcpy](https://github.com/Genymobile/scrcpy)
- [adb](https://developer.android.com/studio/command-line/adb)
