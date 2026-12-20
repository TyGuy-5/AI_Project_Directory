import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import CoreImage
import UIKit

struct CameraScopesColorView: View {
    @ObservedObject var plugin: CameraScopesColorPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabSegmentBar(
                items: ScopesColorTab.allCases,
                selection: Binding(
                    get: { plugin.activeTab },
                    set: { plugin.activeTab = $0; plugin.syncFlags() }
                ),
                title: \.rawValue,
                accent: plugin.accent
            )

            HStack {
                Text(plugin.statusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Button(plugin.isActive ? "Stop Cam" : "Start Cam") { plugin.toggle() }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.teal, isActive: plugin.isActive))
            }

            if !compact {
                HStack(spacing: 10) {
                    if let img = plugin.previewImage {
                        Image(uiImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 112, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                Group {
                                    if plugin.activeTab == .colorimeter {
                                        Circle().stroke(.white, lineWidth: 2).frame(width: 18, height: 18)
                                    }
                                }
                            )
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LabTheme.wellSurface)
                            .frame(width: 112, height: 112)
                            .overlay(Image(systemName: "camera").foregroundStyle(LabTheme.secondaryText))
                    }

                    if plugin.activeTab == .scopes {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                MetricCell(label: "MEAN IRE", value: String(format: "%.0f%%", plugin.meanLumaIRE))
                                MetricCell(label: "CLIPPED", value: String(format: "%.1f%%", plugin.peakClipPct))
                            }
                            HStack(spacing: 6) {
                                Toggle("Peaking", isOn: $plugin.showPeaking)
                                    .toggleStyle(.button)
                                    .tint(LabTheme.crimson)
                                    .font(.system(size: 11, weight: .bold))
                                    .onChange(of: plugin.showPeaking) { _, _ in plugin.syncFlags() }
                                Toggle("Zebras", isOn: $plugin.showZebras)
                                    .toggleStyle(.button)
                                    .tint(LabTheme.amber)
                                    .font(.system(size: 11, weight: .bold))
                                    .onChange(of: plugin.showZebras) { _, _ in plugin.syncFlags() }
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(plugin.isActive ? Color(red: Double(plugin.sampleR) / 255, green: Double(plugin.sampleG) / 255, blue: Double(plugin.sampleB) / 255) : LabTheme.wellSurface)
                                .frame(height: 36)
                                .overlay(
                                    Group {
                                        if !plugin.isActive {
                                            Text("NO LIVE SAMPLE")
                                                .font(.caption2.monospaced().weight(.semibold))
                                                .foregroundStyle(LabTheme.secondaryText)
                                        }
                                    }
                                )
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                            Text(plugin.isActive ? plugin.hexText : "--")
                                .font(.headline.monospaced())
                                .foregroundStyle(plugin.isActive ? LabTheme.primaryText : LabTheme.secondaryText)
                            Text(plugin.isActive ? "RGB \(plugin.sampleR), \(plugin.sampleG), \(plugin.sampleB)" : "Start camera to sample")
                                .font(.caption2.monospaced())
                                .foregroundStyle(LabTheme.secondaryText)
                        }
                    }
                }

                if plugin.activeTab == .scopes {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Zebra Clip Threshold: \(Int(plugin.zebraIREThreshold))% IRE")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(LabTheme.secondaryText)
                            Spacer()
                        }
                        Slider(value: $plugin.zebraIREThreshold, in: 50...100, step: 1)
                            .onChange(of: plugin.zebraIREThreshold) { _, _ in plugin.syncFlags() }
                    }

                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("LUMA WAVEFORM").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                            if let wf = plugin.waveformImage {
                                Image(uiImage: wf).resizable().frame(height: 68).clipShape(RoundedRectangle(cornerRadius: 8))
                            } else {
                                RoundedRectangle(cornerRadius: 8).fill(LabTheme.wellSurface).frame(height: 68)
                            }
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("RGB PARADE").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                            if let p = plugin.paradeImage {
                                Image(uiImage: p).resizable().frame(height: 68).clipShape(RoundedRectangle(cornerRadius: 8))
                            } else {
                                RoundedRectangle(cornerRadius: 8).fill(LabTheme.wellSurface).frame(height: 68)
                            }
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("VECTOR").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                            Canvas { ctx, size in
                                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                                let r = Swift.min(size.width, size.height) / 2 - 4
                                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.25)), lineWidth: 1)
                                for pt in plugin.vectorDots {
                                    let x = pt.x * size.width, y = pt.y * size.height
                                    ctx.fill(Path(ellipseIn: CGRect(x: x - 1.2, y: y - 1.2, width: 2.4, height: 2.4)), with: .color(Color(red: 0.3, green: 0.9, blue: 0.7)))
                                }
                            }
                            .frame(width: 68, height: 68)
                            .background(Color(red: 0.06, green: 0.08, blue: 0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        MetricCell(label: "CIE L*a*b*", value: String(format: "%.0f, %+.0f, %+.0f", plugin.cieL, plugin.cieA, plugin.cieB))
                        MetricCell(label: "XYZ", value: plugin.xyzText)
                    }
                    HStack(spacing: 8) {
                        MetricCell(label: "CLOSEST MATCH", value: plugin.matchedSwatchName)
                        MetricCell(label: "dE76", value: String(format: "%.1f", plugin.matchedDeltaE))
                    }
                    Button(plugin.isFrozen ? "Resume Live Sample" : "Hold Sample") {
                        plugin.isFrozen.toggle()
                        plugin.syncFlags()
                    }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isFrozen ? LabTheme.emerald : LabTheme.cobalt, isActive: plugin.isFrozen))
                    .disabled(!plugin.isActive)
                }
            }
        }
    }
}
