import SwiftUI
import RealityKit
import QuickLook

struct Tool3DViewer: View {
    let modelURL: URL
    @State private var arPreviewURL: URL?
    @State private var loadError: String?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if let loadError {
                ContentUnavailableView(
                    "Preview Unavailable",
                    systemImage: "cube.transparent",
                    description: Text("\(loadError)\nTap 'View in AR' to open with Quick Look.")
                )
            } else {
                RealityView { content in
                    do {
                        let entity = try await Entity(contentsOf: modelURL)

                        // Auto-center and normalize scale so any tool fits cleanly in the viewport
                        let bounds = entity.visualBounds(relativeTo: nil)
                        let maxDim = max(bounds.extents.x, max(bounds.extents.y, bounds.extents.z))
                        let scaleFactor: Float = maxDim > 0 ? (0.45 / maxDim) : 1.0

                        entity.scale = SIMD3<Float>(repeating: scaleFactor)
                        entity.position = -bounds.center * scaleFactor

                        let anchor = AnchorEntity(world: .zero)
                        anchor.addChild(entity)
                        content.add(anchor)
                    } catch {
                        await MainActor.run {
                            loadError = error.localizedDescription
                        }
                    }
                }
                .realityViewCameraControls(.orbit)
                .background(Color(.secondarySystemBackground))
            }

            Button {
                arPreviewURL = modelURL
            } label: {
                Label("View in AR", systemImage: "arkit")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .padding(12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .quickLookPreview($arPreviewURL)
    }
}
