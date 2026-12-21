import SwiftUI
import SwiftData
import RocketCore

struct ReportView: View {
    @Environment(AppState.self) private var appState
    @Query(sort: \FlightHistoryRecord.timestamp, order: .reverse)
    private var history: [FlightHistoryRecord]

    @State private var selectedRecord: FlightRecord?
    @State private var showGhostOverlay = true
    @State private var showHistorySheet = false

    private var activeRecord: FlightRecord? {
        selectedRecord ?? appState.latestFlight ?? history.first?.flightRecord
    }

    var body: some View {
        NavigationStack {
            Group {
                if let record = activeRecord {
                    ScrollView {
                        VStack(spacing: 14) {
                            DiagnosisView(record: record)

                            ReplayView(
                                record: record,
                                ghost: appState.ghostFlight,
                                showGhost: showGhostOverlay
                            )

                            TelemetryCharts(
                                record: record,
                                ghost: appState.ghostFlight,
                                showGhost: showGhostOverlay
                            )

                            // Flight Event Log
                            VStack(alignment: .leading, spacing: 6) {
                                Text("EVENT LOG (SEED #\(record.seed))")
                                    .font(.caption.monospaced().bold())
                                    .foregroundStyle(BlueprintTheme.accentCyan)
                                ForEach(record.events) { ev in
                                    HStack(alignment: .top) {
                                        Text(String(format: "T+%5.1fs", ev.time))
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(BlueprintTheme.textSecondary)
                                            .frame(width: 64, alignment: .leading)
                                        Text(ev.message)
                                            .font(.caption)
                                            .foregroundStyle(ev.isAnomaly ? BlueprintTheme.cpRed : BlueprintTheme.textPrimary)
                                        Spacer()
                                    }
                                }
                            }
                            .blueprintCard()
                        }
                        .padding(14)
                    }
                } else {
                    ContentUnavailableView(
                        "No Flight Report Yet",
                        systemImage: "chart.xyaxis.line",
                        description: Text("Launch a rocket from the Pad tab to inspect diagnostics, graphs, and replay.")
                    )
                }
            }
            .background(BlueprintTheme.background)
            .navigationTitle(activeRecord?.designSnapshot.name ?? "Flight Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if appState.ghostFlight != nil {
                        Toggle(isOn: $showGhostOverlay) {
                            Image(systemName: "square.on.square.dashed")
                        }
                        .toggleStyle(.button)
                        .tint(BlueprintTheme.accentCyan)
                        .accessibilityLabel(showGhostOverlay ? "Hide Ghost Flight Overlay" : "Show Ghost Flight Overlay")
                    }

                    Button {
                        showHistorySheet = true
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .disabled(history.isEmpty)
                    .accessibilityLabel("Flight History")
                }
            }
            .sheet(isPresented: $showHistorySheet) {
                NavigationStack {
                    List(history) { item in
                        Button {
                            selectedRecord = item.flightRecord
                            showHistorySheet = false
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.rocketName).font(.subheadline.bold())
                                    Text("\(item.bodyRaw.capitalized) • Max \(Int(item.maxAltitude)) m • \(item.outcomeRaw)")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(BlueprintTheme.textSecondary)
                                }
                                Spacer()
                                Text(item.timestamp, style: .time)
                                    .font(.caption2)
                                    .foregroundStyle(BlueprintTheme.textSecondary)
                            }
                        }
                        .listRowBackground(BlueprintTheme.panel)
                    }
                    .scrollContentBackground(.hidden)
                    .background(BlueprintTheme.background)
                    .navigationTitle("Flight History")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Close") { showHistorySheet = false }
                        }
                    }
                }
            }
            .onChange(of: appState.latestFlight?.id) { _, _ in
                selectedRecord = appState.latestFlight
            }
        }
    }
}
