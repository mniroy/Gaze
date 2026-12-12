import Combine
import Foundation

public struct ProcessResult: Sendable {
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String
}

@MainActor
public class ScrcpyManager: ObservableObject {
    @Published public var isRunning = false
    @Published public var isConnecting = false
    @Published public var isScanning = false
    @Published public var outputLog = ""
    @Published public var errorMessage: String?
    @Published public var statusMessage: String?
    @Published public var discoveredDevices: [DiscoveredADBDevice] = []
    @Published public var mdnsServices: [MDNSService] = []
    @Published public var availableEmulators: [String] = []

    @Published public private(set) var currentRunningDeviceID: UUID?
    @Published public private(set) var currentRunningIP: String?

    private var currentTask: Process?
    private var currentPipe: Pipe?
    private var activeDisconnectOnStop = false

    private let maxLogCharacters = 12_000

    // Default paths for Homebrew on Apple Silicon and Intel
    private let possibleScrcpyPaths = ["/opt/homebrew/bin/scrcpy", "/usr/local/bin/scrcpy"]
    private let possibleAdbPaths = ["/opt/homebrew/bin/adb", "/usr/local/bin/adb"]

    private var scrcpyPath: String?
    private var adbPath: String?
    private var scrcpyServerPath: String?

    public init() {
        detectPaths()
    }

    public func detectPaths() {
        if let bundleExecPath = Bundle.main.executableURL?.deletingLastPathComponent() {
            let bundledScrcpy = bundleExecPath.appendingPathComponent("scrcpy").path
            if FileManager.default.fileExists(atPath: bundledScrcpy) {
                self.scrcpyPath = bundledScrcpy
                appendLog("Found bundled scrcpy at: \(bundledScrcpy)\n")
            }

            let bundledAdb = bundleExecPath.appendingPathComponent("adb").path
            if FileManager.default.fileExists(atPath: bundledAdb) {
                self.adbPath = bundledAdb
                appendLog("Found bundled adb at: \(bundledAdb)\n")
            }
        }

        if let bundleResourcePath = Bundle.main.resourceURL {
            let bundledServer = bundleResourcePath.appendingPathComponent("scrcpy-server").path
            if FileManager.default.fileExists(atPath: bundledServer) {
                self.scrcpyServerPath = bundledServer
            }
        }

        if self.scrcpyPath == nil {
            self.scrcpyPath = possibleScrcpyPaths.first { FileManager.default.fileExists(atPath: $0) }
            if let path = self.scrcpyPath {
                appendLog("Fallback: Found system scrcpy at: \(path)\n")
            }
        }

        if self.adbPath == nil {
            self.adbPath = possibleAdbPaths.first { FileManager.default.fileExists(atPath: $0) }
            if let path = self.adbPath {
                appendLog("Fallback: Found system adb at: \(path)\n")
            }
        }
    }

    // MARK: - Wireless & Mirroring Lifecycle

    public func runScrcpy(
        wireless: Bool,
        phoneIP: String = "",
        deviceID: UUID? = nil,
        preferences: WirelessPreferences = WirelessPreferences()
    ) {
        guard !isRunning, !isConnecting else { return }

        guard let scrcpyPath = scrcpyPath else {
            self.errorMessage = "scrcpy not found. Please bundle it or install via Homebrew."
            return
        }

        let cleanIP = phoneIP.trimmingCharacters(in: .whitespacesAndNewlines)
        self.errorMessage = nil
        self.statusMessage = nil

        Task {
            await startScrcpyAsync(
                scrcpyPath: scrcpyPath,
                wireless: wireless,
                cleanIP: cleanIP,
                deviceID: deviceID,
                preferences: preferences
            )
        }
    }

    private func startScrcpyAsync(
        scrcpyPath: String,
        wireless: Bool,
        cleanIP: String,
        deviceID: UUID?,
        preferences: WirelessPreferences
    ) async {
        // 1. If targeting a wireless IP:port (or serial), connect via adb first without blocking UI.
        if !cleanIP.isEmpty, let adbPath = adbPath {
            isConnecting = true
            statusMessage = "Connecting to \(cleanIP)..."
            appendLog("Connecting to \(cleanIP)...\n")

            let connectResult = await connectADBWithRecovery(adbPath: adbPath, target: cleanIP)
            isConnecting = false

            if case .failure(let err) = connectResult {
                self.statusMessage = nil
                self.errorMessage = err.localizedDescription
                appendLog("ADB connect failed: \(err.localizedDescription)\n")
                return
            } else if case .success(let msg) = connectResult {
                appendLog("\(msg)\n")
            }
        }

        // 2. Launch scrcpy
        let task = Process()
        task.executableURL = URL(fileURLWithPath: scrcpyPath)

        var env = ProcessInfo.processInfo.environment
        if let validAdbPath = adbPath {
            env["ADB"] = validAdbPath
        }
        if let serverPath = scrcpyServerPath {
            env["SCRCPY_SERVER_PATH"] = serverPath
        }
        task.environment = env

        var arguments: [String] = ["--always-on-top"]
        arguments.append(contentsOf: preferences.quality.scrcpyArgs)
        if preferences.turnScreenOff {
            arguments.append("--turn-screen-off")
        }
        if preferences.stayAwake {
            arguments.append("--stay-awake")
        }

        if !cleanIP.isEmpty {
            arguments.append("--serial")
            arguments.append(cleanIP)
        } else if wireless {
            arguments.append("--tcpip")
        }

        task.arguments = arguments

        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe

        self.currentTask = task
        self.currentPipe = pipe
        self.currentRunningIP = cleanIP.isEmpty ? nil : cleanIP
        self.currentRunningDeviceID = deviceID
        self.activeDisconnectOnStop = preferences.disconnectOnStop
        self.isRunning = true
        self.statusMessage = nil

        appendLog("Running: \(scrcpyPath) \(arguments.joined(separator: " "))\n")

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                // EOF reached: clear handler to prevent tight CPU spin
                handle.readabilityHandler = nil
                return
            }
            let str = String(decoding: data, as: UTF8.self)
            guard !str.isEmpty else { return }
            Task { @MainActor [weak self] in
                self?.appendLog(str)
            }
        }

        task.terminationHandler = { [weak self, weak pipe] process in
            pipe?.fileHandleForReading.readabilityHandler = nil
            let status = process.terminationStatus
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isRunning = false
                self.currentTask = nil
                self.currentPipe = nil
                self.currentRunningIP = nil
                self.currentRunningDeviceID = nil
                if status != 0 && status != 15 {
                    self.errorMessage = "scrcpy exited with code \(status)."
                }
            }
        }

        do {
            try task.run()
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            self.errorMessage = "Failed to run scrcpy: \(error.localizedDescription)"
            self.isRunning = false
            self.currentTask = nil
            self.currentPipe = nil
            self.currentRunningIP = nil
            self.currentRunningDeviceID = nil
        }
    }

    private func connectADBWithRecovery(adbPath: String, target: String) async -> Result<String, ADBConnectionError> {
        let initial = await Self.runProcessAsync(executablePath: adbPath, arguments: ["connect", target], timeoutSeconds: 8)
        let parsed = ADBParser.parseConnectResult(exitCode: initial.exitCode, stdout: initial.stdout, stderr: initial.stderr)

        if case .success = parsed {
            return parsed
        }

        // Recover from stale offline state (common after phone Wi-Fi sleep)
        appendLog("Retrying after clearing stale adb state for \(target)...\n")
        _ = await Self.runProcessAsync(executablePath: adbPath, arguments: ["reconnect", "offline"], timeoutSeconds: 4)
        _ = await Self.runProcessAsync(executablePath: adbPath, arguments: ["disconnect", target], timeoutSeconds: 4)

        let retry = await Self.runProcessAsync(executablePath: adbPath, arguments: ["connect", target], timeoutSeconds: 8)
        return ADBParser.parseConnectResult(exitCode: retry.exitCode, stdout: retry.stdout, stderr: retry.stderr)
    }

    public func stopScrcpy(disconnectADB: Bool? = nil) {
        let ipToDisconnect = currentRunningIP
        let shouldDisconnect = disconnectADB ?? activeDisconnectOnStop

        currentPipe?.fileHandleForReading.readabilityHandler = nil
        currentTask?.terminate()
        currentTask = nil
        currentPipe = nil
        isRunning = false
        currentRunningIP = nil
        currentRunningDeviceID = nil
        statusMessage = nil
        appendLog("\nStopped by user.\n")

        if shouldDisconnect, let ip = ipToDisconnect, !ip.isEmpty, let adbPath = adbPath {
            Task {
                _ = await Self.runProcessAsync(executablePath: adbPath, arguments: ["disconnect", ip], timeoutSeconds: 4)
                appendLog("Disconnected \(ip)\n")
            }
        }
    }

    // MARK: - ADB Controls & Wireless Setup

    public func sendADBCommand(args: [String]) {
        guard let adbPath = adbPath else {
            self.errorMessage = "adb not found."
            return
        }

        var finalArgs = args
        if let ip = currentRunningIP, !ip.isEmpty {
            finalArgs = ["-s", ip] + args
        }

        Task {
            let result = await Self.runProcessAsync(executablePath: adbPath, arguments: finalArgs, timeoutSeconds: 5)
            if result.exitCode != 0 {
                let errText = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                if !errText.isEmpty {
                    self.errorMessage = errText
                }
            }
        }
    }

    public func sendKey(event: Int) {
        sendADBCommand(args: ["shell", "input", "keyevent", String(event)])
    }

    public func refreshConnection() {
        guard let adbPath = adbPath else {
            self.errorMessage = "adb not found."
            return
        }

        Task {
            statusMessage = "Reconnecting ADB..."
            _ = await Self.runProcessAsync(executablePath: adbPath, arguments: ["reconnect"], timeoutSeconds: 6)
            appendLog("\nExecuted adb reconnect\n")
            statusMessage = nil
            await scanDevicesAsync()
        }
    }

    public func pairDevice(address: String, pairingCode: String) async -> Result<String, ADBConnectionError> {
        guard let adbPath = adbPath else {
            return .failure(.failed("adb not found."))
        }
        let cleanAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCode = pairingCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanAddress.isEmpty, !cleanCode.isEmpty else {
            return .failure(.failed("Pairing address and code are required."))
        }

        appendLog("Pairing with \(cleanAddress)...\n")
        let result = await Self.runProcessAsync(executablePath: adbPath, arguments: ["pair", cleanAddress, cleanCode], timeoutSeconds: 15)
        let parsed = ADBParser.parsePairResult(exitCode: result.exitCode, stdout: result.stdout, stderr: result.stderr)
        switch parsed {
        case .success(let msg):
            appendLog("\(msg)\n")
            await scanDevicesAsync()
        case .failure(let err):
            appendLog("Pair failed: \(err.localizedDescription)\n")
        }
        return parsed
    }

    public func enableTCPIP(serial: String? = nil, port: Int = 5555) {
        guard let adbPath = adbPath else {
            self.errorMessage = "adb not found."
            return
        }

        Task {
            var args: [String] = []
            if let serial, !serial.isEmpty {
                args.append(contentsOf: ["-s", serial])
            }
            args.append(contentsOf: ["tcpip", String(port)])

            statusMessage = "Switching to TCP/IP (\(port))..."
            let result = await Self.runProcessAsync(executablePath: adbPath, arguments: args, timeoutSeconds: 8)
            statusMessage = nil

            if result.exitCode == 0 {
                appendLog("Enabled adb tcpip \(port): \(result.stdout)\n")
                statusMessage = "Wireless mode enabled on port \(port)"
            } else {
                let err = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                self.errorMessage = err.isEmpty ? "Failed to enable tcpip \(port)." : err
            }
        }
    }

    public func scanDevices() {
        Task {
            await scanDevicesAsync()
        }
    }

    private func scanDevicesAsync() async {
        guard let adbPath = adbPath else { return }
        isScanning = true
        defer { isScanning = false }

        async let devicesRes = Self.runProcessAsync(executablePath: adbPath, arguments: ["devices", "-l"], timeoutSeconds: 5)
        async let mdnsRes = Self.runProcessAsync(executablePath: adbPath, arguments: ["mdns", "services"], timeoutSeconds: 5)

        let (devOutput, mdnsOutput) = await (devicesRes, mdnsRes)
        let devices = ADBParser.parseADBDevices(devOutput.stdout)
        let services = ADBParser.parseMDNSServices(mdnsOutput.stdout)

        self.discoveredDevices = devices
        self.mdnsServices = services
        appendLog("Scanned \(devices.count) device(s), \(services.count) mDNS service(s)\n")
    }

    // MARK: - Emulator Support

    private func resolvedEmulatorPath() -> String? {
        let fm = FileManager.default
        let env = ProcessInfo.processInfo.environment
        var candidates: [String] = []
        if let home = env["ANDROID_HOME"], !home.isEmpty {
            candidates.append("\(home)/emulator/emulator")
        }
        if let root = env["ANDROID_SDK_ROOT"], !root.isEmpty {
            candidates.append("\(root)/emulator/emulator")
        }
        candidates.append(NSString(string: "~/Library/Android/sdk/emulator/emulator").expandingTildeInPath)

        return candidates.first { fm.fileExists(atPath: $0) }
    }

    public func listAVDs() {
        guard let emulatorPath = resolvedEmulatorPath() else {
            appendLog("Android emulator binary not found.\n")
            return
        }

        Task {
            var env = ProcessInfo.processInfo.environment
            let sdkPath = URL(fileURLWithPath: emulatorPath).deletingLastPathComponent().deletingLastPathComponent().path
            env["ANDROID_HOME"] = env["ANDROID_HOME"] ?? sdkPath
            env["ANDROID_SDK_ROOT"] = env["ANDROID_SDK_ROOT"] ?? sdkPath

            let result = await Self.runProcessAsync(
                executablePath: emulatorPath,
                arguments: ["-list-avds"],
                environment: env,
                timeoutSeconds: 8
            )
            let avds = ADBParser.parseAVDList(result.stdout)
            self.availableEmulators = avds
            appendLog("Found emulators: \(avds)\n")
        }
    }

    public func launchEmulator(avdName: String) {
        guard let emulatorPath = resolvedEmulatorPath() else {
            self.errorMessage = "Android emulator binary not found in Android SDK."
            return
        }

        let task = Process()
        task.executableURL = URL(fileURLWithPath: emulatorPath)
        task.arguments = ["-avd", avdName]

        var env = ProcessInfo.processInfo.environment
        let sdkPath = URL(fileURLWithPath: emulatorPath).deletingLastPathComponent().deletingLastPathComponent().path
        env["ANDROID_HOME"] = env["ANDROID_HOME"] ?? sdkPath
        env["ANDROID_SDK_ROOT"] = env["ANDROID_SDK_ROOT"] ?? sdkPath
        task.environment = env

        do {
            try task.run()
            appendLog("Launched emulator: \(avdName)\n")
        } catch {
            self.errorMessage = "Failed to launch emulator: \(error.localizedDescription)"
        }
    }

    // MARK: - Helpers

    private func appendLog(_ text: String) {
        outputLog.append(text)
        if outputLog.count > maxLogCharacters {
            outputLog.removeFirst(outputLog.count - maxLogCharacters)
        }
    }

    public static func runProcessAsync(
        executablePath: String,
        arguments: [String],
        environment: [String: String]? = nil,
        timeoutSeconds: TimeInterval = 10
    ) async -> ProcessResult {
        await Task.detached(priority: .userInitiated) {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: executablePath)
            task.arguments = arguments
            if let environment {
                task.environment = environment
            }

            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            task.standardOutput = stdoutPipe
            task.standardError = stderrPipe

            do {
                try task.run()
            } catch {
                return ProcessResult(exitCode: -1, stdout: "", stderr: error.localizedDescription)
            }

            let deadline = Date().addingTimeInterval(timeoutSeconds)
            while task.isRunning && Date() < deadline {
                try? await Task.sleep(nanoseconds: 50_000_000)
            }

            if task.isRunning {
                task.terminate()
                return ProcessResult(exitCode: -1, stdout: "", stderr: "Command timed out after \(Int(timeoutSeconds))s.")
            }

            let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let stdout = String(decoding: outData, as: UTF8.self)
            let stderr = String(decoding: errData, as: UTF8.self)
            return ProcessResult(exitCode: task.terminationStatus, stdout: stdout, stderr: stderr)
        }.value
    }
}
