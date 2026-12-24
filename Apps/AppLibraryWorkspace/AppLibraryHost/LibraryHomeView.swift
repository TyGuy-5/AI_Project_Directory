import SwiftUI

struct LibraryHomeView: View {
    @State private var activeApp: EmbeddedApp?
    @State private var searchText = ""
    @AppStorage("AppLibrary.lastOpenedApp") private var lastOpenedRaw: String = ""
    @AppStorage("AppLibrary.favoriteApps") private var favoritesCSV: String = ""
    @State private var switcherOffset: CGSize = .zero
    @State private var switcherAnchor: CGPoint = CGPoint(x: 340, y: 120)

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    private var favoriteSet: Set<String> {
        Set(favoritesCSV.split(separator: ",").map(String.init))
    }

    private var filteredApps: [EmbeddedApp] {
        let base = searchText.isEmpty ? EmbeddedApp.allCases : EmbeddedApp.allCases.filter {
            $0.rawValue.localizedCaseInsensitiveContains(searchText) ||
            $0.subtitle.localizedCaseInsensitiveContains(searchText)
        }
        return base.sorted { a, b in
            let fa = favoriteSet.contains(a.rawValue)
            let fb = favoriteSet.contains(b.rawValue)
            if fa != fb { return fa }
            return false
        }
    }

    private func toggleFavorite(_ app: EmbeddedApp) {
        var set = favoriteSet
        if set.contains(app.rawValue) { set.remove(app.rawValue) } else { set.insert(app.rawValue) }
        favoritesCSV = set.sorted().joined(separator: ",")
    }

    private func launch(_ app: EmbeddedApp) {
        lastOpenedRaw = app.rawValue
        activeApp = app
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HostSystemStatusBar()

                    if let recent = EmbeddedApp(rawValue: lastOpenedRaw), searchText.isEmpty {
                        Button { launch(recent) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: recent.systemImage)
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .frame(width: 36, height: 36)
                                    .background(recent.accent.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Resume \(recent.rawValue)")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(recent.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "arrow.right.circle.fill")
                                    .foregroundStyle(recent.accent)
                            }
                            .padding(12)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(filteredApps) { app in
                            Button { launch(app) } label: {
                                AppTile(app: app, isFavorite: favoriteSet.contains(app.rawValue))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    toggleFavorite(app)
                                } label: {
                                    Label(
                                        favoriteSet.contains(app.rawValue) ? "Unpin Favorite" : "Pin to Top",
                                        systemImage: favoriteSet.contains(app.rawValue) ? "pin.slash" : "pin"
                                    )
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("App Library")
            .searchable(text: $searchText, prompt: "Search apps")
        }
        .fullScreenCover(item: $activeApp) { app in
            GeometryReader { geo in
                ZStack {
                    app.makeRootView()

                    Button {
                        activeApp = nil
                    } label: {
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(.primary)
                            .padding(11)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().stroke(.white.opacity(0.28), lineWidth: 1))
                            .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                    }
                    .position(
                        x: min(max(30, switcherAnchor.x + switcherOffset.width), geo.size.width - 30),
                        y: min(max(geo.safeAreaInsets.top + 36, switcherAnchor.y + switcherOffset.height), geo.size.height - 60)
                    )
                    .gesture(
                        DragGesture()
                            .onChanged { val in switcherOffset = val.translation }
                            .onEnded { val in
                                let rawX = switcherAnchor.x + val.translation.width
                                let rawY = switcherAnchor.y + val.translation.height
                                let snappedX: CGFloat = rawX < geo.size.width * 0.5 ? 28 : (geo.size.width - 28)
                                let clampedY = min(max(geo.safeAreaInsets.top + 52, rawY), geo.size.height - 64)
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                                    switcherAnchor = CGPoint(x: snappedX, y: clampedY)
                                    switcherOffset = .zero
                                }
                            }
                    )
                    .onAppear {
                        switcherAnchor = CGPoint(x: geo.size.width - 28, y: max(120, geo.size.height * 0.45))
                    }
                    .accessibilityLabel("Return to App Library (drag to reposition)")
                }
            }
        }
    }
}

private struct HostSystemStatusBar: View {
    @State private var batteryPct: Int = 0
    @State private var thermalLabel: String = "Nominal"

    var body: some View {
        HStack(spacing: 10) {
            Label("\(batteryPct)%", systemImage: "battery.75")
            Text("·")
            Label(thermalLabel, systemImage: "thermometer.medium")
            Spacer()
            Text("\(EmbeddedApp.allCases.count) Apps Loaded")
                .foregroundStyle(.secondary)
        }
        .font(.caption.monospacedDigit().weight(.medium))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground), in: Capsule())
        .onAppear {
            UIDevice.current.isBatteryMonitoringEnabled = true
            let lvl = UIDevice.current.batteryLevel
            batteryPct = lvl >= 0 ? Int((lvl * 100).rounded()) : 100
            switch ProcessInfo.processInfo.thermalState {
            case .nominal: thermalLabel = "Thermal OK"
            case .fair: thermalLabel = "Warm"
            case .serious: thermalLabel = "Hot"
            case .critical: thermalLabel = "Throttling"
            @unknown default: thermalLabel = "Nominal"
            }
        }
    }
}

private struct AppTile: View {
    let app: EmbeddedApp
    let isFavorite: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(app.accent.gradient)
                        .frame(width: 56, height: 56)
                    Image(systemName: app.systemImage)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                }
                Spacer()
                if isFavorite {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(app.accent)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(app.rawValue)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(app.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }
}
