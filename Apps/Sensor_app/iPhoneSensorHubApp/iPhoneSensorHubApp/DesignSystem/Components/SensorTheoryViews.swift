import SwiftUI

// MARK: - Formatted Sensor Theory Reference Views

struct SensorTheoryDetailView: View {
    let entry: SensorTheoryEntry
    var accentOverride: Color? = nil

    private var domain: SensorTheoryDomain? {
        SensorTheoryStore.domain(for: entry)
    }

    private var accent: Color {
        accentOverride ?? domain?.accent ?? LabTheme.cobalt
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Header card
                HStack(alignment: .top, spacing: 12) {
                    Text(String(format: "%02d", entry.number))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(accent)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                    VStack(alignment: .leading, spacing: 4) {
                        if let domain {
                            Label("\(domain.part) · \(domain.title)", systemImage: domain.symbol)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(accent)
                        }
                        Text(entry.title)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(LabTheme.primaryText)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LabTheme.cardSurface)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                theorySection(title: "WHAT IT IS", icon: "cpu", text: entry.whatItIs)

                // Theory & Math card with structured bullet callouts
                VStack(alignment: .leading, spacing: 10) {
                    Label("THEORY & MATH", systemImage: "function")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(accent)

                    if !entry.theoryIntro.isEmpty {
                        Text(entry.theoryIntro)
                            .font(.system(size: 13.5))
                            .foregroundStyle(LabTheme.primaryText)
                            .lineSpacing(3.5)
                            .textSelection(.enabled)
                    }

                    if !entry.theoryBullets.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(entry.theoryBullets.enumerated()), id: \.offset) { _, bullet in
                                bulletCard(bullet)
                            }
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LabTheme.cardSurface)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                theorySection(title: "HISTORY", icon: "clock.arrow.circlepath", text: entry.history)
                theorySection(title: "USE CASES", icon: "list.bullet.rectangle", text: entry.useCases)
                theorySection(title: "IN THIS APP & LIMITS", icon: "exclamationmark.triangle", text: entry.inThisApp, tint: LabTheme.amber)
            }
            .padding(16)
        }
        .background(LabTheme.canvas.ignoresSafeArea())
        .navigationTitle("#\(entry.number) Theory")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bulletCard(_ text: String) -> some View {
        let parts = text.split(separator: ":", maxSplits: 1).map(String.init)
        return VStack(alignment: .leading, spacing: 3) {
            if parts.count == 2 && parts[0].count <= 42 {
                Text(parts[0])
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(accent)
                Text(parts[1].trimmingCharacters(in: .whitespaces))
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundStyle(LabTheme.primaryText)
                    .lineSpacing(3)
                    .textSelection(.enabled)
            } else {
                Text(text)
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundStyle(LabTheme.primaryText)
                    .lineSpacing(3)
                    .textSelection(.enabled)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LabTheme.wellSurface)
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(accent.opacity(0.18), lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func theorySection(title: String, icon: String, text: String, tint: Color? = nil) -> some View {
        let color = tint ?? accent
        return VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 13.5))
                .foregroundStyle(LabTheme.primaryText)
                .lineSpacing(3.5)
                .textSelection(.enabled)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LabTheme.cardSurface)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct SensorTheoryLinkSection: View {
    let entries: [SensorTheoryEntry]
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("RELATED SENSOR THEORY", systemImage: "book.closed")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)

            ForEach(entries) { entry in
                NavigationLink {
                    SensorTheoryDetailView(entry: entry, accentOverride: accent)
                } label: {
                    HStack(spacing: 10) {
                        Text(String(format: "%02d", entry.number))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(accent)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(LabTheme.primaryText)
                                .multilineTextAlignment(.leading)
                            Text("Math · History · Limits")
                                .font(.system(size: 10.5))
                                .foregroundStyle(LabTheme.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(LabTheme.secondaryText)
                    }
                    .padding(10)
                    .background(LabTheme.wellSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LabTheme.cardSurface)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct SensorTheoryOverviewSection: View {
    let document: SensorTheoryDocument

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(document.subtitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(LabTheme.primaryText)
            Text(document.howToRead)
                .font(.system(size: 12))
                .foregroundStyle(LabTheme.secondaryText)
                .lineSpacing(2.5)
            Text(document.vendorNote)
                .font(.system(size: 11.5))
                .foregroundStyle(LabTheme.amber)
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LabTheme.amber.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(document.conventions)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(LabTheme.cobalt)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LabTheme.cobalt.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .padding(.vertical, 4)
    }
}

struct SensorTheoryCrossCuttingView: View {
    let document: SensorTheoryDocument

    var body: some View {
        Group {
            Section("Sampling & Aliasing at a Glance") {
                ForEach(document.samplingTable) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(row.signal)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(LabTheme.primaryText)
                            Spacer()
                            Text("\(row.rate) · Nyq \(row.nyquist)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(LabTheme.cobalt)
                        }
                        Text(row.note)
                            .font(.system(size: 11.5))
                            .foregroundStyle(LabTheme.secondaryText)
                    }
                    .padding(.vertical, 2)
                }
            }

            Section("Typical Accuracy (Indicative)") {
                ForEach(document.accuracyTable) { row in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(row.measurement)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(LabTheme.primaryText)
                            Spacer()
                            Text(row.performance)
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(LabTheme.emerald)
                        }
                        Text("Main error source: \(row.errorSource)")
                            .font(.system(size: 11))
                            .foregroundStyle(LabTheme.secondaryText)
                    }
                    .padding(.vertical, 2)
                }
            }

            Section("Shared-Resource Lessons") {
                ForEach(Array(document.sharedResourceLessons.enumerated()), id: \.offset) { _, lesson in
                    Text(lesson)
                        .font(.system(size: 12.5))
                        .foregroundStyle(LabTheme.primaryText)
                        .lineSpacing(2)
                }
            }

            Section("Further Reading") {
                ForEach(Array(document.furtherReading.enumerated()), id: \.offset) { _, item in
                    Label(item, systemImage: "book")
                        .font(.system(size: 12))
                        .foregroundStyle(LabTheme.primaryText)
                }
            }
        }
    }
}
