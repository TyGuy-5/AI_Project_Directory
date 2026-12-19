import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Darwin

struct AppIconArtworkView: View {
    private let bgPaper = Color(red: 0.96, green: 0.965, blue: 0.975)
    private let dialFace = Color.white
    private let dialBorder = Color(red: 0.78, green: 0.81, blue: 0.86)
    private let majorInk = Color(red: 0.08, green: 0.11, blue: 0.16)
    private let minorInk = Color(red: 0.45, green: 0.50, blue: 0.58)
    private let signalCobalt = Color(red: 0.07, green: 0.33, blue: 0.72)

    var body: some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            let center = CGPoint(x: 512, y: 512)
            ctx.fill(Path(rect), with: .color(bgPaper))
            let dialRect = CGRect(x: center.x - 364, y: center.y - 364, width: 728, height: 728)
            ctx.fill(Path(ellipseIn: dialRect), with: .color(dialFace))
            ctx.stroke(Path(ellipseIn: dialRect), with: .color(dialBorder), lineWidth: 8)
            ctx.fill(Path(roundedRect: CGRect(x: 501, y: 176, width: 22, height: 60), cornerRadius: 4), with: .color(signalCobalt))
            for step in 1..<12 {
                let angle = Double(step) * 30.0 * .pi / 180.0
                let isCard = (step % 3 == 0)
                let p1 = CGPoint(x: center.x + CGFloat(Darwin.sin(angle) * 328), y: center.y - CGFloat(Darwin.cos(angle) * 328))
                let p2 = CGPoint(x: center.x + CGFloat(Darwin.sin(angle) * (isCard ? 282 : 296)), y: center.y - CGFloat(Darwin.cos(angle) * (isCard ? 282 : 296)))
                var tick = Path(); tick.move(to: p1); tick.addLine(to: p2)
                ctx.stroke(tick, with: .color(isCard ? majorInk : minorInk), style: StrokeStyle(lineWidth: isCard ? 18 : 10, lineCap: .round))
            }
            var axis = Path(); axis.move(to: CGPoint(x: 240, y: 512)); axis.addLine(to: CGPoint(x: 784, y: 512))
            ctx.stroke(axis, with: .color(dialBorder), lineWidth: 6)
            var wave = Path()
            wave.move(to: CGPoint(x: 252, y: 512)); wave.addLine(to: CGPoint(x: 368, y: 512))
            wave.addLine(to: CGPoint(x: 452, y: 348)); wave.addLine(to: CGPoint(x: 572, y: 676))
            wave.addLine(to: CGPoint(x: 656, y: 512)); wave.addLine(to: CGPoint(x: 772, y: 512))
            ctx.stroke(wave, with: .color(majorInk), style: StrokeStyle(lineWidth: 34, lineCap: .round, lineJoin: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - 36, y: center.y - 36, width: 72, height: 72)), with: .color(dialFace))
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - 22, y: center.y - 22, width: 44, height: 44)), with: .color(signalCobalt))
        }
        .frame(width: 1024, height: 1024)
    }
}

struct AppIconExporterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var exportedURL: URL? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                AppIconArtworkView().scaleEffect(0.22).frame(width: 225, height: 225)
                    .clipShape(RoundedRectangle(cornerRadius: 48)).overlay(RoundedRectangle(cornerRadius: 48).stroke(LabTheme.hairline, lineWidth: 1))
                Text("Export the 1024x1024 PNG icon, AirDrop to your Mac, and drag into Xcode Assets -> AppIcon.")
                    .font(.system(size: 13)).foregroundStyle(LabTheme.secondaryText).multilineTextAlignment(.center).padding(.horizontal, 24)
                if let url = exportedURL {
                    ShareLink(item: url) { Label("Share AppIcon-1024.png", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: true))
                        .padding(.horizontal, 24)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle("App Icon Exporter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .onAppear {
                let renderer = ImageRenderer(content: AppIconArtworkView())
                renderer.scale = 1.0
                if let uiImg = renderer.uiImage, let data = uiImg.pngData() {
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-1024.png")
                    try? data.write(to: url)
                    exportedURL = url
                }
            }
        }
    }
}
