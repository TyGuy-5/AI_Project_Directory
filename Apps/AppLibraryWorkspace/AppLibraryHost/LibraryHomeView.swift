import SwiftUI

struct LibraryHomeView: View {
    @State private var activeApp: EmbeddedApp?
    @State private var searchText = ""

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    private var filteredApps: [EmbeddedApp] {
        guard !searchText.isEmpty else { return EmbeddedApp.allCases }
        return EmbeddedApp.allCases.filter {
            $0.rawValue.localizedCaseInsensitiveContains(searchText) ||
            $0.subtitle.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(filteredApps) { app in
                        Button {
                            activeApp = app
                        } label: {
                            AppTile(app: app)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle("App Library")
            .searchable(text: $searchText, prompt: "Search apps")
        }
        .fullScreenCover(item: $activeApp) { app in
            ZStack(alignment: .topTrailing) {
                app.makeRootView()

                Button {
                    activeApp = nil
                } label: {
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                        .padding(10)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 1))
                }
                .padding(.top, 8)
                .padding(.trailing, 14)
                .accessibilityLabel("Return to App Library")
            }
        }
    }
}

private struct AppTile: View {
    let app: EmbeddedApp

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(app.accent.gradient)
                    .frame(width: 56, height: 56)
                Image(systemName: app.systemImage)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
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
