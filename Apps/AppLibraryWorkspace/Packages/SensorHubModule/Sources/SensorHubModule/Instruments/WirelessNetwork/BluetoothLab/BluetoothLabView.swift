import SwiftUI
import Combine
import Foundation
import CoreBluetooth
import CoreLocation

struct BluetoothLabView: View {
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
