import SwiftUI

struct QuizQuestion: Identifiable {
    let id = UUID()
    let prompt: String
    let options: [String]
    let answerIndex: Int
    let emoji: String?
}

struct MultipleChoiceQuizView: View {
    let title: String
    let storageKey: String
    let accent: Color
    let questions: [QuizQuestion]

    @State private var deck: [QuizQuestion] = []
    @State private var index = 0
    @State private var score = 0
    @State private var streak = 0
    @State private var selectedIndex: Int? = nil
    @State private var isFinished = false
    @State private var bestScore = 0

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "Q", value: "\(min(index + 1, deck.count))/\(deck.count)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            Spacer()

            if isFinished {
                VStack(spacing: 12) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(accent)
                    Text("Quiz Complete!")
                        .font(.title.bold())
                    Text("You scored \(score) / \(deck.count)")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
            } else if index < deck.count {
                let q = deck[index]
                VStack(spacing: 14) {
                    if let emoji = q.emoji {
                        Text(emoji)
                            .font(.system(size: 72))
                    }
                    Text(q.prompt)
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    VStack(spacing: 10) {
                        ForEach(0..<q.options.count, id: \.self) { idx in
                            let isSelected = selectedIndex == idx
                            let isCorrect = idx == q.answerIndex
                            Button {
                                pick(idx)
                            } label: {
                                HStack {
                                    Text(q.options[idx])
                                        .font(.headline)
                                    Spacer()
                                    if selectedIndex != nil && isCorrect {
                                        Image(systemName: "checkmark.circle.fill")
                                    } else if isSelected && !isCorrect {
                                        Image(systemName: "xmark.circle.fill")
                                    }
                                }
                                .padding()
                                .frame(maxWidth: .infinity)
                                .background(buttonBackground(idx: idx, correctIdx: q.answerIndex))
                                .foregroundStyle(selectedIndex != nil && (isCorrect || isSelected) ? .white : .primary)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(selectedIndex != nil)
                        }
                    }
                    .padding(.horizontal)
                }
            }

            Spacer()

            Button(isFinished ? "Play Again" : "Restart Quiz") {
                startQuiz()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            bestScore = UserDefaults.standard.integer(forKey: storageKey)
            if deck.isEmpty { startQuiz() }
        }
    }

    private func buttonBackground(idx: Int, correctIdx: Int) -> Color {
        guard let sel = selectedIndex else { return Color(.secondarySystemBackground) }
        if idx == correctIdx { return .green }
        if idx == sel { return .red }
        return Color(.secondarySystemBackground)
    }

    private func startQuiz() {
        deck = Array(questions.shuffled().prefix(10))
        index = 0
        score = 0
        streak = 0
        selectedIndex = nil
        isFinished = false
    }

    private func pick(_ idx: Int) {
        selectedIndex = idx
        if idx == deck[index].answerIndex {
            score += 1
            streak += 1
        } else {
            streak = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            selectedIndex = nil
            if index + 1 < deck.count {
                index += 1
            } else {
                isFinished = true
                if score > bestScore {
                    bestScore = score
                    UserDefaults.standard.set(bestScore, forKey: storageKey)
                }
            }
        }
    }
}

// MARK: - 36. Trivia Rush

struct TriviaRushView: View {
    var body: some View {
        MultipleChoiceQuizView(
            title: "Trivia Rush",
            storageKey: "best_trivia",
            accent: .purple,
            questions: [
                QuizQuestion(prompt: "Which planet is known as the Red Planet?", options: ["Venus", "Mars", "Jupiter", "Saturn"], answerIndex: 1, emoji: nil),
                QuizQuestion(prompt: "What is the chemical symbol for Gold?", options: ["Go", "Gd", "Au", "Ag"], answerIndex: 2, emoji: nil),
                QuizQuestion(prompt: "Who painted the Mona Lisa?", options: ["Michelangelo", "Leonardo da Vinci", "Raphael", "Donatello"], answerIndex: 1, emoji: nil),
                QuizQuestion(prompt: "How many bones are in the adult human body?", options: ["186", "206", "226", "256"], answerIndex: 1, emoji: nil),
                QuizQuestion(prompt: "Which ocean is the deepest on Earth?", options: ["Atlantic", "Indian", "Pacific", "Arctic"], answerIndex: 2, emoji: nil),
                QuizQuestion(prompt: "What year did humans first land on the Moon?", options: ["1965", "1969", "1971", "1973"], answerIndex: 1, emoji: nil),
                QuizQuestion(prompt: "Which gas makes up ~78% of Earth's atmosphere?", options: ["Oxygen", "Carbon Dioxide", "Nitrogen", "Argon"], answerIndex: 2, emoji: nil),
                QuizQuestion(prompt: "What is the hardest natural substance on Earth?", options: ["Quartz", "Titanium", "Diamond", "Obsidian"], answerIndex: 2, emoji: nil),
                QuizQuestion(prompt: "How many keys are on a standard piano?", options: ["76", "84", "88", "92"], answerIndex: 2, emoji: nil),
                QuizQuestion(prompt: "Which programming language was created by Apple in 2014?", options: ["Kotlin", "Swift", "Rust", "Dart"], answerIndex: 1, emoji: nil),
                QuizQuestion(prompt: "What is the speed of light approx. in km/s?", options: ["150,000", "300,000", "450,000", "600,000"], answerIndex: 1, emoji: nil),
                QuizQuestion(prompt: "Which instrument has 4 strings and a bow?", options: ["Violin", "Flute", "Trumpet", "Harp"], answerIndex: 0, emoji: nil)
            ]
        )
    }
}

// MARK: - 37. Geo Quiz

struct GeoQuizView: View {
    var body: some View {
        MultipleChoiceQuizView(
            title: "Geo Quiz",
            storageKey: "best_geography",
            accent: .blue,
            questions: [
                QuizQuestion(prompt: "Which is the longest river in South America?", options: ["Orinoco", "Amazon", "Paraná", "São Francisco"], answerIndex: 1, emoji: "🌎"),
                QuizQuestion(prompt: "Mount Kilimanjaro is located in which country?", options: ["Kenya", "Tanzania", "Uganda", "Ethiopia"], answerIndex: 1, emoji: "🏔️"),
                QuizQuestion(prompt: "Which desert is the largest hot desert in the world?", options: ["Gobi", "Kalahari", "Sahara", "Arabian"], answerIndex: 2, emoji: "🏜️"),
                QuizQuestion(prompt: "Which country has the most natural lakes?", options: ["Finland", "Russia", "Canada", "USA"], answerIndex: 2, emoji: "🏞️"),
                QuizQuestion(prompt: "The Great Barrier Reef lies off the coast of:", options: ["Indonesia", "Australia", "Philippines", "Fiji"], answerIndex: 1, emoji: "🪸"),
                QuizQuestion(prompt: "Which strait separates Europe from Africa?", options: ["Bering", "Hormuz", "Gibraltar", "Malacca"], answerIndex: 2, emoji: "🌊"),
                QuizQuestion(prompt: "Which US state is the largest by area?", options: ["Texas", "California", "Montana", "Alaska"], answerIndex: 3, emoji: "🗺️"),
                QuizQuestion(prompt: "In which continent is the Atacama Desert?", options: ["Africa", "South America", "Asia", "Australia"], answerIndex: 1, emoji: "🌵"),
                QuizQuestion(prompt: "Which European city is divided by the Danube River?", options: ["Prague", "Budapest", "Milan", "Madrid"], answerIndex: 1, emoji: "🌉"),
                QuizQuestion(prompt: "What is the smallest independent country in the world?", options: ["Monaco", "San Marino", "Vatican City", "Malta"], answerIndex: 2, emoji: "🏛️"),
                QuizQuestion(prompt: "Which mountain range separates Europe and Asia?", options: ["Alps", "Urals", "Caucasus", "Andes"], answerIndex: 1, emoji: "⛰️"),
                QuizQuestion(prompt: "Greenland is an autonomous territory of:", options: ["Norway", "Iceland", "Denmark", "Canada"], answerIndex: 2, emoji: "🧊")
            ]
        )
    }
}

// MARK: - 38. Capital Quiz

struct CapitalQuizView: View {
    var body: some View {
        MultipleChoiceQuizView(
            title: "Capital Quiz",
            storageKey: "best_capitals",
            accent: .indigo,
            questions: [
                QuizQuestion(prompt: "What is the capital of Australia?", options: ["Sydney", "Melbourne", "Canberra", "Perth"], answerIndex: 2, emoji: "🇦🇺"),
                QuizQuestion(prompt: "What is the capital of Canada?", options: ["Toronto", "Ottawa", "Vancouver", "Montreal"], answerIndex: 1, emoji: "🇨🇦"),
                QuizQuestion(prompt: "What is the capital of Japan?", options: ["Kyoto", "Osaka", "Tokyo", "Yokohama"], answerIndex: 2, emoji: "🇯🇵"),
                QuizQuestion(prompt: "What is the capital of Brazil?", options: ["Rio de Janeiro", "São Paulo", "Brasília", "Salvador"], answerIndex: 2, emoji: "🇧🇷"),
                QuizQuestion(prompt: "What is the capital of Switzerland?", options: ["Zurich", "Geneva", "Bern", "Basel"], answerIndex: 2, emoji: "🇨🇭"),
                QuizQuestion(prompt: "What is the capital of South Korea?", options: ["Busan", "Seoul", "Incheon", "Daegu"], answerIndex: 1, emoji: "🇰🇷"),
                QuizQuestion(prompt: "What is the capital of Egypt?", options: ["Alexandria", "Cairo", "Giza", "Luxor"], answerIndex: 1, emoji: "🇪🇬"),
                QuizQuestion(prompt: "What is the capital of Turkey?", options: ["Istanbul", "Ankara", "Izmir", "Antalya"], answerIndex: 1, emoji: "🇹🇷"),
                QuizQuestion(prompt: "What is the capital of Argentina?", options: ["Córdoba", "Rosario", "Buenos Aires", "Mendoza"], answerIndex: 2, emoji: "🇦🇷"),
                QuizQuestion(prompt: "What is the capital of Norway?", options: ["Bergen", "Oslo", "Trondheim", "Stavanger"], answerIndex: 1, emoji: "🇳🇴"),
                QuizQuestion(prompt: "What is the capital of Thailand?", options: ["Chiang Mai", "Phuket", "Bangkok", "Pattaya"], answerIndex: 2, emoji: "🇹🇭"),
                QuizQuestion(prompt: "What is the capital of Portugal?", options: ["Porto", "Lisbon", "Faro", "Braga"], answerIndex: 1, emoji: "🇵🇹")
            ]
        )
    }
}

// MARK: - 39. Flag Finder

struct FlagFinderView: View {
    var body: some View {
        MultipleChoiceQuizView(
            title: "Flag Finder",
            storageKey: "best_flags",
            accent: .teal,
            questions: [
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["Japan", "South Korea", "China", "Vietnam"], answerIndex: 0, emoji: "🇯🇵"),
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["Ireland", "Italy", "Mexico", "Hungary"], answerIndex: 1, emoji: "🇮🇹"),
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["Sweden", "Norway", "Finland", "Iceland"], answerIndex: 0, emoji: "🇸🇪"),
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["Portugal", "Spain", "Greece", "Croatia"], answerIndex: 1, emoji: "🇪🇸"),
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["Brazil", "Colombia", "Argentina", "Peru"], answerIndex: 2, emoji: "🇦🇷"),
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["Netherlands", "France", "Luxembourg", "Russia"], answerIndex: 1, emoji: "🇫🇷"),
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["India", "Ireland", "Niger", "Ivory Coast"], answerIndex: 0, emoji: "🇮🇳"),
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["Austria", "Switzerland", "Denmark", "Poland"], answerIndex: 1, emoji: "🇨🇭"),
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["UK", "Australia", "New Zealand", "Fiji"], answerIndex: 0, emoji: "🇬🇧"),
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["Belgium", "Germany", "Romania", "Chad"], answerIndex: 1, emoji: "🇩🇪"),
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["Greece", "Israel", "Finland", "Scotland"], answerIndex: 0, emoji: "🇬🇷"),
                QuizQuestion(prompt: "Which country does this flag belong to?", options: ["Peru", "Canada", "Austria", "Latvia"], answerIndex: 1, emoji: "🇨🇦")
            ]
        )
    }
}

// MARK: - 40. Animal Trivia

struct AnimalTriviaView: View {
    var body: some View {
        MultipleChoiceQuizView(
            title: "Animal Trivia",
            storageKey: "best_animals",
            accent: .green,
            questions: [
                QuizQuestion(prompt: "Which mammal is capable of true sustained flight?", options: ["Flying Squirrel", "Bat", "Sugar Glider", "Colugo"], answerIndex: 1, emoji: "🦇"),
                QuizQuestion(prompt: "What is the fastest land animal?", options: ["Pronghorn", "Lion", "Cheetah", "Greyhound"], answerIndex: 2, emoji: "🐆"),
                QuizQuestion(prompt: "How many hearts does an octopus have?", options: ["1", "2", "3", "4"], answerIndex: 2, emoji: "🐙"),
                QuizQuestion(prompt: "Which bird has the largest wingspan?", options: ["Bald Eagle", "Wandering Albatross", "Andean Condor", "Pelican"], answerIndex: 1, emoji: "🦅"),
                QuizQuestion(prompt: "A group of lions is called a:", options: ["Pack", "Herd", "Pride", "Troop"], answerIndex: 2, emoji: "🦁"),
                QuizQuestion(prompt: "Which animal sleeps standing up and can lock its legs?", options: ["Horse", "Bear", "Wolf", "Koala"], answerIndex: 0, emoji: "🐴"),
                QuizQuestion(prompt: "What is the largest living mammal on Earth?", options: ["African Elephant", "Blue Whale", "Sperm Whale", "Giraffe"], answerIndex: 1, emoji: "🐋"),
                QuizQuestion(prompt: "Which reptile can change its skin color for camouflage & signaling?", options: ["Iguana", "Chameleon", "Gecko", "Komodo Dragon"], answerIndex: 1, emoji: "🦎"),
                QuizQuestion(prompt: "Which flightless bird is the fastest runner on two legs?", options: ["Emu", "Penguin", "Ostrich", "Cassowary"], answerIndex: 2, emoji: "🦤"),
                QuizQuestion(prompt: "What do giant pandas primarily eat?", options: ["Eucalyptus", "Bamboo", "Fish", "Berries"], answerIndex: 1, emoji: "🐼"),
                QuizQuestion(prompt: "Which sea creature carries its young in a pouch (male)?", options: ["Dolphin", "Seahorse", "Starfish", "Clownfish"], answerIndex: 1, emoji: "🐠"),
                QuizQuestion(prompt: "Which insect can lift many times its own body weight?", options: ["Ant", "Butterfly", "Dragonfly", "Moth"], answerIndex: 0, emoji: "🐜")
            ]
        )
    }
}
