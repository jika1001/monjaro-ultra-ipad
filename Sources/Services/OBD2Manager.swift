import Foundation
import CoreBluetooth
import Combine

/// Real CoreBluetooth ELM327 / OBD-II BLE Telemetry Engine for Geely Monjaro 2026.
/// Compatible with OBDLink CX, Veepeak OBDCheck BLE+, Vgate iCar Pro BLE, and generic ELM327 BLE adapters.
@MainActor
final class OBD2Manager: NSObject, ObservableObject {
    enum ConnectionState: String {
        case disconnected = "غير متصل"
        case scanning = "جاري البحث عن OBD-II..."
        case connecting = "جاري الاتصال..."
        case initializing = "تهيئة ELM327..."
        case connected = "متصل بالسيارة"
        case demo = "وضع المحاكاة (Demo)"
    }

    struct DiscoveredAdapter: Identifiable {
        let id: UUID
        let name: String
        let rssi: Int
        let peripheral: CBPeripheral
    }

    @Published var state: ConnectionState = .disconnected
    @Published var speedKmh: Int = 0
    @Published var rpm: Int = 0
    @Published var coolantTempC: Int = 0
    @Published var fuelLevelPct: Int = 0
    @Published var engineLoadPct: Int = 0
    @Published var throttlePct: Int = 0
    @Published var batteryVoltage: Double = 0.0
    @Published var engineRunTimeSec: Int = 0
    @Published var intakeAirTempC: Int = 0
    @Published var boostKpa: Int = 0
    @Published var oilTempC: Int = 0
    @Published var distSinceClearKm: Int = 0

    var formattedEngineRunTime: String {
        let h = engineRunTimeSec / 3600
        let m = (engineRunTimeSec % 3600) / 60
        let s = engineRunTimeSec % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
    @Published var dtcCodes: [String] = []
    @Published var discoveredAdapters: [DiscoveredAdapter] = []
    @Published var connectedName: String? = nil
    @Published var lastRawLog: String = "جاهز للاتصال بقطعة OBD-II BLE"

    private var central: CBCentralManager!
    private var activePeripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var notifyChar: CBCharacteristic?
    private var responseBuffer = ""
    private var pollTimer: Timer?
    private var demoTimer: Timer?
    private var demoPhase: Double = 0
    private var initStep = 0
    private var pollIndex = 0

    // Common OBD-II BLE GATT Service UUIDs (OBDLink, Veepeak, Vgate, ELM327)
    private let knownServiceUUIDs: [CBUUID] = [
        CBUUID(string: "FFF0"),
        CBUUID(string: "FFE0"),
        CBUUID(string: "18F0"),
        CBUUID(string: "E7810A71-73AE-499D-8C15-FAA9AEF0C3F2"),
    ]

    private let initCommands = ["ATZ", "ATE0", "ATL0", "ATS0", "ATSP0"]
    private let pollCommands = ["010D", "010C", "0105", "012F", "0104", "0111", "011F", "010F", "010B", "015C", "0131", "ATRV"]

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func startScan() {
        if state == .demo {
            stopDemo()
            speedKmh = 0; rpm = 0; coolantTempC = 0; fuelLevelPct = 0; engineLoadPct = 0; throttlePct = 0; batteryVoltage = 0; engineRunTimeSec = 0; intakeAirTempC = 0; boostKpa = 0; oilTempC = 0; distSinceClearKm = 0
        }
        discoveredAdapters.removeAll()
        guard central.state == .poweredOn else {
            lastRawLog = "فعّل البلوتوث على الآيباد أولاً"
            return
        }
        state = .scanning
        lastRawLog = "جاري البحث عن قطع OBD-II القريبة..."
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() {
        central.stopScan()
        if state == .scanning { state = .disconnected }
    }

    func connect(to adapter: DiscoveredAdapter) {
        stopDemo()
        central.stopScan()
        activePeripheral = adapter.peripheral
        connectedName = adapter.name
        state = .connecting
        lastRawLog = "جاري الربط مع \(adapter.name)..."
        adapter.peripheral.delegate = self
        central.connect(adapter.peripheral, options: nil)
    }

    func disconnect() {
        stopDemo()
        pollTimer?.invalidate()
        pollTimer = nil
        if let p = activePeripheral {
            central.cancelPeripheralConnection(p)
        }
        activePeripheral = nil
        writeChar = nil
        notifyChar = nil
        connectedName = nil
        state = .disconnected
        speedKmh = 0; rpm = 0; engineLoadPct = 0; throttlePct = 0
        lastRawLog = "تم قطع الاتصال"
    }

    func scanFaultCodes() {
        if state == .demo {
            dtcCodes = []
            lastRawLog = "فحص الأعطال (Demo): لا توجد أعطال نشطة"
            return
        }
        guard state == .connected else { return }
        sendCommand("03")
    }

    // MARK: - Demo Simulation Mode (120Hz smooth animated drive for previewing before OBD dongle)

    func toggleDemoMode() {
        if state == .demo {
            stopDemo()
            state = .disconnected
            speedKmh = 0; rpm = 0; coolantTempC = 0; fuelLevelPct = 0; engineLoadPct = 0; throttlePct = 0; batteryVoltage = 0; engineRunTimeSec = 0; intakeAirTempC = 0; boostKpa = 0; oilTempC = 0; distSinceClearKm = 0
        } else {
            disconnect()
            state = .demo
            connectedName = "Geely Monjaro 2026 (Demo)"
            coolantTempC = 89
            fuelLevelPct = 78
            batteryVoltage = 14.2
            lastRawLog = "وضع المحاكاة نشط — يعرض بيانات قيادة حية"
            demoTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.stepDemo() }
            }
        }
    }

    private func stopDemo() {
        demoTimer?.invalidate()
        demoTimer = nil
    }

    private func stepDemo() {
        demoPhase += 0.055
        let baseSpeed = 84.0 + sin(demoPhase * 0.7) * 34.0 + cos(demoPhase * 0.25) * 14.0
        speedKmh = max(0, min(140, Int(baseSpeed)))
        let gearFactor = speedKmh < 40 ? 48.0 : (speedKmh < 80 ? 31.0 : 23.0)
        rpm = max(750, min(5800, Int(Double(speedKmh) * gearFactor + 650 + sin(demoPhase * 1.8) * 180)))
        engineLoadPct = max(12, min(88, Int(28 + sin(demoPhase * 1.1) * 24)))
        throttlePct = max(8, min(72, Int(22 + sin(demoPhase * 1.1) * 18)))
        coolantTempC = 88 + Int(sin(demoPhase * 0.15) * 2)
        batteryVoltage = 14.1 + (sin(demoPhase * 0.3) * 0.1)
        engineRunTimeSec += 1
        intakeAirTempC = 38 + Int(sin(demoPhase * 0.2) * 3)
        boostKpa = max(100, min(215, 102 + Int(Double(throttlePct) * 1.4)))
        oilTempC = 94 + Int(sin(demoPhase * 0.12) * 3)
        distSinceClearKm = 1482
    }

    // MARK: - ELM327 Protocol

    private func beginInitSequence() {
        state = .initializing
        initStep = 0
        sendNextInit()
    }

    private func sendNextInit() {
        if initStep < initCommands.count {
            let cmd = initCommands[initStep]
            initStep += 1
            sendCommand(cmd)
        } else {
            state = .connected
            lastRawLog = "متصل بنجاح — جاري قراءة بيانات المونجارو"
            startPolling()
        }
    }

    private func startPolling() {
        pollTimer?.invalidate()
        pollIndex = 0
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.18, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.state == .connected else { return }
                let cmd = self.pollCommands[self.pollIndex % self.pollCommands.count]
                self.pollIndex += 1
                self.sendCommand(cmd)
            }
        }
    }

    private func sendCommand(_ cmd: String) {
        guard let peripheral = activePeripheral, let char = writeChar else { return }
        guard let data = "\(cmd)\r".data(using: .ascii) else { return }
        let writeType: CBCharacteristicWriteType = char.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(data, for: char, type: writeType)
    }

    private func handleIncoming(_ chunk: String) {
        responseBuffer += chunk
        guard responseBuffer.contains(">") else { return }
        let full = responseBuffer
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: ">", with: "")
            .trimmingCharacters(in: .whitespaces)
        responseBuffer = ""
        if !full.isEmpty { lastRawLog = full }

        if state == .initializing {
            sendNextInit()
            return
        }
        parseELMResponse(full)
    }

    private func parseELMResponse(_ raw: String) {
        let cleaned = raw.replacingOccurrences(of: " ", with: "").uppercased()
        // Battery voltage response e.g. "14.2V"
        if cleaned.hasSuffix("V"), let v = Double(cleaned.dropLast()) {
            batteryVoltage = v
            return
        }
        // Standard Mode 01 responses start with "41"
        if let range = cleaned.range(of: "41") {
            let payload = String(cleaned[range.lowerBound...])
            guard payload.count >= 6 else { return }
            let pid = String(payload.dropFirst(2).prefix(2))
            let dataHex = String(payload.dropFirst(4))
            switch pid {
            case "0D": // Speed km/h (1 byte A)
                if let a = Int(dataHex.prefix(2), radix: 16) { speedKmh = a }
            case "0C": // RPM ((256*A + B) / 4)
                if dataHex.count >= 4,
                   let a = Int(dataHex.prefix(2), radix: 16),
                   let b = Int(dataHex.dropFirst(2).prefix(2), radix: 16) {
                    rpm = ((a * 256) + b) / 4
                }
            case "05": // Coolant temp (A - 40)
                if let a = Int(dataHex.prefix(2), radix: 16) { coolantTempC = a - 40 }
            case "2F": // Fuel level (A * 100 / 255)
                if let a = Int(dataHex.prefix(2), radix: 16) { fuelLevelPct = (a * 100) / 255 }
            case "04": // Engine load (A * 100 / 255)
                if let a = Int(dataHex.prefix(2), radix: 16) { engineLoadPct = (a * 100) / 255 }
            case "11":
                if let a = Int(dataHex.prefix(2), radix: 16) { throttlePct = (a * 100) / 255 }
            case "1F":
                if dataHex.count >= 4, let a = Int(dataHex.prefix(2), radix: 16), let b = Int(dataHex.dropFirst(2).prefix(2), radix: 16) { engineRunTimeSec = (a * 256) + b }
            case "0F":
                if let a = Int(dataHex.prefix(2), radix: 16) { intakeAirTempC = a - 40 }
            case "0B":
                if let a = Int(dataHex.prefix(2), radix: 16) { boostKpa = a }
            case "5C":
                if let a = Int(dataHex.prefix(2), radix: 16) { oilTempC = a - 40 }
            case "31":
                if dataHex.count >= 4, let a = Int(dataHex.prefix(2), radix: 16), let b = Int(dataHex.dropFirst(2).prefix(2), radix: 16) { distSinceClearKm = (a * 256) + b }
            default: break
            }
        } else if let range = cleaned.range(of: "43") {
            // Mode 03 DTC fault codes
            let hex = String(cleaned[range.upperBound...])
            var found: [String] = []
            var idx = hex.startIndex
            while hex.distance(from: idx, to: hex.endIndex) >= 4 {
                let end = hex.index(idx, offsetBy: 4)
                let codeHex = String(hex[idx..<end])
                if codeHex != "0000", let val = UInt16(codeHex, radix: 16) {
                    let prefixChars = ["P", "C", "B", "U"]
                    let p = prefixChars[Int((val >> 14) & 0x3)]
                    let d1 = (val >> 12) & 0x3
                    let rest = String(format: "%03X", val & 0x0FFF)
                    found.append("\(p)\(d1)\(rest)")
                }
                idx = end
            }
            dtcCodes = found
        }
    }
}

extension OBD2Manager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            if central.state != .poweredOn && self.state != .demo {
                self.state = .disconnected
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        guard !name.isEmpty else { return }
        let lower = name.lowercased()
        let looksLikeObd = lower.contains("obd") || lower.contains("elm") || lower.contains("veepeak")
            || lower.contains("vgate") || lower.contains("icar") || lower.contains("vlink") || lower.contains("ios-vlink")
        Task { @MainActor in
            if !self.discoveredAdapters.contains(where: { $0.id == peripheral.identifier }) {
                let item = DiscoveredAdapter(id: peripheral.identifier, name: name, rssi: RSSI.intValue, peripheral: peripheral)
                if looksLikeObd {
                    self.discoveredAdapters.insert(item, at: 0)
                } else {
                    self.discoveredAdapters.append(item)
                }
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            self.lastRawLog = "اكتشاف خدمات OBD-II..."
            peripheral.discoverServices(nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in
            self.pollTimer?.invalidate()
            self.state = .disconnected
            self.lastRawLog = "انقطع الاتصال بقطعة OBD-II"
        }
    }
}

extension OBD2Manager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            if knownServiceUUIDs.contains(service.uuid) || services.count <= 3 {
                peripheral.discoverCharacteristics(nil, for: service)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let chars = service.characteristics else { return }
        Task { @MainActor in
            for c in chars {
                if c.properties.contains(.notify) || c.properties.contains(.indicate) {
                    self.notifyChar = c
                    peripheral.setNotifyValue(true, for: c)
                }
                if c.properties.contains(.write) || c.properties.contains(.writeWithoutResponse) {
                    self.writeChar = c
                }
            }
            if self.writeChar != nil && self.notifyChar != nil && self.state == .connecting {
                self.beginInitSequence()
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value, let str = String(data: data, encoding: .ascii) else { return }
        Task { @MainActor in
            self.handleIncoming(str)
        }
    }
}
