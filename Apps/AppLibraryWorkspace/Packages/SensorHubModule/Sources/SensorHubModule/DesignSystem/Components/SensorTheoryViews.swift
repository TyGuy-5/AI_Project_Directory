import SwiftUI

// MARK: - Long-Form Editorial Sensor Theory & Design Reference Views

struct SensorTheoryDetailView: View {
    let entry: SensorTheoryEntry
    var accentOverride: Color? = nil

    private var domain: SensorTheoryDomain? {
        SensorTheoryStore.domain(for: entry)
    }

    private var accent: Color {
        accentOverride ?? domain?.accent ?? LabTheme.cobalt
    }

    private var theoryParagraphs: [String] {
        var result: [String] = []
        if !entry.theoryIntro.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            result.append(entry.theoryIntro)
        }
        if !entry.theoryParagraphs.isEmpty {
            result.append(contentsOf: entry.theoryParagraphs)
        } else if !entry.theoryBullets.isEmpty {
            result.append(entry.theoryBullets.joined(separator: " "))
        }
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Editorial header
                VStack(alignment: .leading, spacing: 8) {
                    if let domain {
                        Text("\(domain.part.uppercased()) · \(domain.title.uppercased()) · ENTRY \(String(format: "%02d", entry.number))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accent)
                            .tracking(0.4)
                    } else {
                        Text("SENSOR THEORY · ENTRY \(String(format: "%02d", entry.number))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accent)
                            .tracking(0.4)
                    }

                    Text(entry.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(LabTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, 18)

                Divider()
                    .padding(.bottom, 22)

                EditorialProseSection(heading: "What It Is", paragraphs: splitParagraphs(entry.whatItIs))

                if !theoryParagraphs.isEmpty {
                    Divider().padding(.vertical, 20)
                    EditorialProseSection(heading: "Physical Theory & Mathematics", paragraphs: theoryParagraphs)
                }

                if !entry.designDecisions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Divider().padding(.vertical, 20)
                    EditorialProseSection(heading: "Design Decisions in This App", paragraphs: splitParagraphs(entry.designDecisions))
                }

                Divider().padding(.vertical, 20)
                EditorialProseSection(heading: "Historical Context", paragraphs: splitParagraphs(entry.history))

                Divider().padding(.vertical, 20)
                EditorialProseSection(heading: "Real-World Use Cases", paragraphs: splitParagraphs(entry.useCases))

                Divider().padding(.vertical, 20)
                EditorialProseSection(heading: "In This App & Known Limits", paragraphs: splitParagraphs(entry.inThisApp))
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 22)
        }
        .background(LabTheme.cardSurface.ignoresSafeArea())
        .navigationTitle("Entry \(entry.number)")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct EditorialProseSection: View {
    let heading: String
    let paragraphs: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(heading)
                .font(.title3.weight(.bold))
                .foregroundStyle(LabTheme.primaryText)

            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                LaTeXRichTextView(
                    text: paragraph,
                    fontSize: 17,
                    color: LabTheme.primaryText.opacity(0.92),
                    equationColor: UIColor(red: 0.08, green: 0.11, blue: 0.16, alpha: 1.0)
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

func splitParagraphs(_ text: String) -> [String] {
    text
        .components(separatedBy: "\n\n")
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
}

struct SensorTheoryLinkSection: View {
    let entries: [SensorTheoryEntry]
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Underlying Sensor Theory")
                .font(.title3.weight(.bold))
                .foregroundStyle(LabTheme.primaryText)

            Text("Read the full physics, mathematical derivations, historical lineage, and hardware-level design decisions behind this instrument.")
                .font(.subheadline)
                .foregroundStyle(LabTheme.secondaryText)
                .lineSpacing(3.5)

            VStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
                    NavigationLink {
                        SensorTheoryDetailView(entry: entry, accentOverride: accent)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Text(String(format: "%02d", entry.number))
                                .font(.caption.monospaced().weight(.bold))
                                .foregroundStyle(accent)
                                .frame(width: 28, alignment: .leading)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.title)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(LabTheme.primaryText)
                                    .multilineTextAlignment(.leading)
                                Text("Long-form physics, math, history & app design rationale")
                                    .font(.caption)
                                    .foregroundStyle(LabTheme.secondaryText)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(LabTheme.secondaryText)
                        }
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if idx + 1 < entries.count {
                        Divider()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SensorTheoryOverviewSection: View {
    let document: SensorTheoryDocument

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(document.subtitle)
                .font(.headline)
                .foregroundStyle(LabTheme.primaryText)
            Text(document.howToRead)
                .font(.body)
                .foregroundStyle(LabTheme.primaryText.opacity(0.9))
                .lineSpacing(5)
            Text(document.vendorNote)
                .font(.subheadline)
                .foregroundStyle(LabTheme.secondaryText)
                .lineSpacing(4)
            LaTeXRichTextView(
                text: document.conventions,
                fontSize: 14,
                color: LabTheme.secondaryText,
                equationColor: UIColor(red: 0.30, green: 0.35, blue: 0.42, alpha: 1.0)
            )
        }
        .padding(.vertical, 6)
    }
}

struct SensorTheoryCrossCuttingView: View {
    let document: SensorTheoryDocument

    var body: some View {
        Group {
            Section("Sampling & Aliasing Reference") {
                ForEach(document.samplingTable) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.signal)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(LabTheme.primaryText)
                        Text("Sample rate: \(row.rate) · Nyquist limit: \(row.nyquist)")
                            .font(.caption.monospaced())
                            .foregroundStyle(LabTheme.cobalt)
                        Text(row.note)
                            .font(.subheadline)
                            .foregroundStyle(LabTheme.secondaryText)
                            .lineSpacing(3.5)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("Typical Accuracy & Error Sources") {
                ForEach(document.accuracyTable) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.measurement)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(LabTheme.primaryText)
                        Text(row.performance)
                            .font(.caption.monospaced())
                            .foregroundStyle(LabTheme.emerald)
                        Text("Primary error source: \(row.errorSource)")
                            .font(.subheadline)
                            .foregroundStyle(LabTheme.secondaryText)
                            .lineSpacing(3.5)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("Shared-Resource Architecture Lessons") {
                ForEach(Array(document.sharedResourceLessons.enumerated()), id: \.offset) { _, lesson in
                    Text(lesson)
                        .font(.body)
                        .foregroundStyle(LabTheme.primaryText)
                        .lineSpacing(5)
                        .padding(.vertical, 4)
                }
            }

            Section("Further Reading") {
                ForEach(Array(document.furtherReading.enumerated()), id: \.offset) { _, item in
                    Text(item)
                        .font(.subheadline)
                        .foregroundStyle(LabTheme.primaryText)
                        .lineSpacing(3)
                        .padding(.vertical, 2)
                }
            }
        }
    }
}
