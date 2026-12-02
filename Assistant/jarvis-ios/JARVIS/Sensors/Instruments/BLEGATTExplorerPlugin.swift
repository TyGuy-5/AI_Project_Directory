import SwiftUI
import Combine
import Foundation
import CoreBluetooth

struct DiscoveredGATTPeripheral: Identifiable {
    let id: UUID
    let name: String
    let rssi: Int
    let isConnectable: Bool
    let peripheral: CBPeripheral
}

struct GATTCharacteristicRow: Identifiable {
    let id: String
    let serviceUUID: String
    let serviceName: String
    let charUUID: String
    let charName: String
    let propertiesText: String
    let canRead: Bool
    let canNotify: Bool
    var isNotifying: Bool
    var hexValue: String
    var decodedValue: String
}

@MainActor
final class BLEGATTExplorerPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.bleGATTExplorer"
    let title = "BLE GATT Service Explorer"
    let subtitle = "Connect to BLE peripherals, inspect UUIDs & subscribe to notifications"
    let icon = "antenna.radiowaves.left.and.right"
    let accent = LabTheme.teal
    let category = InstrumentCategory.rfConnectivity

    let infoOverview = "Connects directly to discovered Bluetooth Low Energy peripherals to enumerate GATT services and characteristics, decode standard SIG profiles (Battery Level, Device Info, Heart Rate, Environmental Sensing), read raw hex/UTF-8 payloads, and subscribe to live Notify/Indicate streams."
    let hardwareSource = "Bluetooth 5.3 Radio | CoreBluetooth CBCentralManager & CBPeripheral"
    let usageTips = "Tap Scan to list nearby connectable BLE devices. Tap Connect on a peripheral to inspect its GATT tree, then tap Read or Notify on individual characteristics."

    @Published var isScanning: Bool = false
    @Published var statusText: String = "Bluetooth Ready"
    @Published var peripherals: [DiscoveredGATTPeripheral] = []
    @Published var connectedPeripheralName: String? = nil
    @Published var characteristics: [GATTCharacteristicRow] = []

    private var central: CBCentralManager?
    private var activePeripheral: CBPeripheral?
    private var peripheralCache: [UUID: DiscoveredGATTPeripheral] = [:]
    private var cbCharLookup: [String: CBCharacteristic] = [:]

    func toggleScan() {
        if isScanning { stopScan() } else { startScan() }
    }

    func startScan() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: nil)
        }
        peripheralCache.removeAll()
        peripherals.removeAll()
        isScanning = true
        if central?.state == .poweredOn {
            statusText = "Scanning BLE peripherals..."
            central?.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        } else {
            statusText = "Waiting for Bluetooth power..."
        }
    }

    func stopScan() {
        central?.stopScan()
        isScanning = false
        if connectedPeripheralName == nil {
            statusText = "Scan paused (\(peripherals.count) devices)"
        }
    }

    func connect(to item: DiscoveredGATTPeripheral) {
        stopScan()
        disconnect()
        activePeripheral = item.peripheral
        item.peripheral.delegate = self
        statusText = "Connecting to \(item.name)..."
        central?.connect(item.peripheral, options: nil)
    }

    func disconnect() {
        if let p = activePeripheral {
            central?.cancelPeripheralConnection(p)
        }
        activePeripheral = nil
        connectedPeripheralName = nil
        characteristics.removeAll()
        cbCharLookup.removeAll()
        statusText = "Disconnected"
    }

    func readCharacteristic(rowID: String) {
        guard let p = activePeripheral, let c = cbCharLookup[rowID] else { return }
        p.readValue(for: c)
    }

    func toggleNotify(rowID: String) {
        guard let p = activePeripheral, let c = cbCharLookup[rowID] else { return }
        p.setNotifyValue(!c.isNotifying, for: c)
    }

    func pause() {
        stopScan()
        disconnect()
    }

    func resume() {}

    nonisolated private static func describeUUID(_ uuid: CBUUID) -> String {
        switch uuid.uuidString.uppercased() {
        case "180F": return "Battery Service"
        case "2A19": return "Battery Level"
        case "180A": return "Device Information"
        case "2A29": return "Manufacturer Name"
        case "2A24": return "Model Number"
        case "2A25": return "Serial Number"
        case "2A26": return "Firmware Revision"
        case "180D": return "Heart Rate"
        case "2A37": return "Heart Rate Measurement"
        case "181A": return "Environmental Sensing"
        case "2A6E": return "Temperature"
        case "2A6F": return "Humidity"
        case "1800": return "Generic Access"
        case "2A00": return "Device Name"
        default: return uuid.uuidString
        }
    }

    nonisolated private static func decodeData(_ data: Data?, uuid: String) -> (hex: String, decoded: String) {
        guard let data, !data.isEmpty else { return ("--", "--") }
        let hex = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        if uuid.uppercased() == "2A19", let first = data.first {
            return (hex, "\(first)%")
        }
        if uuid.uppercased() == "2A6E", data.count >= 2 {
            let raw = Int16(bitPattern: UInt16(data[0]) | (UInt16(data[1]) << 8))
            return (hex, String(format: "%.2f °C", Double(raw) / 100.0))
        }
        if let str = String(data: data, encoding: .utf8),
           str.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value < 127 }) {
            return (hex, str)
        }
        if data.count == 1 { return (hex, "UInt8: \(data[0])") }
        if data.count == 2 {
            let v = UInt16(data[0]) | (UInt16(data[1]) << 8)
            return (hex, "UInt16: \(v)")
        }
        return (hex, "\(data.count) bytes")
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(BLEGATTExplorerView(plugin: self, compact: compact))
    }
}

extension BLEGATTExplorerPlugin: CBCentralManagerDelegate, CBPeripheralDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        Task { @MainActor [weak self] in
            guard let self else { return }
            if state == .poweredOn && self.isScanning {
                self.statusText = "Scanning BLE peripherals..."
                self.central?.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
            } else if state == .unauthorized {
                self.statusText = "Bluetooth permission denied"
                self.isScanning = false
            } else if state == .poweredOff {
                self.statusText = "Bluetooth radio is off"
                self.isScanning = false
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let id = peripheral.identifier
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = advName ?? peripheral.name ?? "Unnamed BLE"
        let rssiVal = RSSI.intValue
        let connectable = (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? true
        guard rssiVal > -98 && rssiVal < 20 else { return }

        Task { @MainActor [weak self] in
            guard let self else { return }
            let item = DiscoveredGATTPeripheral(id: id, name: name, rssi: rssiVal, isConnectable: connectable, peripheral: peripheral)
            self.peripheralCache[id] = item
            self.peripherals = self.peripheralCache.values.sorted { $0.rssi > $1.rssi }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let name = peripheral.name ?? "BLE Device"
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.connectedPeripheralName = name
            self.statusText = "Connected to \(name) — discovering GATT..."
            peripheral.discoverServices(nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription ?? "Connection failed"
        Task { @MainActor [weak self] in
            self?.statusText = "Failed: \(msg)"
            self?.connectedPeripheralName = nil
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor [weak self] in
            self?.connectedPeripheralName = nil
            self?.statusText = "Disconnected"
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let services = peripheral.services ?? []
        for s in services {
            peripheral.discoverCharacteristics(nil, for: s)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let serviceUUID = service.uuid.uuidString
        let serviceName = Self.describeUUID(service.uuid)
        let chars = service.characteristics ?? []

        Task { @MainActor [weak self] in
            guard let self else { return }
            for c in chars {
                let rowID = "\(serviceUUID)::\(c.uuid.uuidString)"
                self.cbCharLookup[rowID] = c
                var props: [String] = []
                if c.properties.contains(.read) { props.append("R") }
                if c.properties.contains(.write) || c.properties.contains(.writeWithoutResponse) { props.append("W") }
                if c.properties.contains(.notify) { props.append("N") }
                if c.properties.contains(.indicate) { props.append("I") }

                let decoded = Self.decodeData(c.value, uuid: c.uuid.uuidString)
                let row = GATTCharacteristicRow(
                    id: rowID,
                    serviceUUID: serviceUUID,
                    serviceName: serviceName,
                    charUUID: c.uuid.uuidString,
                    charName: Self.describeUUID(c.uuid),
                    propertiesText: props.joined(separator: "/"),
                    canRead: c.properties.contains(.read),
                    canNotify: c.properties.contains(.notify) || c.properties.contains(.indicate),
                    isNotifying: c.isNotifying,
                    hexValue: decoded.hex,
                    decodedValue: decoded.decoded
                )
                if let idx = self.characteristics.firstIndex(where: { $0.id == rowID }) {
                    self.characteristics[idx] = row
                } else {
                    self.characteristics.append(row)
                }
                if c.properties.contains(.read) {
                    peripheral.readValue(for: c)
                }
            }
            self.statusText = "\(self.characteristics.count) GATT characteristics"
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let sUUID = characteristic.service?.uuid.uuidString ?? ""
        let cUUID = characteristic.uuid.uuidString
        let rowID = "\(sUUID)::\(cUUID)"
        let decoded = Self.decodeData(characteristic.value, uuid: cUUID)
        let notifying = characteristic.isNotifying

        Task { @MainActor [weak self] in
            guard let self else { return }
            if let idx = self.characteristics.firstIndex(where: { $0.id == rowID }) {
                self.characteristics[idx].hexValue = decoded.hex
                self.characteristics[idx].decodedValue = decoded.decoded
                self.characteristics[idx].isNotifying = notifying
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        let sUUID = characteristic.service?.uuid.uuidString ?? ""
        let rowID = "\(sUUID)::\(characteristic.uuid.uuidString)"
        let notifying = characteristic.isNotifying
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let idx = self.characteristics.firstIndex(where: { $0.id == rowID }) {
                self.characteristics[idx].isNotifying = notifying
            }
        }
    }
}

private struct BLEGATTExplorerView: View {
    @ObservedObject var plugin: BLEGATTExplorerPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.connectedPeripheralName ?? "\(plugin.peripherals.count) BLE Devices")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                if plugin.connectedPeripheralName != nil {
                    Button("Disconnect") { plugin.disconnect() }
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 38)
                        .background(LabTheme.crimson.opacity(0.14))
                        .foregroundStyle(LabTheme.crimson)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Button(plugin.isScanning ? "Stop" : "Scan") { plugin.toggleScan() }
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 38)
                        .background(plugin.isScanning ? LabTheme.amber.opacity(0.14) : LabTheme.teal.opacity(0.14))
                        .foregroundStyle(plugin.isScanning ? LabTheme.amber : LabTheme.teal)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }

            if !compact {
                if plugin.connectedPeripheralName != nil {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(plugin.characteristics) { row in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("\(row.serviceName) -> \(row.charName)")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(LabTheme.primaryText)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(row.propertiesText)
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(LabTheme.teal)
                                    }
                                    HStack {
                                        Text(row.decodedValue)
                                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                                            .foregroundStyle(LabTheme.cobalt)
                                        Spacer()
                                        if row.canRead {
                                            Button("Read") { plugin.readCharacteristic(rowID: row.id) }
                                                .font(.system(size: 10, weight: .bold))
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 4)
                                                .background(LabTheme.cobalt.opacity(0.12))
                                                .foregroundStyle(LabTheme.cobalt)
                                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                        }
                                        if row.canNotify {
                                            Button(row.isNotifying ? "Subscribed" : "Notify") { plugin.toggleNotify(rowID: row.id) }
                                                .font(.system(size: 10, weight: .bold))
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 4)
                                                .background(row.isNotifying ? LabTheme.emerald.opacity(0.18) : LabTheme.wellSurface)
                                                .foregroundStyle(row.isNotifying ? LabTheme.emerald : LabTheme.primaryText)
                                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                        }
                                    }
                                    Text("HEX: \(row.hexValue)")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(LabTheme.secondaryText)
                                        .lineLimit(1)
                                }
                                .padding(8)
                                .background(LabTheme.wellSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                    .frame(height: 190)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(plugin.peripherals.prefix(30)) { item in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(LabTheme.primaryText)
                                            .lineLimit(1)
                                        Text("\(item.rssi) dBm | \(item.isConnectable ? "Connectable" : "Beacon Only")")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(LabTheme.secondaryText)
                                    }
                                    Spacer()
                                    if item.isConnectable {
                                        Button("Connect") { plugin.connect(to: item) }
                                            .font(.system(size: 11, weight: .bold))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(LabTheme.teal.opacity(0.14))
                                            .foregroundStyle(LabTheme.teal)
                                            .clipShape(RoundedRectangle(cornerRadius: 7))
                                    }
                                }
                                .padding(8)
                                .background(LabTheme.wellSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                    .frame(height: 160)
                }
            }
        }
    }
}
