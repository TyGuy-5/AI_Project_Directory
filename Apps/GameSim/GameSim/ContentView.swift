import SwiftUI

struct ContentView: View {
    @State private var selectedCategory: GameCategory = .all
    @State private var searchText = ""
    @State private var navigationPath: [MiniGame] = []

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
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

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    categoryPicker

                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(filteredGames) { game in
                            NavigationLink(value: game) {
                                GameCardView(game: game, statText: game.statText())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Offline Arcade")
            .searchable(text: $searchText, prompt: "Search games & simulations")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if let pick = filteredGames.randomElement() {
                            navigationPath.append(pick)
                        }
                    } label: {
                        Label("Random Game", systemImage: "die.face.5.fill")
                    }
                    .disabled(filteredGames.isEmpty)
                }
            }
            .navigationDestination(for: MiniGame.self) { game in
                game.makeDestinationView()
            }
        }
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
