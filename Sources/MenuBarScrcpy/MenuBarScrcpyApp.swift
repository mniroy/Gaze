import MenuBarScrcpyCore
import SwiftUI

@main
struct MenuBarScrcpyApp: App {
    @StateObject private var manager = ScrcpyManager()
    @StateObject private var deviceStore = DeviceStore()

    var body: some Scene {
        MenuBarExtra("Gaze", systemImage: "iphone") {
            ContentView(manager: manager, deviceStore: deviceStore)
                .frame(width: 290, height: 420)
        }
        .menuBarExtraStyle(.window)
    }
}

struct ContentView: View {
    @ObservedObject var manager: ScrcpyManager
    @ObservedObject var deviceStore: DeviceStore
    @State private var showSettings = false

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            if showSettings {
                SettingsView(store: deviceStore, manager: manager, showSettings: $showSettings)
                    .transition(.move(edge: .trailing))
            } else {
                MainListView(manager: manager, store: deviceStore, showSettings: $showSettings)
                    .transition(.move(edge: .leading))
            }
        }
        .onAppear {
            manager.scanDevices()
        }
    }
}

struct MainListView: View {
    @ObservedObject var manager: ScrcpyManager
    @ObservedObject var store: DeviceStore
    @Binding var showSettings: Bool

    @State private var quickIP = ""

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Text("Devices")
                    .font(.headline)
                    .foregroundColor(.secondary)

                Spacer()

                if manager.isConnecting {
                    HStack(spacing: 4) {
                        ProgressView()
                            .scaleEffect(0.6)
                        Text("Connecting")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                } else if manager.isRunning {
                    Label("Running", systemImage: "circle.fill")
                        .font(.caption2)
                        .foregroundColor(.green)
                }

                Button(action: { manager.refreshConnection() }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .rotationEffect(.degrees(manager.isScanning ? 360 : 0))
                }
                .buttonStyle(.plain)
                .help("Reconnect & scan ADB / mDNS devices")
            }
            .padding(.horizontal)
            .padding(.top, 12)
            .padding(.bottom, 8)

            // Error or Status Banner
            if let error = manager.errorMessage {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.yellow)
                        .font(.caption)
                    Text(error)
                        .font(.caption2)
                        .foregroundColor(.primary)
                        .lineLimit(3)
                    Spacer()
                    Button(action: { manager.errorMessage = nil }) {
                        Image(systemName: "xmark")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(8)
                .background(Color.red.opacity(0.2))
                .cornerRadius(6)
                .padding(.horizontal)
                .padding(.bottom, 6)
            } else if let status = manager.statusMessage {
                HStack(spacing: 6) {
                    Text(status)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.bottom, 6)
            }

            // Quick Wireless Connect
            HStack(spacing: 6) {
                TextField("IP:Port (e.g. 192.168.1.50:5555)", text: $quickIP)
                    .textFieldStyle(.plain)
                    .font(.caption)
                    .padding(6)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(6)
                    .onSubmit {
                        connectQuickIP()
                    }

                Button(action: connectQuickIP) {
                    Image(systemName: "play.fill")
                        .font(.caption)
                        .foregroundColor(.white)
                        .padding(7)
                        .background(Color.blue.opacity(quickIP.trimmingCharacters(in: .whitespaces).isEmpty ? 0.3 : 0.85))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .disabled(quickIP.trimmingCharacters(in: .whitespaces).isEmpty || manager.isRunning || manager.isConnecting)
            }
            .padding(.horizontal)
            .padding(.bottom, 8)

            // Saved & Discovered Devices List
            ScrollView {
                VStack(spacing: 8) {
                    if store.devices.isEmpty {
                        Text("No saved devices")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.top, 12)
                    }

                    ForEach(store.devices) { device in
                        DeviceRow(device: device, manager: manager, preferences: store.preferences)
                    }

                    // Discovered ADB / mDNS Devices
                    let unsavedADB = manager.discoveredDevices.filter { discovered in
                        !store.devices.contains { $0.ipAddress == discovered.serial }
                    }
                    let unsavedMDNS = manager.mdnsServices.filter { svc in
                        !store.devices.contains { $0.ipAddress == svc.address }
                            && !unsavedADB.contains { $0.serial == svc.address }
                    }

                    if !unsavedADB.isEmpty || !unsavedMDNS.isEmpty {
                        Divider().padding(.vertical, 4)
                        HStack {
                            Text("Discovered")
                                .font(.caption2)
                                .textCase(.uppercase)
                                .foregroundColor(.secondary)
                            Spacer()
                        }

                        ForEach(unsavedADB) { dev in
                            DiscoveredDeviceRow(
                                title: dev.model ?? (dev.isWireless ? "Wireless Device" : "USB Device"),
                                address: dev.serial,
                                badge: dev.isWireless ? dev.state : "USB",
                                isUSB: !dev.isWireless,
                                manager: manager,
                                store: store
                            )
                        }

                        ForEach(unsavedMDNS) { svc in
                            DiscoveredDeviceRow(
                                title: "Wireless Debugging",
                                address: svc.address,
                                badge: "mDNS",
                                isUSB: false,
                                manager: manager,
                                store: store
                            )
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            }

            Spacer(minLength: 0)
            Divider()

            // Footer
            HStack {
                Button(action: {
                    manager.runScrcpy(wireless: true, phoneIP: "", preferences: store.preferences)
                }) {
                    Label("Auto TCP/IP", systemImage: "antenna.radiowaves.left.and.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.08))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .disabled(manager.isRunning || manager.isConnecting)
                .help("Mirror & switch USB-connected device to wireless (--tcpip)")

                Spacer()

                Button(action: {
                    withAnimation {
                        showSettings = true
                    }
                }) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 15))
                        .foregroundColor(.secondary)
                        .padding(8)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
    }

    private func connectQuickIP() {
        let trimmed = quickIP.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        manager.runScrcpy(wireless: true, phoneIP: trimmed, preferences: store.preferences)
    }
}

struct DiscoveredDeviceRow: View {
    let title: String
    let address: String
    let badge: String
    let isUSB: Bool
    @ObservedObject var manager: ScrcpyManager
    @ObservedObject var store: DeviceStore

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                    Text(badge)
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.blue.opacity(0.2))
                        .cornerRadius(3)
                }
                Text(address)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if isUSB {
                Button(action: { manager.enableTCPIP(serial: address) }) {
                    Image(systemName: "wifi")
                        .font(.caption)
                        .foregroundColor(.orange)
                        .padding(5)
                }
                .buttonStyle(.plain)
                .help("Switch USB device to adb tcpip 5555")
            }

            Button(action: { store.addDevice(name: title, ip: address) }) {
                Image(systemName: "plus.circle")
                    .font(.caption)
                    .foregroundColor(.green)
                    .padding(4)
            }
            .buttonStyle(.plain)
            .help("Save device")

            Button(action: {
                manager.runScrcpy(wireless: !isUSB, phoneIP: address, preferences: store.preferences)
            }) {
                Image(systemName: "play.fill")
                    .font(.caption)
                    .foregroundColor(.blue)
                    .padding(4)
            }
            .buttonStyle(.plain)
            .disabled(manager.isRunning || manager.isConnecting)
        }
        .padding(8)
        .background(Color.white.opacity(0.04))
        .cornerRadius(8)
    }
}

struct DeviceRow: View {
    let device: SavedDevice
    @ObservedObject var manager: ScrcpyManager
    let preferences: WirelessPreferences
    @State private var isHovering = false

    var isRunningThisDevice: Bool {
        guard manager.isRunning else { return false }
        if let runningID = manager.currentRunningDeviceID {
            return runningID == device.id
        }
        return manager.currentRunningIP == device.ipAddress
    }

    var body: some View {
        VStack(spacing: 8) {
            Button(action: {
                if isRunningThisDevice {
                    manager.stopScrcpy()
                } else {
                    if let avd = device.avdName {
                        manager.launchEmulator(avdName: avd)
                    } else {
                        manager.runScrcpy(
                            wireless: true,
                            phoneIP: device.ipAddress,
                            deviceID: device.id,
                            preferences: preferences
                        )
                    }
                }
            }) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(device.name)
                            .font(.system(size: 14, weight: .medium))
                        if let avd = device.avdName {
                            Text("Emulator: \(avd)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        } else {
                            Text(device.ipAddress)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    Spacer()

                    if isRunningThisDevice {
                        Image(systemName: "stop.fill")
                            .foregroundColor(.red)
                    } else {
                        Image(systemName: "play.fill")
                            .foregroundColor(isHovering ? .white : .blue)
                            .opacity((manager.isRunning || manager.isConnecting) ? 0.3 : 1.0)
                    }
                }
                .padding(10)
                .background(isHovering ? Color.blue.opacity(0.12) : Color.white.opacity(0.05))
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .disabled((manager.isRunning || manager.isConnecting) && !isRunningThisDevice)
            .onHover { hover in
                withAnimation(.easeInOut(duration: 0.1)) {
                    isHovering = hover
                }
            }

            if isRunningThisDevice {
                HStack(spacing: 14) {
                    ControlButton(icon: "power", action: { manager.sendKey(event: 26) })
                    ControlButton(icon: "house.fill", action: { manager.sendKey(event: 3) })
                    ControlButton(icon: "chevron.backward", action: { manager.sendKey(event: 4) })
                    ControlButton(icon: "speaker.wave.3.fill", action: { manager.sendKey(event: 24) })
                    ControlButton(icon: "speaker.wave.1.fill", action: { manager.sendKey(event: 25) })
                }
                .padding(.bottom, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

struct ControlButton: View {
    let icon: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(hover ? .primary : .secondary)
                .padding(6)
                .background(hover ? Color.white.opacity(0.1) : Color.clear)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { h in hover = h }
    }
}

struct SettingsView: View {
    @ObservedObject var store: DeviceStore
    @ObservedObject var manager: ScrcpyManager
    @Binding var showSettings: Bool

    @State private var newName = ""
    @State private var newIP = ""
    @State private var isAddingDevice = false

    // 0: Manual IP, 1: Emulator
    @State private var addType = 0
    @State private var selectedAVD = ""

    // Wireless Debugging Pairing (Android 11+)
    @State private var isPairing = false
    @State private var pairAddress = ""
    @State private var pairCode = ""
    @State private var pairStatus: String?

    // Inline editing for saved devices (useful when dynamic wireless port changes)
    @State private var editingDeviceID: UUID?
    @State private var editName = ""
    @State private var editIP = ""

    // Logs
    @State private var showLogs = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button(action: {
                    withAnimation {
                        showSettings = false
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                    .font(.system(size: 14))
                }
                .buttonStyle(.plain)

                Spacer()
                Text("Settings")
                    .font(.headline)
            }
            .padding()
            .background(Color.white.opacity(0.05))

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Add New Device
                    VStack(alignment: .leading, spacing: 8) {
                        Button(action: {
                            withAnimation {
                                isAddingDevice.toggle()
                            }
                        }) {
                            HStack {
                                Text("Add New Device")
                                    .font(.caption)
                                    .textCase(.uppercase)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Image(systemName: isAddingDevice ? "minus.circle" : "plus.circle")
                                    .foregroundColor(.blue)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if isAddingDevice {
                            VStack(spacing: 8) {
                                Picker("Type", selection: $addType) {
                                    Text("Wireless IP").tag(0)
                                    Text("Emulator").tag(1)
                                }
                                .pickerStyle(.segmented)
                                .padding(.bottom, 4)

                                if addType == 0 {
                                    TextField("Name (e.g. Pixel 7)", text: $newName)
                                        .textFieldStyle(.plain)
                                        .padding(6)
                                        .background(Color.white.opacity(0.1))
                                        .cornerRadius(4)

                                    TextField("IP:Port (e.g. 192.168.1.50:5555)", text: $newIP)
                                        .textFieldStyle(.plain)
                                        .padding(6)
                                        .background(Color.white.opacity(0.1))
                                        .cornerRadius(4)
                                } else {
                                    if manager.availableEmulators.isEmpty {
                                        Text("No Emulators Found")
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                        Button("Refresh AVDs") {
                                            manager.listAVDs()
                                        }
                                        .font(.caption2)
                                    } else {
                                        Picker("Select AVD", selection: $selectedAVD) {
                                            Text("Select AVD").tag("")
                                            ForEach(manager.availableEmulators, id: \.self) { avd in
                                                Text(avd).tag(avd)
                                            }
                                        }
                                        .labelsHidden()

                                        TextField("Display Name", text: $newName)
                                            .textFieldStyle(.plain)
                                            .padding(6)
                                            .background(Color.white.opacity(0.1))
                                            .cornerRadius(4)
                                    }
                                }

                                Button(action: {
                                    if addType == 0 {
                                        store.addDevice(name: newName, ip: newIP)
                                        newName = ""
                                        newIP = ""
                                        withAnimation { isAddingDevice = false }
                                    } else {
                                        store.addEmulator(name: newName, avdName: selectedAVD)
                                        newName = ""
                                        selectedAVD = ""
                                        withAnimation { isAddingDevice = false }
                                    }
                                }) {
                                    Text("Add Device")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .padding(.vertical, 6)
                                        .frame(maxWidth: .infinity)
                                        .background(Color.green.opacity(0.8))
                                        .cornerRadius(6)
                                }
                                .buttonStyle(.plain)
                                .disabled((addType == 0 && (newName.trimmingCharacters(in: .whitespaces).isEmpty || newIP.trimmingCharacters(in: .whitespaces).isEmpty)) ||
                                          (addType == 1 && (newName.trimmingCharacters(in: .whitespaces).isEmpty || selectedAVD.isEmpty)))
                            }
                            .padding(.top, 4)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                            .onAppear {
                                if manager.availableEmulators.isEmpty {
                                    manager.listAVDs()
                                }
                            }
                        }
                    }
                    .padding()
                    .background(Color.white.opacity(0.03))

                    Divider()

                    // Pair Wireless Debugging (Android 11+)
                    VStack(alignment: .leading, spacing: 8) {
                        Button(action: {
                            withAnimation {
                                isPairing.toggle()
                            }
                        }) {
                            HStack {
                                Text("Pair Wireless Debugging")
                                    .font(.caption)
                                    .textCase(.uppercase)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Image(systemName: isPairing ? "minus.circle" : "qrcode")
                                    .foregroundColor(.orange)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if isPairing {
                            VStack(spacing: 6) {
                                TextField("Pairing IP:Port (e.g. 192.168.1.50:37123)", text: $pairAddress)
                                    .textFieldStyle(.plain)
                                    .padding(6)
                                    .background(Color.white.opacity(0.1))
                                    .cornerRadius(4)

                                TextField("6-digit Pairing Code", text: $pairCode)
                                    .textFieldStyle(.plain)
                                    .padding(6)
                                    .background(Color.white.opacity(0.1))
                                    .cornerRadius(4)

                                if let pairStatus {
                                    Text(pairStatus)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }

                                Button(action: {
                                    Task {
                                        pairStatus = "Pairing..."
                                        let result = await manager.pairDevice(address: pairAddress, pairingCode: pairCode)
                                        switch result {
                                        case .success(let msg):
                                            pairStatus = msg
                                            pairCode = ""
                                        case .failure(let err):
                                            pairStatus = err.localizedDescription
                                        }
                                    }
                                }) {
                                    Text("Pair Device")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .padding(.vertical, 6)
                                        .frame(maxWidth: .infinity)
                                        .background(Color.orange.opacity(0.8))
                                        .cornerRadius(6)
                                }
                                .buttonStyle(.plain)
                                .disabled(pairAddress.trimmingCharacters(in: .whitespaces).isEmpty || pairCode.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding()
                    .background(Color.white.opacity(0.02))

                    Divider()

                    // Wireless Streaming Preferences
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Wireless Stream")
                            .font(.caption)
                            .textCase(.uppercase)
                            .foregroundColor(.secondary)

                        Picker("Quality", selection: $store.preferences.quality) {
                            ForEach(WirelessQuality.allCases) { quality in
                                Text(quality.rawValue).tag(quality)
                            }
                        }
                        .font(.caption)

                        Toggle("Turn phone screen off", isOn: $store.preferences.turnScreenOff)
                            .font(.caption)
                        Toggle("Keep device awake", isOn: $store.preferences.stayAwake)
                            .font(.caption)
                        Toggle("Disconnect ADB on stop", isOn: $store.preferences.disconnectOnStop)
                            .font(.caption)
                    }
                    .padding()

                    Divider()

                    // Saved Devices
                    Text("Saved Devices")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                        .padding(.top, 8)

                    ForEach(store.devices) { device in
                        if editingDeviceID == device.id {
                            VStack(spacing: 6) {
                                TextField("Name", text: $editName)
                                    .textFieldStyle(.plain)
                                    .padding(5)
                                    .background(Color.white.opacity(0.1))
                                    .cornerRadius(4)
                                TextField("IP:Port", text: $editIP)
                                    .textFieldStyle(.plain)
                                    .padding(5)
                                    .background(Color.white.opacity(0.1))
                                    .cornerRadius(4)
                                HStack {
                                    Button("Cancel") {
                                        editingDeviceID = nil
                                    }
                                    .font(.caption2)
                                    Spacer()
                                    Button("Save") {
                                        store.updateDevice(id: device.id, name: editName, ipAddress: editIP)
                                        editingDeviceID = nil
                                    }
                                    .font(.caption2)
                                    .foregroundColor(.green)
                                }
                            }
                            .padding(.horizontal)
                            .padding(.vertical, 6)
                        } else {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(device.name).font(.system(size: 13))
                                    Text(device.ipAddress).font(.caption2).foregroundColor(.secondary)
                                }
                                Spacer()
                                if device.avdName == nil {
                                    Button(action: {
                                        editingDeviceID = device.id
                                        editName = device.name
                                        editIP = device.ipAddress
                                    }) {
                                        Image(systemName: "pencil")
                                            .foregroundColor(.secondary)
                                            .font(.system(size: 12))
                                    }
                                    .buttonStyle(.plain)
                                }
                                Button(action: {
                                    store.removeDevice(id: device.id)
                                }) {
                                    Image(systemName: "trash")
                                        .foregroundColor(.red)
                                        .font(.system(size: 12))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal)
                            .padding(.vertical, 4)
                        }
                        Divider().padding(.leading)
                    }

                    if store.devices.isEmpty {
                        Text("No devices saved")
                            .font(.caption2)
                            .foregroundColor(.gray)
                            .padding()
                    }

                    // Collapsible Logs
                    DisclosureGroup("ADB / scrcpy Logs", isExpanded: $showLogs) {
                        ScrollView {
                            Text(manager.outputLog.isEmpty ? "No logs yet." : manager.outputLog)
                                .font(.system(size: 10, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .frame(height: 90)
                        .padding(6)
                        .background(Color.black.opacity(0.25))
                        .cornerRadius(4)
                    }
                    .font(.caption)
                    .padding()
                }
            }

            Divider()

            HStack {
                Spacer()
                Button("Quit App") {
                    NSApplication.shared.terminate(nil)
                }
                .font(.caption)
                .foregroundColor(.red)
                .buttonStyle(.plain)
                .padding()
            }
        }
        .background(.regularMaterial)
    }
}
