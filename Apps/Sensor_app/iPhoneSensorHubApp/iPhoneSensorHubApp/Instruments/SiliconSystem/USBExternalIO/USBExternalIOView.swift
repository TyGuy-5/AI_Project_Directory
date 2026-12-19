import SwiftUI
import Combine
import Foundation
import UIKit
import UniformTypeIdentifiers
import QuartzCore
import Darwin

struct FolderPickerSheet: UIViewControllerRepresentable {
    let onPick: @Sendable (URL) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: @Sendable (URL) -> Void
        init(onPick: @escaping @Sendable (URL) -> Void) { self.onPick = onPick }
        nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let first = urls.first else { return }
            Task { @MainActor in onPick(first) }
        }
    }
}

struct USBExternalIOView: View {
    @ObservedObject var plugin: USBExternalIOPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.benchmarkTargetName)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button("Scan I/O") { plugin.scanIO() }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
            }

            HStack(spacing: 8) {
                MetricCell(label: "WRITE MB/S", value: plugin.writeMBps.map { String(format: "%.0f", $0) } ?? "--")
                MetricCell(label: "READ MB/S", value: plugin.readMBps.map { String(format: "%.0f", $0) } ?? "--")
                MetricCell(label: "DISPLAYS", value: "\(plugin.externalDisplays.count)")
            }

            if !compact {
                HStack(spacing: 8) {
                    Button("Pick USB Folder") { plugin.showFolderPicker = true }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                        .frame(maxWidth: .infinity)
                    Button(plugin.isBenchmarking ? "Cancel" : "Run 32MB Bench") {
                        if plugin.isBenchmarking { plugin.pause() } else { plugin.runStorageBenchmark() }
                    }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isBenchmarking ? LabTheme.crimson : LabTheme.cobalt, isActive: plugin.isBenchmarking))
                    .frame(maxWidth: .infinity)
                }

                ForEach(plugin.externalDisplays) { d in
                    Text("Display: \(d.resolution) @ \(d.maxHz) Hz (×\(Int(d.scale)))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                }
                ForEach(plugin.volumes) { v in
                    Text("Vol: \(v.name) | \(String(format: "%.1f/%.1f GB", v.freeGB, v.totalGB)) \(v.isRemovable ? "[USB]" : "")")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                }
            }
        }
        .onAppear {
            if plugin.externalDisplays.isEmpty { plugin.scanIO() }
        }
        .sheet(isPresented: $plugin.showFolderPicker) {
            FolderPickerSheet { url in
                Task { @MainActor in plugin.setPickedFolder(url) }
            }
        }
    }
}
