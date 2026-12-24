import SwiftUI

public struct AtelierEntryView: View {
    @StateObject private var store = AtelierStore()
    @State private var searchText = ""

    public init() {}

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    private var filteredTools: [AtelierTool] {
        if searchText.isEmpty { return AtelierTool.allCases }
        return AtelierTool.allCases.filter {
            $0.rawValue.localizedCaseInsensitiveContains(searchText) ||
            $0.subtitle.localizedCaseInsensitiveContains(searchText)
        }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    sectionGrid(title: "Office", tools: filteredTools.filter(\.isOffice))
                    sectionGrid(title: "Creative", tools: filteredTools.filter { !$0.isOffice })
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Atelier Studio")
            .searchable(text: $searchText, prompt: "Search Office & Creative tools")
            .navigationDestination(for: AtelierTool.self) { tool in
                destination(for: tool)
            }
        }
        .environmentObject(store)
    }

    @ViewBuilder
    private func sectionGrid(title: String, tools: [AtelierTool]) -> some View {
        if !tools.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)

                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(tools) { tool in
                        NavigationLink(value: tool) {
                            VStack(alignment: .leading, spacing: 10) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(tool.accent.gradient)
                                        .frame(width: 44, height: 44)
                                    Image(systemName: tool.icon)
                                        .font(.title3.weight(.semibold))
                                        .foregroundStyle(.white)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(tool.rawValue)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(tool.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func destination(for tool: AtelierTool) -> some View {
        switch tool {
        case .docs: AtelierDocsView()
        case .sheets: AtelierSheetsView()
        case .slides: AtelierSlidesView()
        case .notes: AtelierNotesView()
        case .photo: AtelierPhotoView()
        case .vector: AtelierVectorView()
        case .pdf: AtelierPDFView()
        case .audio: AtelierAudioView()
        }
    }
}
