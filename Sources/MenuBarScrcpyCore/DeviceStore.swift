import Combine
import Foundation

public struct SavedDevice: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var ipAddress: String // IP:Port or Serial
    public var avdName: String?

    public init(id: UUID = UUID(), name: String, ipAddress: String, avdName: String? = nil) {
        self.id = id
        self.name = name
        self.ipAddress = ipAddress
        self.avdName = avdName
    }
}

public enum WirelessQuality: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto = "Auto"
    case balanced = "Balanced (720p / 4M)"
    case lowBandwidth = "Low Bandwidth (480p / 2M)"

    public var id: String { rawValue }

    public var scrcpyArgs: [String] {
        switch self {
        case .auto:
            return []
        case .balanced:
            return ["--max-size", "1280", "--video-bit-rate", "4M", "--max-fps", "60"]
        case .lowBandwidth:
            return ["--max-size", "960", "--video-bit-rate", "2M", "--max-fps", "30"]
        }
    }
}

public struct WirelessPreferences: Codable, Equatable, Sendable {
    public var quality: WirelessQuality = .auto
    public var turnScreenOff: Bool = false
    public var stayAwake: Bool = true
    public var disconnectOnStop: Bool = false

    public init(
        quality: WirelessQuality = .auto,
        turnScreenOff: Bool = false,
        stayAwake: Bool = true,
        disconnectOnStop: Bool = false
    ) {
        self.quality = quality
        self.turnScreenOff = turnScreenOff
        self.stayAwake = stayAwake
        self.disconnectOnStop = disconnectOnStop
    }
}

@MainActor
public class DeviceStore: ObservableObject {
    @Published public var devices: [SavedDevice] = [] {
        didSet {
            save()
        }
    }

    @Published public var preferences: WirelessPreferences = WirelessPreferences() {
        didSet {
            savePreferences()
        }
    }

    private let userDefaults: UserDefaults
    private let key = "savedDevices"
    private let prefsKey = "wirelessPreferences"

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        load()
        loadPreferences()
    }

    public func addDevice(name: String, ip: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanIP = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, !cleanIP.isEmpty else { return }

        let device = SavedDevice(name: cleanName, ipAddress: cleanIP, avdName: nil)
        devices.append(device)
    }

    public func addEmulator(name: String, avdName: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAVD = avdName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, !cleanAVD.isEmpty else { return }

        let device = SavedDevice(name: cleanName, ipAddress: "Emulator", avdName: cleanAVD)
        devices.append(device)
    }

    public func updateDevice(id: UUID, name: String, ipAddress: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanIP = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, !cleanIP.isEmpty else { return }

        if let index = devices.firstIndex(where: { $0.id == id }) {
            devices[index].name = cleanName
            devices[index].ipAddress = cleanIP
        }
    }

    public func removeDevice(id: UUID) {
        devices.removeAll { $0.id == id }
    }

    public func removeDevice(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) where devices.indices.contains(index) {
            devices.remove(at: index)
        }
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(devices) {
            userDefaults.set(encoded, forKey: key)
        }
    }

    private func load() {
        if let data = userDefaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode([SavedDevice].self, from: data) {
            devices = decoded
        }
    }

    private func savePreferences() {
        if let encoded = try? JSONEncoder().encode(preferences) {
            userDefaults.set(encoded, forKey: prefsKey)
        }
    }

    private func loadPreferences() {
        if let data = userDefaults.data(forKey: prefsKey),
           let decoded = try? JSONDecoder().decode(WirelessPreferences.self, from: data) {
            preferences = decoded
        }
    }
}
