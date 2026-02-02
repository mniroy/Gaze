import Foundation
import SwiftUI

struct SavedDevice: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var ipAddress: String // IP or Serial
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
        let device = SavedDevice(name: name, ipAddress: ip)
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
