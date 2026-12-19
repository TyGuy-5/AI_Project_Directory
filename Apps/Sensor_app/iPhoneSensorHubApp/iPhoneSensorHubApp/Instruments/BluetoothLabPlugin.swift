import SwiftUI
import Combine
import Foundation
import CoreBluetooth
import CoreLocation

// MARK: - Unified Bluetooth Scanner, GATT Explorer & iBeacon TX Lab

enum BluetoothLabTab: String, CaseIterable, Identifiable {
    case scanner = "BLE & GATT"
    case beaconRX = "iBeacon RX"
    case beacon = "TX"
    var id: String { rawValue }
}

struct RangedBeaconItem: Identifiable, Sendable {
    var id: String { "\(uuid)-\(major)-\(minor)" }
    let uuid: String
    let major: Int
    let minor: Int
    let rssi: Int
    let accuracyM: Double
    let proximityText: String
}

enum BeaconTxMode: String, CaseIterable, Identifiable {
    case gattPeripheral = "GATT Name/UUID"
    case iBeacon = "iBeacon"
    var id: String { rawValue }
}

struct BLEPeerSummary: Identifiable, Sendable {
    let id: UUID
    let name: String
    let rssi: Int
    let isConnectable: Bool
    let serviceCount: Int
    let lastSeen: Date
}

struct GATTCharRow: Identifiable, Sendable {
    let id: String
    let serviceUUID: String
    let charUUID: String
    let label: String
    let propertiesText: String
    let canRead: Bool
    let canNotify: Bool
    var isNotifying: Bool
    var latestHex: String
    var latestDecoded: String
}

@MainActor
final class BluetoothLabPlugin: NSObject, ObservableObject, InstrumentPlugin, CBCentralManagerDelegate, CBPeripheralDelegate, CBPeripheralManagerDelegate, CLLocationManagerDelegate {
    let id = "plugin.bluetoothLab"
    let title = "Bluetooth & iBeacon Lab"
    let subtitle = "BLE 5.3 RSSI, GATT Explorer & iBeacon RX/TX"
    let icon = "dot.radiowaves.left.and.right"
    let accent = LabTheme.cobalt
    let category: InstrumentCategory = .rfConnectivity
    let infoOverview = "Single unified Bluetooth Low Energy workbench: scan peripherals with RSSI & connectability, browse GATT services/characteristics with live Read/Notify decoding, range nearby iBeacons (RX), or transmit as a BLE GATT peripheral / iBeacon (TX)."
    let hardwareSource = "CoreBluetooth (CBCentralManager + CBPeripheralManager) | CoreLocation CLBeaconIdentityConstraint"
    let usageTips = "iBeacon RX requires Location permission and a matching 128-bit UUID. Changing TX parameters while broadcasting restarts the advertisement."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isScanning || isRangingBeacons || isAdvertising || activePeripheral != nil }

    @Published var activeTab: BluetoothLabTab = .scanner

    // Scanner / GATT state
    @Published var isScanning: Bool = false
    @Published var scanStatusText: String = "BLE Scanner Idle"
    @Published var peers: [BLEPeerSummary] = []
    @Published var connectedName: String? = nil
    @Published var gattStatusText: String = "Select a connectable device to inspect GATT"
    @Published var characteristics: [GATTCharRow] = []

    // Beacon TX state
    @Published var txMode: BeaconTxMode = .gattPeripheral
    @Published var localName: String = "SensorHub-Beacon"
    @Published var uuidString: String = "E2C56DB5-DFFB-48D2-B060-D0F5A71096E0"
    @Published var major: Int = 100
    @Published var minor: Int = 1
    @Published var measuredPower: Int = -59
    @Published var isAdvertising: Bool = false
    @Published var txStatusText: String = "Transmitter Idle"
    @Published var readRequestsCount: Int = 0

    // iBeacon RX ranging state
    @Published var rxUUIDString: String = "E2C56DB5-DFFB-48D2-B060-D0F5A71096E0"
    @Published var isRangingBeacons: Bool = false
    @Published var rxStatusText: String = "iBeacon Receiver Idle"
    @Published var rangedBeacons: [RangedBeaconItem] = []

    private var beaconLocationManager: CLLocationManager?
    private var activeBeaconConstraint: CLBeaconIdentityConstraint?

    private var central: CBCentralManager?
    private var peripheralCache: [UUID: CBPeripheral] = [:]
    private var peerMap: [UUID: BLEPeerSummary] = [:]
    private var activePeripheral: CBPeripheral?
    private var cbCharLookup: [String: CBCharacteristic] = [:]

    private var peripheralManager: CBPeripheralManager?
    private var pendingStartTX: Bool = false
    private var customService: CBMutableService?
    private weak var boundContext: SharedSensorContext?

    func toggleScan() {
        if isScanning { stopScan() } else { startScan() }
    }

    private func startScan() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: nil)
        }
        guard let c = central else { return }
        if c.state == .poweredOff {
            scanStatusText = "Bluetooth is powered off"
            isScanning = false
            return
        }
        if c.state == .unauthorized {
            scanStatusText = "Bluetooth permission denied"
            isScanning = false
            return
        }
        peerMap.removeAll()
        peers.removeAll()
        peripheralCache.removeAll()
        isScanning = true
        boundContext?.setPluginActive(id, isActive: isRunning)
        if c.state == .poweredOn {
            scanStatusText = "Scanning Bluetooth 5.3 peripherals..."
            c.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        } else {
            scanStatusText = "Initializing Bluetooth radio..."
        }
    }

    func stopScan() {
        central?.stopScan()
        isScanning = false
        scanStatusText = "Scan Paused"
        boundContext?.setPluginActive(id, isActive: isRunning)
    }

    func connect(to peerID: UUID) {
        guard let p = peripheralCache[peerID], let c = central else { return }
        stopScan()
        disconnect(resetStatus: false)
        activePeripheral = p
        p.delegate = self
        gattStatusText = "Connecting to \(p.name ?? "device")..."
        boundContext?.setPluginActive(id, isActive: true)
        c.connect(p, options: nil)
    }

    func disconnect(resetStatus: Bool = true) {
        if let p = activePeripheral {
            central?.cancelPeripheralConnection(p)
        }
        activePeripheral = nil
        connectedName = nil
        characteristics.removeAll()
        cbCharLookup.removeAll()
        if resetStatus {
            gattStatusText = "Disconnected"
        }
        boundContext?.setPluginActive(id, isActive: isRunning)
    }

    func readCharacteristic(_ rowID: String) {
        guard let p = activePeripheral, let c = cbCharLookup[rowID] else { return }
        p.readValue(for: c)
    }

    func toggleNotify(_ rowID: String) {
        guard let p = activePeripheral, let c = cbCharLookup[rowID],
              let idx = characteristics.firstIndex(where: { $0.id == rowID }) else { return }
        let next = !characteristics[idx].isNotifying
        p.setNotifyValue(next, for: c)
    }

    // MARK: Beacon / GATT Peripheral TX

    func randomizeUUID() {
        uuidString = UUID().uuidString
        restartAdvertisingIfLive()
    }

    func restartAdvertisingIfLive() {
        if isAdvertising {
            stopAdvertising(resetStatus: false)
            startAdvertising()
        }
    }

    func toggleAdvertising() {
        if isAdvertising { stopAdvertising() } else { startAdvertising() }
    }

    private func startAdvertising() {
        if peripheralManager == nil {
            peripheralManager = CBPeripheralManager(delegate: self, queue: nil)
        }
        guard let pm = peripheralManager else { return }
        pendingStartTX = true
        if pm.state == .poweredOn {
            beginBroadcast(using: pm)
        } else if pm.state == .poweredOff {
            pendingStartTX = false
            txStatusText = "Bluetooth Powered Off"
        } else if pm.state == .unauthorized {
            pendingStartTX = false
            txStatusText = "Bluetooth Permission Denied"
        } else {
            txStatusText = "Waiting for Bluetooth radio..."
        }
    }

    private func beginBroadcast(using pm: CBPeripheralManager) {
        pm.stopAdvertising()
        pm.removeAllServices()
        readRequestsCount = 0
        guard let uuid = UUID(uuidString: uuidString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            pendingStartTX = false
            txStatusText = "Invalid 128-bit UUID"
            return
        }

        switch txMode {
        case .iBeacon:
            pendingStartTX = false
            let clampedPower = Int8(clamping: Swift.max(-100, Swift.min(-20, measuredPower)))
            let region = CLBeaconRegion(
                uuid: uuid,
                major: CLBeaconMajorValue(clamping: Swift.max(0, Swift.min(65535, major))),
                minor: CLBeaconMinorValue(clamping: Swift.max(0, Swift.min(65535, minor))),
                identifier: "com.sensorhub.ibeacon"
            )
            let data = region.peripheralData(withMeasuredPower: NSNumber(value: clampedPower)) as? [String: Any] ?? [:]
            pm.startAdvertising(data)
            isAdvertising = true
            txStatusText = "Transmitting iBeacon (\(major)/\(minor))"
            boundContext?.setPluginActive(id, isActive: true)

        case .gattPeripheral:
            let svcUUID = CBUUID(string: uuid.uuidString)
            let char = CBMutableCharacteristic(type: CBUUID(string: "FF01"), properties: [.read], value: nil, permissions: [.readable])
            let service = CBMutableService(type: svcUUID, primary: true)
            service.characteristics = [char]
            customService = service
            // Wait for peripheralManager(_:didAdd:error:) before advertising!
            txStatusText = "Registering GATT service..."
            pm.add(service)
        }
    }

    func stopAdvertising(resetStatus: Bool = true) {
        pendingStartTX = false
        peripheralManager?.stopAdvertising()
        peripheralManager?.removeAllServices()
        customService = nil
        isAdvertising = false
        if resetStatus { txStatusText = "Transmitter Idle" }
        boundContext?.setPluginActive(id, isActive: isRunning)
    }

    func toggleBeaconRanging() {
        if isRangingBeacons { stopBeaconRanging() } else { startBeaconRanging() }
    }

    func startBeaconRanging() {
        guard let uuid = UUID(uuidString: rxUUIDString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            rxStatusText = "Invalid 128-bit UUID"
            return
        }
        if beaconLocationManager == nil {
            let mgr = CLLocationManager()
            mgr.delegate = self
            beaconLocationManager = mgr
        }
        guard let mgr = beaconLocationManager else { return }
        switch mgr.authorizationStatus {
        case .notDetermined:
            rxStatusText = "Requesting Location permission..."
            isRangingBeacons = true
            mgr.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            beginRanging(uuid: uuid, manager: mgr)
        default:
            isRangingBeacons = false
            rxStatusText = "Enable Location access for iBeacon RX"
        }
    }

    private func beginRanging(uuid: UUID, manager: CLLocationManager) {
        if let old = activeBeaconConstraint {
            manager.stopRangingBeacons(satisfying: old)
        }
        let constraint = CLBeaconIdentityConstraint(uuid: uuid)
        activeBeaconConstraint = constraint
        isRangingBeacons = true
        rxStatusText = "Ranging \(uuid.uuidString.prefix(8))..."
        manager.startRangingBeacons(satisfying: constraint)
        boundContext?.setPluginActive(id, isActive: true)
    }

    func stopBeaconRanging(resetStatus: Bool = true) {
        if let old = activeBeaconConstraint {
            beaconLocationManager?.stopRangingBeacons(satisfying: old)
            activeBeaconConstraint = nil
        }
        isRangingBeacons = false
        if resetStatus { rxStatusText = "iBeacon Receiver Idle" }
        boundContext?.setPluginActive(id, isActive: isRunning)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self, self.isRangingBeacons else { return }
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                if let uuid = UUID(uuidString: self.rxUUIDString.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    self.beginRanging(uuid: uuid, manager: manager)
                }
            } else if status == .denied || status == .restricted {
                self.stopBeaconRanging(resetStatus: false)
                self.rxStatusText = "Location permission denied"
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didRange beacons: [CLBeacon], satisfying beaconConstraint: CLBeaconIdentityConstraint) {
        let mapped: [RangedBeaconItem] = beacons.map { b in
            let prox: String
            switch b.proximity {
            case .immediate: prox = "Immediate"
            case .near:      prox = "Near"
            case .far:       prox = "Far"
            default:         prox = "Unknown"
            }
            return RangedBeaconItem(
                uuid: b.uuid.uuidString,
                major: b.major.intValue,
                minor: b.minor.intValue,
                rssi: b.rssi,
                accuracyM: b.accuracy,
                proximityText: prox
            )
        }.sorted { $0.rssi > $1.rssi }
        Task { @MainActor [weak self] in
            guard let self, self.isRangingBeacons else { return }
            self.rangedBeacons = mapped
            self.rxStatusText = mapped.isEmpty ? "Ranging... no matching beacons" : "\(mapped.count) beacon(s) in range"
        }
    }

    func pause() {
        stopScan()
        disconnect(resetStatus: false)
        stopAdvertising(resetStatus: false)
        stopBeaconRanging(resetStatus: false)
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(BluetoothLabView(plugin: self, compact: compact))
    }

    // MARK: CBCentralManagerDelegate

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch state {
            case .poweredOn:
                if self.isScanning {
                    self.scanStatusText = "Scanning Bluetooth 5.3 peripherals..."
                    central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
                } else {
                    self.scanStatusText = "Bluetooth Ready"
                }
            case .poweredOff:
                self.isScanning = false
                self.scanStatusText = "Bluetooth Powered Off"
            case .unauthorized:
                self.isScanning = false
                self.scanStatusText = "Bluetooth Permission Denied"
            default:
                self.scanStatusText = "Bluetooth Unavailable"
            }
            self.boundContext?.setPluginActive(self.id, isActive: self.isRunning)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let pid = peripheral.identifier
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = peripheral.name ?? advName ?? "BLE \(pid.uuidString.prefix(4))"
        let rssiVal = RSSI.intValue
        guard rssiVal < 0 else { return }
        let connectable = (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? false
        let svcCount = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?.count ?? 0

        Task { @MainActor [weak self] in
            guard let self, self.isScanning else { return }
            self.peripheralCache[pid] = peripheral
            self.peerMap[pid] = BLEPeerSummary(id: pid, name: name, rssi: rssiVal, isConnectable: connectable, serviceCount: svcCount, lastSeen: Date())
            self.peers = self.peerMap.values.sorted { $0.rssi > $1.rssi }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let pid = peripheral.identifier
        let name = peripheral.name ?? "BLE Device"
        Task { @MainActor [weak self] in
            guard let self, self.activePeripheral?.identifier == pid else { return }
            self.connectedName = name
            self.gattStatusText = "Connected to \(name) — discovering GATT..."
            peripheral.discoverServices(nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let pid = peripheral.identifier
        let msg = error?.localizedDescription ?? "Connection failed"
        Task { @MainActor [weak self] in
            guard let self, self.activePeripheral?.identifier == pid else { return }
            self.activePeripheral = nil
            self.connectedName = nil
            self.characteristics.removeAll()
            self.cbCharLookup.removeAll()
            self.gattStatusText = "Connect failed: \(msg)"
            self.boundContext?.setPluginActive(self.id, isActive: self.isRunning)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let pid = peripheral.identifier
        Task { @MainActor [weak self] in
            guard let self, self.activePeripheral?.identifier == pid else { return }
            self.activePeripheral = nil
            self.connectedName = nil
            self.characteristics.removeAll()
            self.cbCharLookup.removeAll()
            self.gattStatusText = error.map { "Disconnected: \($0.localizedDescription)" } ?? "Disconnected"
            self.boundContext?.setPluginActive(self.id, isActive: self.isRunning)
        }
    }

    // MARK: CBPeripheralDelegate

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let pid = peripheral.identifier
        if let error {
            let msg = error.localizedDescription
            Task { @MainActor [weak self] in
                guard let self, self.activePeripheral?.identifier == pid else { return }
                self.gattStatusText = "Service error: \(msg)"
            }
            return
        }
        guard let services = peripheral.services, !services.isEmpty else {
            Task { @MainActor [weak self] in
                guard let self, self.activePeripheral?.identifier == pid else { return }
                self.gattStatusText = "No GATT services exposed"
            }
            return
        }
        for svc in services {
            peripheral.discoverCharacteristics(nil, for: svc)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let pid = peripheral.identifier
        guard error == nil, let chars = service.characteristics else { return }
        let svcUUID = service.uuid.uuidString
        let rows: [(key: String, char: CBCharacteristic, row: GATTCharRow)] = chars.enumerated().map { idx, c in
            let rowID = "\(svcUUID)::\(c.uuid.uuidString)::\(idx)"
            var props: [String] = []
            if c.properties.contains(.read) { props.append("R") }
            if c.properties.contains(.write) { props.append("W") }
            if c.properties.contains(.notify) { props.append("N") }
            if c.properties.contains(.indicate) { props.append("I") }
            let row = GATTCharRow(
                id: rowID,
                serviceUUID: svcUUID,
                charUUID: c.uuid.uuidString,
                label: Self.describeUUID(c.uuid.uuidString),
                propertiesText: props.joined(separator: "/"),
                canRead: c.properties.contains(.read),
                canNotify: c.properties.contains(.notify) || c.properties.contains(.indicate),
                isNotifying: c.isNotifying,
                latestHex: "--",
                latestDecoded: "--"
            )
            return (rowID, c, row)
        }
        Task { @MainActor [weak self] in
            guard let self, self.activePeripheral?.identifier == pid else { return }
            for item in rows {
                self.cbCharLookup[item.key] = item.char
                if !self.characteristics.contains(where: { $0.id == item.key }) {
                    self.characteristics.append(item.row)
                }
            }
            self.gattStatusText = "Discovered \(self.characteristics.count) characteristics"
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let pid = peripheral.identifier
        guard error == nil, let data = characteristic.value else { return }
        let uuidStr = characteristic.uuid.uuidString
        let svcStr = characteristic.service?.uuid.uuidString ?? ""
        let hex = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        let decoded = Self.decodeData(uuid: uuidStr, data: data)

        Task { @MainActor [weak self] in
            guard let self, self.activePeripheral?.identifier == pid else { return }
            if let idx = self.characteristics.firstIndex(where: { $0.serviceUUID == svcStr && $0.charUUID == uuidStr }) {
                self.characteristics[idx].latestHex = hex.isEmpty ? "(empty)" : hex
                self.characteristics[idx].latestDecoded = decoded
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        let pid = peripheral.identifier
        let uuidStr = characteristic.uuid.uuidString
        let svcStr = characteristic.service?.uuid.uuidString ?? ""
        let notifying = characteristic.isNotifying
        Task { @MainActor [weak self] in
            guard let self, self.activePeripheral?.identifier == pid else { return }
            if let idx = self.characteristics.firstIndex(where: { $0.serviceUUID == svcStr && $0.charUUID == uuidStr }) {
                self.characteristics[idx].isNotifying = notifying
            }
        }
    }

    // MARK: CBPeripheralManagerDelegate

    nonisolated func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        let state = peripheral.state
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch state {
            case .poweredOn:
                if self.pendingStartTX { self.beginBroadcast(using: peripheral) }
                else if !self.isAdvertising { self.txStatusText = "TX Radio Ready" }
            case .poweredOff:
                self.pendingStartTX = false
                self.isAdvertising = false
                self.txStatusText = "Bluetooth Powered Off"
            case .unauthorized:
                self.pendingStartTX = false
                self.isAdvertising = false
                self.txStatusText = "Bluetooth Permission Denied"
            default:
                self.pendingStartTX = false
                self.txStatusText = "Bluetooth Unavailable"
            }
            self.boundContext?.setPluginActive(self.id, isActive: self.isRunning)
        }
    }

    nonisolated func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        let errMsg = error?.localizedDescription
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let errMsg {
                self.pendingStartTX = false
                self.isAdvertising = false
                self.txStatusText = "GATT Add Error: \(errMsg)"
                return
            }
            guard self.pendingStartTX, self.txMode == .gattPeripheral else { return }
            self.pendingStartTX = false
            let trimmedName = self.localName.trimmingCharacters(in: .whitespacesAndNewlines)
            let advName = trimmedName.isEmpty ? "SensorHub" : trimmedName
            peripheral.startAdvertising([
                CBAdvertisementDataLocalNameKey: advName,
                CBAdvertisementDataServiceUUIDsKey: [service.uuid]
            ])
            self.isAdvertising = true
            self.txStatusText = "Advertising \"\(advName)\""
            self.boundContext?.setPluginActive(self.id, isActive: true)
        }
    }

    nonisolated func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        guard let msg = error?.localizedDescription else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isAdvertising = false
            self.pendingStartTX = false
            self.txStatusText = "Advertise error: \(msg)"
            self.boundContext?.setPluginActive(self.id, isActive: self.isRunning)
        }
    }

    nonisolated func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        guard request.characteristic.uuid == CBUUID(string: "FF01") else {
            peripheral.respond(to: request, withResult: .attributeNotFound)
            return
        }
        let payload = Data("SENSORHUB-OK".utf8)
        guard request.offset <= payload.count else {
            peripheral.respond(to: request, withResult: .invalidOffset)
            return
        }
        request.value = payload.subdata(in: request.offset..<payload.count)
        peripheral.respond(to: request, withResult: .success)
        Task { @MainActor [weak self] in
            self?.readRequestsCount += 1
        }
    }

    nonisolated private static func describeUUID(_ uuid: String) -> String {
        switch uuid.uppercased() {
        case "2A19": return "Battery Level"
        case "2A29": return "Manufacturer"
        case "2A24": return "Model Number"
        case "2A37": return "Heart Rate"
        case "2A6E": return "Temperature"
        case "2A6F": return "Humidity"
        default: return uuid
        }
    }

    nonisolated private static func decodeData(uuid: String, data: Data) -> String {
        let u = uuid.uppercased()
        if u == "2A19", let first = data.first { return "\(first)%" }
        if u == "2A37", data.count >= 2 {
            let flags = data[0]
            if (flags & 0x01) == 0 { return "\(data[1]) BPM" }
            if data.count >= 3 { return "\(UInt16(data[1]) | (UInt16(data[2]) << 8)) BPM" }
        }
        if (u == "2A6E" || u == "2A6F"), data.count >= 2 {
            let raw = Int16(bitPattern: UInt16(data[0]) | (UInt16(data[1]) << 8))
            return u == "2A6E" ? String(format: "%.2f C", Double(raw) / 100.0) : String(format: "%.2f%%", Double(UInt16(bitPattern: raw)) / 100.0)
        }
        if data.count >= 3, data.allSatisfy({ $0 >= 32 && $0 <= 126 }), let str = String(data: data, encoding: .utf8) {
            return str
        }
        if data.count == 1 { return "uint8: \(data[0])" }
        return "\(data.count) bytes"
    }
}

private struct BluetoothLabView: View {
    @ObservedObject var plugin: BluetoothLabPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabSegmentBar(items: BluetoothLabTab.allCases, selection: $plugin.activeTab, title: \.rawValue, accent: plugin.accent)

            switch plugin.activeTab {
            case .scanner:
                scannerSection
            case .beaconRX:
                beaconRXSection
            case .beacon:
                beaconSection
            }
        }
    }

    private var scannerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(plugin.connectedName.map { "Connected: \($0)" } ?? plugin.scanStatusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(2)
                Spacer()
                if plugin.connectedName != nil {
                    Button("Disconnect") { plugin.disconnect() }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, isActive: true))
                } else {
                    Button(plugin.isScanning ? "Stop" : "Scan BLE") { plugin.toggleScan() }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: plugin.isScanning))
                }
            }

            if !compact {
                if plugin.connectedName != nil {
                    Text(plugin.gattStatusText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.cobalt)

                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(plugin.characteristics) { row in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(row.label)
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(LabTheme.primaryText)
                                        Spacer()
                                        Text(row.propertiesText)
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(LabTheme.cobalt)
                                    }
                                    Text("VAL: \(row.latestDecoded) | HEX: \(row.latestHex)")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(LabTheme.secondaryText)
                                        .lineLimit(1)
                                    HStack(spacing: 6) {
                                        if row.canRead {
                                            Button("Read") { plugin.readCharacteristic(row.id) }
                                                .font(.system(size: 11, weight: .bold))
                                                .padding(.horizontal, 10)
                                                .frame(minHeight: 30)
                                                .background(LabTheme.cobalt.opacity(0.12))
                                                .foregroundStyle(LabTheme.cobalt)
                                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                        }
                                        if row.canNotify {
                                            Button(row.isNotifying ? "Stop Notify" : "Notify") { plugin.toggleNotify(row.id) }
                                                .font(.system(size: 11, weight: .bold))
                                                .padding(.horizontal, 10)
                                                .frame(minHeight: 30)
                                                .background(row.isNotifying ? LabTheme.emerald : LabTheme.wellSurface)
                                                .foregroundStyle(row.isNotifying ? .white : LabTheme.primaryText)
                                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                        }
                                    }
                                }
                                .padding(9)
                                .background(LabTheme.cardSurface)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                    .frame(maxHeight: 220)
                    .padding(6)
                    .background(LabTheme.wellSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                } else if !plugin.peers.isEmpty {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(plugin.peers) { peer in
                                Button {
                                    if peer.isConnectable { plugin.connect(to: peer.id) }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(peer.name)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(LabTheme.primaryText)
                                                .lineLimit(1)
                                            Text(peer.isConnectable ? "Connectable · \(peer.serviceCount) svc" : "Broadcast only")
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(peer.isConnectable ? LabTheme.emerald : LabTheme.secondaryText)
                                        }
                                        Spacer()
                                        Text("\(peer.rssi) dBm")
                                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                                            .monospacedDigit()
                                            .foregroundStyle(peer.rssi > -65 ? LabTheme.emerald : LabTheme.cobalt)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(LabTheme.cardSurface)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxHeight: 220)
                    .padding(6)
                    .background(LabTheme.wellSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    private var beaconRXSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(plugin.rxStatusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(2)
                Spacer()
                Button(plugin.isRangingBeacons ? "Stop RX" : "Range") { plugin.toggleBeaconRanging() }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isRangingBeacons ? LabTheme.crimson : LabTheme.teal, isActive: plugin.isRangingBeacons))
            }

            if !compact {
                HStack(spacing: 8) {
                    TextField("iBeacon UUID", text: $plugin.rxUUIDString)
                        .font(.system(size: 11, design: .monospaced))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                    Button("Use TX") { plugin.rxUUIDString = plugin.uuidString }
                        .font(.system(size: 10.5, weight: .bold))
                        .padding(.horizontal, 9)
                        .frame(minHeight: 34)
                        .background(LabTheme.wellSurface)
                        .foregroundStyle(LabTheme.primaryText)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                if plugin.rangedBeacons.isEmpty {
                    Text("No iBeacons matched yet. Standard Apple AirLocate UUID is pre-filled.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(LabTheme.secondaryText)
                } else {
                    ForEach(plugin.rangedBeacons) { b in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Maj \(b.major) · Min \(b.minor)")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(LabTheme.primaryText)
                                Text("\(b.proximityText) · \(b.accuracyM >= 0 ? String(format: "%.2f m", b.accuracyM) : "--")")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(LabTheme.secondaryText)
                            }
                            Spacer()
                            Text("\(b.rssi) dBm")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(b.rssi > -65 ? LabTheme.emerald : LabTheme.cobalt)
                        }
                        .padding(8)
                        .background(LabTheme.wellSurface, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }

    private var beaconSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(plugin.txStatusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Button(plugin.isAdvertising ? "Stop TX" : "Start TX") { plugin.toggleAdvertising() }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isAdvertising ? LabTheme.crimson : LabTheme.navy, isActive: plugin.isAdvertising))
            }

            if !compact {
                LabSegmentBar(
                    items: BeaconTxMode.allCases,
                    selection: Binding(
                        get: { plugin.txMode },
                        set: { plugin.txMode = $0; plugin.restartAdvertisingIfLive() }
                    ),
                    title: \.rawValue,
                    accent: LabTheme.navy
                )

                HStack(spacing: 8) {
                    TextField("Advertised Name", text: $plugin.localName)
                        .font(.system(size: 12, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: plugin.localName) { _, _ in plugin.restartAdvertisingIfLive() }
                    Button("New UUID") { plugin.randomizeUUID() }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 34)
                        .background(LabTheme.wellSurface)
                        .foregroundStyle(LabTheme.primaryText)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                TextField("128-bit UUID", text: $plugin.uuidString)
                    .font(.system(size: 11, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: plugin.uuidString) { _, _ in plugin.restartAdvertisingIfLive() }

                if plugin.txMode == .iBeacon {
                    HStack(spacing: 10) {
                        Stepper("Maj: \(plugin.major)", value: $plugin.major, in: 0...65535)
                            .font(.system(size: 11, design: .monospaced))
                            .onChange(of: plugin.major) { _, _ in plugin.restartAdvertisingIfLive() }
                        Stepper("Min: \(plugin.minor)", value: $plugin.minor, in: 0...65535)
                            .font(.system(size: 11, design: .monospaced))
                            .onChange(of: plugin.minor) { _, _ in plugin.restartAdvertisingIfLive() }
                    }
                    HStack {
                        Text("Tx Power: \(plugin.measuredPower) dBm")
                            .font(.system(size: 11, design: .monospaced))
                        Slider(
                            value: Binding(
                                get: { Double(plugin.measuredPower) },
                                set: { plugin.measuredPower = Int($0); plugin.restartAdvertisingIfLive() }
                            ),
                            in: -90...(-20), step: 1
                        )
                    }
                } else {
                    HStack(spacing: 10) {
                        MetricCell(label: "ADVERTISED NAME", value: plugin.localName.isEmpty ? "SensorHub" : plugin.localName)
                        MetricCell(label: "GATT READS", value: "\(plugin.readRequestsCount)")
                    }
                }
            }
        }
    }
}
