import SwiftUI
import RoomPlan
import SceneKit

@main
struct HouseScanApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @StateObject private var scanner = Scanner()

    var body: some View {
        if !RoomCaptureSession.isSupported {
            Text("This app needs a LiDAR device.")
        } else if let scene = scanner.scene {
            ZStack(alignment: .bottom) {
                WalkView(scene: scene).ignoresSafeArea()
                VStack {
                    Text(scanner.status).padding(8).background(.thinMaterial)
                    Button("New scan") { scanner.reset() }
                        .buttonStyle(.borderedProminent)
                }.padding()
            }
        } else {
            ZStack(alignment: .bottom) {
                CaptureContainer(view: scanner.captureView).ignoresSafeArea()
                VStack {
                    if let warning = scanner.warning {
                        Text(warning).foregroundStyle(.red).padding(8).background(.thinMaterial)
                    }
                    if scanner.isBusy { ProgressView() }
                    Text(scanner.status).padding(8).background(.thinMaterial)
                    if scanner.isScanning {
                        Button("Finish room") { scanner.stop() }
                            .buttonStyle(.borderedProminent)
                    } else if !scanner.isBusy {
                        if scanner.canAddRoom {
                            Button(scanner.roomCount == 0 ? "Start scan" : "Scan next room") {
                                scanner.start()
                            }.buttonStyle(.borderedProminent)
                        }
                        if scanner.roomCount > 0 {
                            Button("Finish house (\(scanner.roomCount))") { scanner.finishHouse() }
                                .buttonStyle(.bordered)
                        } else if scanner.hasSaved {
                            Button("Open saved house") { scanner.loadSaved() }
                                .buttonStyle(.bordered)
                        }
                    }
                }.padding()
            }
        }
    }
}

struct CaptureContainer: UIViewRepresentable {
    let view: RoomCaptureView
    func makeUIView(context: Context) -> RoomCaptureView { view }
    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}
