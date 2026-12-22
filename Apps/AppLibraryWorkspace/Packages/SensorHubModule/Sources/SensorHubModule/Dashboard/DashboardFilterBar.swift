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

struct DashboardFilterMenu: View {
    @Binding var activeFilter: DashboardFilter
    @ObservedObject var context: SharedSensorContext
    let countForFilter: (DashboardFilter) -> Int

    var body: some View {
        Menu {
            ForEach(DashboardFilter.allCases) { filter in
                let count = countForFilter(filter)
                Button {
                    withAnimation(.snappy(duration: 0.18)) {
                        activeFilter = filter
                    }
                } label: {
                    HStack {
                        Text("\(filter.rawValue) (\(count))")
                        if activeFilter == filter {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: activeFilter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    .font(.subheadline.weight(.semibold))
                Text(activeFilter.rawValue)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .background(activeFilter == .all ? LabTheme.cardSurface : LabTheme.cobalt.opacity(0.12))
            .foregroundStyle(LabTheme.cobalt)
            .overlay(Capsule().stroke(activeFilter == .all ? LabTheme.hairline : LabTheme.cobalt.opacity(0.35), lineWidth: 1))
            .clipShape(Capsule())
        }
        .accessibilityLabel("Filter instruments, currently \(activeFilter.rawValue)")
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
                                .font(.caption.weight(isSelected ? .bold : .semibold))
                            Text("\(count)")
                                .font(.caption2.monospaced().weight(.bold))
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
