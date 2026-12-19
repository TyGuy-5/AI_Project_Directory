import SwiftUI

struct CellularIPView: View {
    @ObservedObject var cellular: CellularIPEngine
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                MetricCell(label: "NETWORK", value: cellular.activeInterface)
                MetricCell(label: "LOCAL IP", value: cellular.localIPv4)
                MetricCell(label: "CELLULAR", value: cellular.cellularRadio)
            }
            if !compact {
                Text("Use Bluetooth Lab, mDNS Inspector, and Network Diagnostics for BLE/GATT, TXT records, and multi-file speed tests.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(LabTheme.secondaryText)
            }
        }
    }
}
