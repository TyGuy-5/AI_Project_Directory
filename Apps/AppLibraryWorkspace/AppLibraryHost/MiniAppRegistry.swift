import SwiftUI
import SensorHubModule
import JarvisModule
import ApogeeLabModule
import GameSimModule
import ErasureModule
import WalkthroughModule
import AtelierModule
import ToolVaultModule

enum EmbeddedApp: String, CaseIterable, Identifiable {
    case sensorHub = "Sensor Hub"
    case jarvis    = "J.A.R.V.I.S."
    case apogeeLab = "Apogee Lab"
    case gameSim   = "GameSim"
    case erasure   = "Erasure"
    case walkView  = "WalkView"
    case atelier   = "Office Apps"
    case toolVault = "ToolVault"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .sensorHub: "57 Hardware Instruments"
        case .jarvis:    "Offline AI Assistant"
        case .apogeeLab: "Rocket Builder & Flight Sim"
        case .gameSim:   "64 Mini-Games & 3D Labs"
        case .erasure:   "Data Broker Removal"
        case .walkView:  "LiDAR 3D House Walkthrough"
        case .atelier:   "Office & Creative Suite"
        case .toolVault: "3D Tool Inventory, Manuals & NFC"
        }
    }

    var systemImage: String {
        switch self {
        case .sensorHub: "waveform.path.ecg"
        case .jarvis:    "cpu.fill"
        case .apogeeLab: "flame.fill"
        case .gameSim:   "gamecontroller.fill"
        case .erasure:   "eye.slash.fill"
        case .walkView:  "view.3d"
        case .atelier:   "sparkles.rectangle.stack.fill"
        case .toolVault: "wrench.and.screwdriver.fill"
        }
    }

    var accent: Color {
        switch self {
        case .sensorHub: .teal
        case .jarvis:    .cyan
        case .apogeeLab: .orange
        case .gameSim:   .purple
        case .erasure:   .indigo
        case .walkView:  .mint
        case .atelier:   .pink
        case .toolVault: .yellow
        }
    }

    @ViewBuilder
    func makeRootView() -> some View {
        switch self {
        case .sensorHub: SensorHubEntryView()
        case .jarvis:
            JarvisEntryView(
                physicalSensorBridge: PhysicalSensorBridge(
                    query: { key, args in
                        await SensorHubPhysicalBridge.shared.query(sensor: key, args: args)
                    },
                    stopAll: { SensorHubPhysicalBridge.shared.stopAll() }
                )
            )
        case .apogeeLab: ApogeeLabEntryView()
        case .gameSim:   GameSimEntryView()
        case .erasure:   ErasureEntryView()
        case .walkView:  WalkthroughEntryView()
        case .atelier:   AtelierEntryView()
        case .toolVault: ToolVaultEntryView()
        }
    }
}
