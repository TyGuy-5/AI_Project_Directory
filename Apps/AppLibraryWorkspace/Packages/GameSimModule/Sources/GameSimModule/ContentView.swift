import SwiftUI

struct ContentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedCategory: GameCategory = .all
    @State private var searchText = ""
    @State private var navigationPath: [MiniGame] = []

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private let compactColumns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    private let regularColumns = [
        GridItem(.adaptive(minimum: 185, maximum: 260), spacing: 16)
    ]

    private var filteredGames: [MiniGame] {
        MiniGame.allCases.filter { game in
            let matchesCategory = selectedCategory == .all || game.category == selectedCategory
            let matchesSearch = searchText.isEmpty
                || game.rawValue.localizedCaseInsensitiveContains(searchText)
                || game.subtitle.localizedCaseInsensitiveContains(searchText)
            return matchesCategory && matchesSearch
        }
    }

    private func gameCount(for category: GameCategory) -> Int {
        if category == .all { return MiniGame.allCases.count }
        return MiniGame.allCases.filter { $0.category == category }.count
    }

    var body: some View {
        if isRegularWidth {
            NavigationSplitView {
                List(GameCategory.allCases, selection: Binding(
                    get: { Optional(selectedCategory) },
                    set: { newValue in
                        if let newValue {
                            selectedCategory = newValue
                            navigationPath.removeAll()
                        }
                    }
                )) { category in
                    HStack {
                        Text(category.rawValue)
                            .font(.body.weight(selectedCategory == category ? .semibold : .regular))
                        Spacer()
                        Text("\(gameCount(for: category))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .tag(category)
                }
                .navigationTitle("Categories")
                .toolbar {
                    ToolbarItem(placement: .bottomBar) {
                        Button {
                            if let pick = filteredGames.randomElement() {
                                navigationPath = [pick]
                            }
                        } label: {
                            Label("Random Game", systemImage: "die.face.5.fill")
                        }
                        .disabled(filteredGames.isEmpty)
                    }
                }
            } detail: {
                NavigationStack(path: $navigationPath) {
                    gameGridScrollView(columns: regularColumns, includeCapsulePicker: false)
                        .navigationTitle(selectedCategory == .all ? "Offline Arcade" : selectedCategory.rawValue)
                        .searchable(text: $searchText, prompt: "Search games & simulations")
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                randomGameButton
                            }
                        }
                        .navigationDestination(for: MiniGame.self) { game in
                            game.makeDestinationView()
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                }
            }
        } else {
            NavigationStack(path: $navigationPath) {
                gameGridScrollView(columns: compactColumns, includeCapsulePicker: true)
                    .navigationTitle("Offline Arcade")
                    .searchable(text: $searchText, prompt: "Search games & simulations")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            randomGameButton
                        }
                    }
                    .navigationDestination(for: MiniGame.self) { game in
                        game.makeDestinationView()
                    }
            }
        }
    }

    private var randomGameButton: some View {
        Button {
            if let pick = filteredGames.randomElement() {
                navigationPath.append(pick)
            }
        } label: {
            Label("Random Game", systemImage: "die.face.5.fill")
        }
        .disabled(filteredGames.isEmpty)
    }

    private func gameGridScrollView(columns: [GridItem], includeCapsulePicker: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if includeCapsulePicker {
                    categoryPicker
                }

                LazyVGrid(columns: columns, spacing: isRegularWidth ? 16 : 14) {
                    ForEach(filteredGames) { game in
                        NavigationLink(value: game) {
                            GameCardView(game: game, statText: game.statText())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(isRegularWidth ? 20 : 16)
        }
        .background(Color(.systemGroupedBackground))
    }

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(GameCategory.allCases) { category in
                    Button {
                        withAnimation(.snappy) {
                            selectedCategory = category
                        }
                    } label: {
                        Text(category.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                selectedCategory == category
                                    ? Color.accentColor
                                    : Color(.secondarySystemGroupedBackground)
                            )
                            .foregroundStyle(selectedCategory == category ? .white : .primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
