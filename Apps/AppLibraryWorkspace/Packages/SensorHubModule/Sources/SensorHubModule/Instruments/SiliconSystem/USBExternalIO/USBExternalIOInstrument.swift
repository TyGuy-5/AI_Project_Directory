import Foundation
import SwiftUI

extension USBExternalIOPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.usbExternalIO",
            title: "USB-C Storage & Display Inspector",
            subtitle: "32 MB uncached drive I/O benchmark & display scenes",
            symbol: "externaldrive.connected.to.line.below",
            accentHex: 0x38475E,
            category: .siliconSystem,
            tags: [.silicon, .hardware, .tools],
            resources: [],
            permissions: [],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Inspects mounted storage volumes and connected display scenes (resolution, scale, max Hz) and runs a real 32 MB sequential write/read test with fsync and F_NOCACHE to bypass RAM cache inflation.",
            hardwareSource: "FileManager Volume Keys | POSIX F_NOCACHE + fsync | UIWindowScene Screen",
            usageTips: "Connect a USB-C SSD or external monitor, tap Scan I/O, or pick a USB folder to run a 32 MB uncached sequential write/read test."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(USBExternalIOView(plugin: self, compact: compact))
    }
}
