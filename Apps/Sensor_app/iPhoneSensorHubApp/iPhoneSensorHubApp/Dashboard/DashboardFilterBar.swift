import SwiftUI

enum DashboardFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case active = "Live"
    case navigationSky = "Nav & Sky"
    case motionBody = "Motion & Body"
    case opticsImaging = "Optics"
    case spatial3D = "3D & Spatial"
    case audioAcoustics = "Audio"
    case wirelessNetwork = "Wireless"
    case siliconSystem = "System"
    case dataTools = "Data & Tools"

    var id: String { rawValue }

    var category: InstrumentCategory? {
        switch self {
        case .all, .active:    return nil
        case .navigationSky:   return .navigationSky
        case .motionBody:      return .motionBody
        case .opticsImaging:   return .opticsImaging
        case .spatial3D:       return .spatial3D
        case .audioAcoustics:  return .audioAcoustics
        case .wirelessNetwork: return .wirelessNetwork
        case .siliconSystem:   return .siliconSystem
        case .dataTools:       return .dataTools
        }
    }
}

struct DashboardFilterBar: View {
    @Binding var activeFilter: DashboardFilter
    let countForFilter: (DashboardFilter) -> Int

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DashboardFilter.allCases) { filter in
                    let isSelected = activeFilter == filter
                    let count = countForFilter(filter)
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            activeFilter = filter
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(filter.rawValue)
                                .font(.system(size: 12, weight: isSelected ? .bold : .semibold))
                            Text("\(count)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(isSelected ? Color.white.opacity(0.24) : LabTheme.wellSurface)
                                .clipShape(Capsule())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(isSelected ? LabTheme.primaryText : LabTheme.cardSurface)
                        .foregroundStyle(isSelected ? .white : LabTheme.primaryText)
                        .overlay(Capsule().stroke(isSelected ? Color.clear : LabTheme.hairline, lineWidth: 1))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }
}
