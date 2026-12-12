import Foundation
import Testing
@testable import MenuBarScrcpyCore

@Suite("ADBParser Tests")
struct ADBParserTests {
    @Test("Parses adb devices -l with wireless, USB, and offline entries")
    func testParseADBDevices() {
        let output = """
        List of devices attached
        192.168.1.50:5555      device product:panther model:Pixel_7 device:panther transport_id:4
        emulator-5554          offline transport_id:2
        R5CT123456A            device usb:1-1 product:b0q model:SM_S908B transport_id:1
        """

        let devices = ADBParser.parseADBDevices(output)
        #expect(devices.count == 3)

        #expect(devices[0].serial == "192.168.1.50:5555")
        #expect(devices[0].state == "device")
        #expect(devices[0].model == "Pixel 7")
        #expect(devices[0].isWireless == true)
        #expect(devices[0].isOnline == true)

        #expect(devices[1].serial == "emulator-5554")
        #expect(devices[1].isOnline == false)

        #expect(devices[2].serial == "R5CT123456A")
        #expect(devices[2].isWireless == false)
        #expect(devices[2].model == "SM S908B")
    }

    @Test("Parses adb mdns services output")
    func testParseMDNSServices() {
        let output = """
        List of discovered mdns services
        adb-R5CT123456A-xYz123\t_adb-tls-connect._tcp.\t192.168.1.42:38911
        """

        let services = ADBParser.parseMDNSServices(output)
        #expect(services.count == 1)
        #expect(services[0].serviceName == "adb-R5CT123456A-xYz123")
        #expect(services[0].serviceType == "_adb-tls-connect._tcp.")
        #expect(services[0].address == "192.168.1.42:38911")
    }

    @Test("Detects adb connect failure even when exit code is 0")
    func testParseConnectResultFailureOnZeroExit() {
        let result = ADBParser.parseConnectResult(
            exitCode: 0,
            stdout: "failed to connect to '192.168.1.50:5555': Connection refused\n",
            stderr: ""
        )
        switch result {
        case .success:
            Issue.record("Expected failure for 'failed to connect' stdout")
        case .failure(let err):
            #expect(err.localizedDescription.contains("failed to connect"))
        }
    }

    @Test("Accepts valid adb connect output")
    func testParseConnectResultSuccess() {
        let result = ADBParser.parseConnectResult(
            exitCode: 0,
            stdout: "connected to 192.168.1.50:5555\n",
            stderr: ""
        )
        switch result {
        case .success(let msg):
            #expect(msg == "connected to 192.168.1.50:5555")
        case .failure(let err):
            Issue.record("Unexpected failure: \(err)")
        }
    }
}

@Suite("DeviceStore Tests")
@MainActor
struct DeviceStoreTests {
    @Test("Trims whitespace and updates saved devices")
    func testAddUpdateRemoveDevice() {
        let suiteName = "MenuBarScrcpyTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = DeviceStore(userDefaults: defaults)
        store.addDevice(name: "  Pixel 7  ", ip: " 192.168.1.50:5555 ")
        #expect(store.devices.count == 1)
        #expect(store.devices[0].name == "Pixel 7")
        #expect(store.devices[0].ipAddress == "192.168.1.50:5555")

        let id = store.devices[0].id
        store.updateDevice(id: id, name: "Pixel 7 Pro", ipAddress: " 192.168.1.50:39123 ")
        #expect(store.devices[0].name == "Pixel 7 Pro")
        #expect(store.devices[0].ipAddress == "192.168.1.50:39123")

        // Reload from UserDefaults
        let reloaded = DeviceStore(userDefaults: defaults)
        #expect(reloaded.devices.count == 1)
        #expect(reloaded.devices[0].ipAddress == "192.168.1.50:39123")

        reloaded.removeDevice(id: id)
        #expect(reloaded.devices.isEmpty)
    }
}
