import Foundation
import Combine

@MainActor
class ScrcpyManager: ObservableObject {
    @Published var isRunning = false
    @Published var outputLog = ""
    @Published var errorMessage: String?
    @Published var discoveredDevices: [String] = []
    
    private var currentTask: Process?
    var currentRunningIP: String?
    
    // Default paths for Homebrew on Apple Silicon and standard unix
    private let possibleScrcpyPaths = ["/opt/homebrew/bin/scrcpy", "/usr/local/bin/scrcpy"]
    private let possibleAdbPaths = ["/opt/homebrew/bin/adb", "/usr/local/bin/adb"]
    
    private var scrcpyPath: String?
    private var adbPath: String?
    private var scrcpyServerPath: String?
    
    @Published var availableEmulators: [String] = []
    private let emulatorPath = NSString(string: "~/Library/Android/sdk/emulator/emulator").expandingTildeInPath
    
    init() {
        detectPaths()
    }
    
    func detectPaths() {
        // 1. Check Bundled Paths FIRST (User Request)
        if let bundleExecPath = Bundle.main.executableURL?.deletingLastPathComponent() {
            let bundledScrcpy = bundleExecPath.appendingPathComponent("scrcpy").path
            if FileManager.default.fileExists(atPath: bundledScrcpy) {
                self.scrcpyPath = bundledScrcpy
                self.outputLog.append("Found bundled scrcpy at: \(bundledScrcpy)\n")
            }
            
            let bundledAdb = bundleExecPath.appendingPathComponent("adb").path
            if FileManager.default.fileExists(atPath: bundledAdb) {
                self.adbPath = bundledAdb
                self.outputLog.append("Found bundled adb at: \(bundledAdb)\n")
            }
        }
        
        // 2. Bundled scrcpy-server
       if let bundleResourcePath = Bundle.main.resourceURL {
             let bundledServer = bundleResourcePath.appendingPathComponent("scrcpy-server").path
             if FileManager.default.fileExists(atPath: bundledServer) {
                 self.scrcpyServerPath = bundledServer
             }
        }
        
        // 3. Fallback to System Paths (Only if bundled missing)
        if self.scrcpyPath == nil {
            self.scrcpyPath = possibleScrcpyPaths.first { FileManager.default.fileExists(atPath: $0) }
            if let path = self.scrcpyPath {
                 self.outputLog.append("Fallback: Found system scrcpy at: \(path)\n")
            }
        }
        if self.adbPath == nil {
            self.adbPath = possibleAdbPaths.first { FileManager.default.fileExists(atPath: $0) }
             if let path = self.adbPath {
                 self.outputLog.append("Fallback: Found system adb at: \(path)\n")
            }
        }
    }
    
    func runScrcpy(wireless: Bool, phoneIP: String = "") {
        guard let scrcpyPath = scrcpyPath else {
            self.errorMessage = "scrcpy not found. Please bundle it or install via Homebrew."
            return
        }
        
        self.errorMessage = nil
        self.isRunning = true
        
        let cleanIP = phoneIP.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // 0. If IP provided, try to connect manually first
        if !cleanIP.isEmpty, let adbPath = adbPath {
            self.outputLog.append("Connecting to \(cleanIP)...\n")
            let connectTask = Process()
            connectTask.executableURL = URL(fileURLWithPath: adbPath)
            connectTask.arguments = ["connect", cleanIP]
            try? connectTask.run()
            connectTask.waitUntilExit() // Wait briefly for connection
        }
        
        let task = Process()
        task.executableURL = URL(fileURLWithPath: scrcpyPath)
        
        // Environment Setup
        var env = ProcessInfo.processInfo.environment
        if let validAdbPath = adbPath {
             env["ADB"] = validAdbPath
        }
        if let serverPath = scrcpyServerPath {
            env["SCRCPY_SERVER_PATH"] = serverPath
        }
        task.environment = env
        
        var arguments: [String] = []
        // Minimalist Window Settings
        // arguments.append("--window-borderless") // Removed to allow moving
        arguments.append("--always-on-top")
        
        if !cleanIP.isEmpty {
            // If we have an IP, always use --serial to target it specifically
            // This works for both Wired (if user typed serial) and Wireless (after adb connect)
            arguments.append("--serial")
            arguments.append(cleanIP)
        } else if wireless {
            // No IP provided, but "Wireless" requested. Use --tcpip (auto-switch/detect)
            arguments.append("--tcpip")
        }
        
        task.arguments = arguments
        
        self.outputLog.append("Running: \(scrcpyPath) \(arguments.joined(separator: " "))\n")
        self.currentTask = task
        self.currentRunningIP = cleanIP
        
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if let str = String(data: data, encoding: .utf8), !str.isEmpty {
                DispatchQueue.main.async {
                    self?.outputLog.append(str)
                }
            }
        }
        
        task.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                self?.isRunning = false
                self?.currentTask = nil
                self?.currentRunningIP = nil
            }
        }
        
        do {
            try task.run()
        } catch {
            self.errorMessage = "Failed to run scrcpy: \(error.localizedDescription)"
            self.isRunning = false
            self.currentTask = nil
        }
    }
    
    func stopScrcpy() {
        currentTask?.terminate()
        currentTask = nil
        isRunning = false
        currentRunningIP = nil
        outputLog.append("\nStopped by user.\n")
    }
    
    func sendADBCommand(args: [String]) {
        guard let adbPath = adbPath else { return }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: adbPath)
        
        // Target specific device if running
        var finalArgs = args
        if let ip = currentRunningIP {
            finalArgs = ["-s", ip] + args
        }
        
        task.arguments = finalArgs
        try? task.run()
    }
    
    func sendKey(event: Int) {
        sendADBCommand(args: ["shell", "input", "keyevent", String(event)])
    }
    
    func refreshConnection() {
        guard let adbPath = adbPath else {
            self.errorMessage = "adb not found"
            return
        }
        
        let task = Process()
        task.executableURL = URL(fileURLWithPath: adbPath)
        task.arguments = ["reconnect"]
        
        do {
            try task.run()
            self.outputLog.append("\nExecuted adb reconnect\n")
        } catch {
            self.errorMessage = "Failed to refresh: \(error.localizedDescription)"
        }
    }
}

extension ScrcpyManager {
    func scanDevices() {
        guard let adbPath = adbPath else { return }
        
        // existing adb scan
        let task = Process()
        task.executableURL = URL(fileURLWithPath: adbPath)
        task.arguments = ["devices", "-l"]
        
        let pipe = Pipe()
        task.standardOutput = pipe
        
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8) {
                var newDevices: [String] = []
                let lines = output.split(separator: "\n")
                for line in lines {
                    if line.contains("List of devices") || line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
                    
                    let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
                    if let serial = parts.first {
                        newDevices.append(String(serial))
                    }
                }
                
                DispatchQueue.main.async { [weak self] in
                    self?.discoveredDevices = newDevices
                    self?.outputLog.append("Scanned devices: \(newDevices)\n")
                }
            }
        } catch {
            print("Failed to scan: \(error)")
        }
    }
    
    func listAVDs() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: emulatorPath)
        task.arguments = ["-list-avds"]
        
        var env = ProcessInfo.processInfo.environment
        let sdkPath = NSString(string: "~/Library/Android/sdk").expandingTildeInPath
        env["ANDROID_HOME"] = sdkPath
        env["ANDROID_SDK_ROOT"] = sdkPath
        task.environment = env
        
        let pipe = Pipe()
        task.standardOutput = pipe
        
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8) {
                let avds = output.split(separator: "\n").map { String($0) }.filter { !$0.isEmpty }
                DispatchQueue.main.async { [weak self] in
                    self?.availableEmulators = avds
                    self?.outputLog.append("Found emulators: \(avds)\n")
                }
            }
        } catch {
            print("Failed to list AVDs: \(error)")
        }
    }
    
    func launchEmulator(avdName: String) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: emulatorPath)
        task.arguments = ["-avd", avdName]
        
        var env = ProcessInfo.processInfo.environment
        let sdkPath = NSString(string: "~/Library/Android/sdk").expandingTildeInPath
        env["ANDROID_HOME"] = sdkPath
        env["ANDROID_SDK_ROOT"] = sdkPath
        task.environment = env
        
        // Detach? Or just run. User request: "dont show the terminal"
        // Process() by default does not show terminal.
        // We probably don't want to wait for it.
        
        do {
            try task.run()
            DispatchQueue.main.async { [weak self] in
                self?.outputLog.append("Launched emulator: \(avdName)\n")
            }
        } catch {
            DispatchQueue.main.async { [weak self] in
                self?.errorMessage = "Failed to launch emulator: \(error.localizedDescription)"
            }
        }
    }
}
