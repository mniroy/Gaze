import Foundation
import SwiftUI

struct SavedDevice: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var ipAddress: String // IP or Serial
    var avdName: String?
}

class DeviceStore: ObservableObject {
    @Published var devices: [SavedDevice] = [] {
        didSet {
            save()
        }
    }
    
    private let key = "savedDevices"
    
    init() {
        load()
    }
    
    func addDevice(name: String, ip: String) {
        let device = SavedDevice(name: name, ipAddress: ip, avdName: nil)
        devices.append(device)
    }
    
    func addEmulator(name: String, avdName: String) {
        // For emulators, we might not know the IP/Serial yet.
        // We use a placeholder or the avdName itself as a marker.
        let device = SavedDevice(name: name, ipAddress: "Emulator", avdName: avdName)
        devices.append(device)
    }
    
    func removeDevice(at offsets: IndexSet) {
        devices.remove(atOffsets: offsets)
    }
    
    private func save() {
        if let encoded = try? JSONEncoder().encode(devices) {
            UserDefaults.standard.set(encoded, forKey: key)
        }
    }
    
    private func load() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([SavedDevice].self, from: data) {
            devices = decoded
        }
    }
}
