import SwiftUI

@main
struct MenuBarScrcpyApp: App {
    @StateObject private var manager = ScrcpyManager()
    @StateObject private var deviceStore = DeviceStore()
    
    var body: some Scene {
        MenuBarExtra("Gaze", systemImage: "iphone") {
            ContentView(manager: manager, deviceStore: deviceStore)
                .frame(width: 260, height: 350)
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
            // Background
            Color("Background").opacity(0.1).background(.ultraThinMaterial)
            
            if showSettings {
                SettingsView(store: deviceStore, manager: manager, showSettings: $showSettings)
                    .transition(.move(edge: .trailing))
            } else {
                MainListView(manager: manager, store: deviceStore, showSettings: $showSettings)
                    .transition(.move(edge: .leading))
            }
            
            // Global Overlay for Errors/Status
            if manager.isRunning {
               // Minimal status indicator if needed? 
               // Or disable play buttons.
            }
        }
    }
}

struct MainListView: View {
    @ObservedObject var manager: ScrcpyManager
    @ObservedObject var store: DeviceStore
    @Binding var showSettings: Bool
    
    // Quick Add
    @State private var quickIP = ""
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Devices")
                    .font(.headline)
                    .foregroundColor(.secondary)
                Spacer()
                if manager.isRunning {
                    Label("Running", systemImage: "circle.fill")
                        .font(.caption2)
                        .foregroundColor(.green)
                }
            }
            .padding()
            
            // List
            ScrollView {
                VStack(spacing: 8) {
                    if store.devices.isEmpty {
                        Text("No saved devices")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.top, 20)
                    }
                    
                    ForEach(store.devices) { device in
                        DeviceRow(device: device, manager: manager)
                    }
                }
                .padding(.horizontal)
            }
            
            Spacer()
            Divider()
            
            // Footer (Settings)
            HStack {
                Spacer()
                Button(action: {
                    withAnimation {
                        showSettings = true
                    }
                }) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                        .padding(8)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding()
        }
    }
}

struct DeviceRow: View {
    let device: SavedDevice
    @ObservedObject var manager: ScrcpyManager
    @State private var isHovering = false
    
    var isRunningThisDevice: Bool {
        return manager.isRunning && manager.currentRunningIP == device.ipAddress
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
                        manager.runScrcpy(wireless: true, phoneIP: device.ipAddress)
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
                            .opacity(manager.isRunning ? 0.3 : 1.0)
                    }
                }
                .padding(10)
                .background(isHovering ? Color.blue.opacity(0.1) : Color.white.opacity(0.05))
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .disabled(manager.isRunning && !isRunningThisDevice)
            .onHover { hover in
                withAnimation(.easeInOut(duration: 0.1)) {
                    isHovering = hover
                }
            }
            
            if isRunningThisDevice {
                HStack(spacing: 16) {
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
            
            // Manage List
            ScrollView {
                VStack(alignment: .leading) {
                    // Collapsible Add Form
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
                                    Text("Manual IP").tag(0)
                                    Text("Emulator").tag(1)
                                }
                                .pickerStyle(.segmented)
                                .padding(.bottom, 4)
                                
                                if addType == 0 {
                                    TextField("Name (e.g. Pixel 6)", text: $newName)
                                        .textFieldStyle(PlainTextFieldStyle())
                                        .padding(6)
                                        .background(Color.white.opacity(0.1))
                                        .cornerRadius(4)
                                    
                                    TextField("IP (e.g. 192.168.1.50)", text: $newIP)
                                        .textFieldStyle(PlainTextFieldStyle())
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
                                            .textFieldStyle(PlainTextFieldStyle())
                                            .padding(6)
                                            .background(Color.white.opacity(0.1))
                                            .cornerRadius(4)
                                    }
                                }
                                
                                Button(action: {
                                    if addType == 0 {
                                        if !newName.isEmpty && !newIP.isEmpty {
                                            store.addDevice(name: newName, ip: newIP)
                                            newName = ""
                                            newIP = ""
                                            withAnimation { isAddingDevice = false }
                                        }
                                    } else {
                                        if !newName.isEmpty && !selectedAVD.isEmpty {
                                            store.addEmulator(name: newName, avdName: selectedAVD)
                                            newName = ""
                                            selectedAVD = ""
                                            withAnimation { isAddingDevice = false }
                                        }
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
                                .disabled((addType == 0 && (newName.isEmpty || newIP.isEmpty)) ||
                                          (addType == 1 && (newName.isEmpty || selectedAVD.isEmpty)))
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
                    
                    Text("Saved Devices")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                        .padding(.top, 8)
                    
                    ForEach(Array(store.devices.enumerated()), id: \.element.id) { index, device in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(device.name).font(.system(size: 13))
                                Text(device.ipAddress).font(.caption2).foregroundColor(.secondary)
                            }
                            Spacer()
                            Button(action: {
                                store.removeDevice(at: IndexSet(integer: index))
                            }) {
                                Image(systemName: "trash")
                                    .foregroundColor(.red)
                                    .font(.system(size: 12))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 4)
                        Divider().padding(.leading)
                    }
                    
                    if store.devices.isEmpty {
                         Text("No devices saved")
                            .font(.caption2)
                            .foregroundColor(.gray)
                            .padding()
                    }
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
        .background(Color("Background").opacity(0.5).background(.regularMaterial))
    }
}
