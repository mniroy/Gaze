import Foundation

public struct DiscoveredADBDevice: Identifiable, Equatable, Sendable {
    public var id: String { serial }
    public let serial: String
    public let state: String
    public let model: String?

    public var isWireless: Bool {
        serial.contains(":") || serial.contains("_adb-tls-connect")
    }

    public var isOnline: Bool {
        state == "device"
    }

    public init(serial: String, state: String, model: String? = nil) {
        self.serial = serial
        self.state = state
        self.model = model
    }
}

public struct MDNSService: Identifiable, Equatable, Sendable {
    public var id: String { "\(serviceName)-\(address)" }
    public let serviceName: String
    public let serviceType: String
    public let address: String

    public init(serviceName: String, serviceType: String, address: String) {
        self.serviceName = serviceName
        self.serviceType = serviceType
        self.address = address
    }
}

public enum ADBConnectionError: LocalizedError, Equatable, Sendable {
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .failed(let message):
            return message
        }
    }
}

public enum ADBParser {
    /// Parses `adb devices -l` output into structured device records.
    public static func parseADBDevices(_ output: String) -> [DiscoveredADBDevice] {
        var devices: [DiscoveredADBDevice] = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("List of devices") || line.hasPrefix("*") {
                continue
            }

            let tokens = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard tokens.count >= 2 else { continue }

            let serial = tokens[0]
            let state = tokens[1]
            var model: String?
            for token in tokens.dropFirst(2) {
                if token.hasPrefix("model:") {
                    model = String(token.dropFirst("model:".count)).replacingOccurrences(of: "_", with: " ")
                    break
                }
            }
            devices.append(DiscoveredADBDevice(serial: serial, state: state, model: model))
        }
        return devices
    }

    /// Parses `adb mdns services` output for wireless debugging connect services.
    public static func parseMDNSServices(_ output: String) -> [MDNSService] {
        var services: [MDNSService] = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("List of discovered") || line.hasPrefix("*") {
                continue
            }

            // Typical format: "<instance>\t_adb-tls-connect._tcp.\t192.168.1.50:37421"
            let parts = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard parts.count >= 3 else { continue }
            let serviceName = parts[0]
            let serviceType = parts[1]
            let address = parts[2]
            services.append(MDNSService(serviceName: serviceName, serviceType: serviceType, address: address))
        }
        return services
    }

    /// `adb connect` often exits with 0 even when it fails; inspect stdout/stderr.
    public static func parseConnectResult(exitCode: Int32, stdout: String, stderr: String) -> Result<String, ADBConnectionError> {
        let combined = [stdout, stderr]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        let lower = combined.lowercased()
        let failureMarkers = [
            "failed to connect",
            "unable to connect",
            "cannot connect",
            "connection refused",
            "no route to host",
            "operation timed out",
            "failed to resolve",
            "offline"
        ]

        if exitCode != 0 || failureMarkers.contains(where: { lower.contains($0) }) {
            let message = combined.isEmpty ? "adb connect failed (exit code \(exitCode))." : combined
            return .failure(.failed(message))
        }

        return .success(combined.isEmpty ? "Connected" : combined)
    }

    /// Parses `adb pair <host:port> <code>` output.
    public static func parsePairResult(exitCode: Int32, stdout: String, stderr: String) -> Result<String, ADBConnectionError> {
        let combined = [stdout, stderr]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        let lower = combined.lowercased()
        if exitCode != 0 || lower.contains("failed") || lower.contains("error") {
            let message = combined.isEmpty ? "adb pair failed (exit code \(exitCode))." : combined
            return .failure(.failed(message))
        }

        return .success(combined.isEmpty ? "Paired successfully" : combined)
    }

    /// Parses `emulator -list-avds` output.
    public static func parseAVDList(_ output: String) -> [String] {
        output
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
