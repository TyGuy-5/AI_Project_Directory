import SwiftUI

// MARK: - 30. Anagrams

struct AnagramsView: View {
    private struct RackTile: Identifiable {
        let id: Int
        let ch: Character
    }

    private struct Rack {
        let letters: String
        let validWords: [String]
    }

    private let racks: [Rack] = [
        Rack(letters: "STREAM", validWords: ["STREAM", "MASTER", "TAMER", "STEAM", "TEAMS", "SMART", "RATES", "STARE", "MEAT", "TEAM", "RATE", "STAR", "EAST", "SEAT", "MATE", "TAME", "ART", "EAT", "SAT", "MAT", "RAT", "TEA", "SEA"]),
        Rack(letters: "PLANET", validWords: ["PLANET", "PLANT", "PLATE", "PLANE", "LEAPT", "PANEL", "TAPE", "LATE", "PALE", "PLAN", "NEAT", "LEAN", "ANT", "APE", "EAT", "NET", "PAN", "PAT", "PEN", "PET", "TAP", "TEA", "TEN"]),
        Rack(letters: "GARDEN", validWords: ["GARDEN", "DANGER", "RANGED", "GRAND", "GRADE", "RANGE", "ANGER", "DARE", "DEAR", "EARN", "GEAR", "NEAR", "RAGE", "READ", "AGED", "AND", "ARE", "EAR", "END", "ERA", "RAN", "RED"])
    ]

    @AppStorage("best_anagrams") private var bestCount = 0
    @State private var rackIndex = 0
    @State private var tiles: [RackTile] = []
    @State private var picked: [Int] = []
    @State private var found: [String] = []
    @State private var feedback = "Tap letters to form 3–6 letter words"

    private var currentRack: Rack { racks[rackIndex % racks.count] }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "FOUND", value: "\(found.count)/\(currentRack.validWords.count)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestCount)")
            }
            .padding(.horizontal)

            Text(feedback)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(picked.isEmpty ? " " : String(picked.compactMap { id in tiles.first(where: { $0.id == id })?.ch }))
                .font(.largeTitle.bold())
                .frame(height: 48)

            HStack(spacing: 8) {
                ForEach(tiles) { (item: RackTile) in
                    Button {
                        picked.append(item.id)
                    } label: {
                        Text(String(item.ch))
                            .font(.title2.bold())
                            .frame(width: 48, height: 52)
                            .background(picked.contains(item.id) ? Color.secondary.opacity(0.2) : Color.indigo)
                            .foregroundStyle(picked.contains(item.id) ? Color.secondary : Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(picked.contains(item.id))
                }
            }

            HStack(spacing: 12) {
                Button("Clear") { picked = [] }
                    .buttonStyle(.bordered)
                Button("Submit") { submitWord() }
                    .buttonStyle(.borderedProminent)
                Button("Shuffle") { tiles.shuffle() }
                    .buttonStyle(.bordered)
            }

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))], spacing: 8) {
                    ForEach(found, id: \.self) { w in
                        Text(w)
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.green.opacity(0.2))
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal)
            }

            Button("Next Rack") {
                rackIndex += 1
                loadRack()
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical)
        .navigationTitle("Anagrams")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if tiles.isEmpty { loadRack() }
        }
    }

    private func loadRack() {
        tiles = Array(currentRack.letters).enumerated().map { RackTile(id: $0.offset, ch: $0.element) }.shuffled()
        picked = []
        found = []
        feedback = "Tap letters to form 3–6 letter words"
    }

    private func submitWord() {
        let word = String(picked.compactMap { id in tiles.first(where: { $0.id == id })?.ch })
        picked = []
        guard word.count >= 3 else {
            feedback = "At least 3 letters!"
            return
        }
        if currentRack.validWords.contains(word) && !found.contains(word) {
            found.append(word)
            feedback = "Nice! Found \(word)"
            if found.count > bestCount { bestCount = found.count }
        } else if found.contains(word) {
            feedback = "Already found \(word)"
        } else {
            feedback = "\(word) not in word list"
        }
    }
}
