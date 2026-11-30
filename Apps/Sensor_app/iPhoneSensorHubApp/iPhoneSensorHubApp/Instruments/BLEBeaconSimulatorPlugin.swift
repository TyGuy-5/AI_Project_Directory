import SwiftUI
import Combine
import Foundation
import CoreBluetooth
import CoreLocation

enum BeaconBroadcastMode: String, CaseIterable, Identifiable {
    case gattPeripheral = "BLE GATT + Name"
    case iBeacon = "iBeacon Region"
    var id: String { rawValue }
}

@MainActor
final class BLEBeaconSimulatorPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.bleBeaconSim"
    let title = "BLE & iBeacon Transmitter"
    let subtitle = "Broadcast custom BLE local name, GATT service, or iBeacon UUID"
    let icon = "dot.radiowaves.up.forward"
    let accent = LabTheme.navy
    let category = InstrumentCategory.rfConnectivity

    let infoOverview = "Turns the iPhone Bluetooth radio into a live BLE peripheral broadcaster. Supports standard BLE advertisement packets (custom local name + custom GATT Service UUID with readable telemetry characteristic) and iBeacon region framing (UUID, Major, Minor, Measured Power)."
    let hardwareSource = "Bluetooth 5.3 Radio | CoreBluetooth CBPeripheralManager | CoreLocation CLBeaconRegion"
    let usageTips = "Choose BLE GATT + Name for maximum visibility in any BLE scanner (including the built-in BLE scanner on another phone). iBeacon mode uses CLBeaconRegion peripheral data while the app remains in the foreground."

    @Published var mode: BeaconBroadcastMode = .gattPeripheral
    @Published var localName: String = "SensorHub-Beacon"
    @Published var uuidString: String = "E2C56DB5-DFFB-48D2-B060-D0F5A71096E0"
    @Published var major: Int = 100
    @Published var minor: Int = 1
    @Published var measuredPower: Int = -59
    @Published var isBroadcasting: Bool = false
    @Published var statusText: String = "Transmitter Idle"
    @Published var readRequestsCount: Int = 0

    private var peripheralManager: CBPeripheralManager?
    private var customService: CBMutableService?
    private var pendingStart: Bool = false

    func toggleBroadcast() {
        if isBroadcasting { pause() } else { startBroadcast() }
    }

    func startBroadcast() {
        if peripheralManager == nil {
            peripheralManager = CBPeripheralManager(delegate: self, queue: nil)
        }
        pendingStart = true
        if peripheralManager?.state == .poweredOn {
            beginAdvertising()
        } else {
            statusText = "Waiting for Bluetooth radio..."
        }
    }

    private func beginAdvertising() {
        guard let pm = peripheralManager, pm.state == .poweredOn else { return }
        pm.stopAdvertising()
        pm.removeAllServices()

        guard let parsedUUID = UUID(uuidString: uuidString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            statusText = "Invalid UUID format"
            isBroadcasting = false
            return
        }

        if mode == .iBeacon {
            let region = CLBeaconRegion(
                uuid: parsedUUID,
                major: CLBeaconMajorValue(clamping: major),
                minor: CLBeaconMinorValue(clamping: minor),
                identifier: "com.sensorhub.beacon"
            )
            let data = region.peripheralData(withMeasuredPower: NSNumber(value: measuredPower))
            var dict: [String: Any] = [:]
            for (k, v) in data {
                if let ks = k as? String { dict[ks] = v }
            }
            pm.startAdvertising(dict)
            isBroadcasting = true
            statusText = "Broadcasting iBeacon (M:\(major) m:\(minor))"
        } else {
            let serviceUUID = CBUUID(nsuuid: parsedUUID)
            let charUUID = CBUUID(string: "FF01")
            let char = CBMutableCharacteristic(
                type: charUUID,
                properties: [.read],
                value: nil,
                permissions: [.readable]
            )
            let service = CBMutableService(type: serviceUUID, primary: true)
            service.characteristics = [char]
            customService = service
            pm.add(service)
            pm.startAdvertising([
                CBAdvertisementDataLocalNameKey: localName.isEmpty ? "SensorHub" : localName,
                CBAdvertisementDataServiceUUIDsKey: [serviceUUID]
            ])
            isBroadcasting = true
            statusText = "Advertising \"\(localName)\""
        }
    }

    func pause() {
        pendingStart = false
        peripheralManager?.stopAdvertising()
        isBroadcasting = false
        statusText = "Transmitter Idle"
    }

    func resume() {}

    func randomizeUUID() {
        uuidString = UUID().uuidString
        if isBroadcasting { beginAdvertising() }
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(BLEBeaconSimulatorView(plugin: self, compact: compact))
    }
}

extension BLEBeaconSimulatorPlugin: CBPeripheralManagerDelegate {
    nonisolated func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        let state = peripheral.state
        Task { @MainActor [weak self] in
            guard let self else { return }
            if state == .poweredOn && self.pendingStart {
                self.beginAdvertising()
            } else if state == .unauthorized {
                self.statusText = "Bluetooth permission denied"
                self.isBroadcasting = false
            } else if state == .poweredOff {
                self.statusText = "Bluetooth radio is off"
                self.isBroadcasting = false
            }
        }
    }

    nonisolated func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        let msg = error?.localizedDescription
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let msg {
                self.isBroadcasting = false
                self.statusText = "TX Error: \(msg)"
            }
        }
    }

    nonisolated func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        let payload = "SensorHub BLE TX".data(using: .utf8)
        request.value = payload
        peripheral.respond(to: request, withResult: .success)
        Task { @MainActor [weak self] in
            self?.readRequestsCount += 1
        }
    }
}

private struct BLEBeaconSimulatorView: View {
    @ObservedObject var plugin: BLEBeaconSimulatorPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.isBroadcasting ? "TX ACTIVE" : "TX STANDBY")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(plugin.isBroadcasting ? LabTheme.emerald : LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isBroadcasting ? "Stop TX" : "Start TX") { plugin.toggleBroadcast() }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isBroadcasting ? LabTheme.crimson.opacity(0.14) : LabTheme.navy.opacity(0.14))
                    .foregroundStyle(plugin.isBroadcasting ? LabTheme.crimson : LabTheme.navy)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                Picker("Mode", selection: $plugin.mode) {
                    ForEach(BeaconBroadcastMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)

                VStack(spacing: 8) {
                    HStack {
                        TextField("Local Name", text: $plugin.localName)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))
                        Button("New UUID") { plugin.randomizeUUID() }
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 10)
                            .frame(minHeight: 34)
                            .background(LabTheme.wellSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    TextField("UUID", text: $plugin.uuidString)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))

                    if plugin.mode == .iBeacon {
                        HStack(spacing: 8) {
                            Stepper("Maj: \(plugin.major)", value: $plugin.major, in: 0...65535)
                                .font(.system(size: 11, design: .monospaced))
                            Stepper("Min: \(plugin.minor)", value: $plugin.minor, in: 0...65535)
                                .font(.system(size: 11, design: .monospaced))
                        }
                    } else {
                        HStack(spacing: 10) {
                            MetricCell(label: "ADVERTISED NAME", value: plugin.localName)
                            MetricCell(label: "GATT READS", value: "\(plugin.readRequestsCount)")
                        }
                    }
                }
            }
        }
    }
}
