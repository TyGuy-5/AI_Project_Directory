import Foundation
import SwiftUI

extension BluetoothLabPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.bluetoothLab",
            title: "Bluetooth & iBeacon Lab",
            subtitle: "BLE 5.3 RSSI, GATT Explorer & iBeacon RX/TX",
            symbol: "dot.radiowaves.left.and.right",
            accentHex: 0x1459C7,
            category: .wirelessNetwork,
            tags: [.wireless, .hardware],
            resources: [.bluetooth],
            permissions: [.bluetooth, .locationWhenInUse],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Single unified Bluetooth Low Energy workbench: scan peripherals with RSSI & connectability, browse GATT services/characteristics with live Read/Notify decoding, range nearby iBeacons (RX), or transmit as a BLE GATT peripheral / iBeacon (TX).",
            hardwareSource: "CoreBluetooth (CBCentralManager + CBPeripheralManager) | CoreLocation CLBeaconIdentityConstraint",
            usageTips: "iBeacon RX requires Location permission and a matching 128-bit UUID. Changing TX parameters while broadcasting restarts the advertisement."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(BluetoothLabView(plugin: self, compact: compact))
    }
}
