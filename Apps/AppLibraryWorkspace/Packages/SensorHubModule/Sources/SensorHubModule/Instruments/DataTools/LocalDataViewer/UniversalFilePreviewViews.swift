import SwiftUI
import SceneKit
import SceneKit.ModelIO
import ModelIO
import QuickLook
import AVKit
import UIKit
import Darwin

// MARK: - Universal QuickLook Preview (native AR/3D for USDZ + fallback for any file type)

struct QuickLookPreviewSheet: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url)
    }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let ctrl = QLPreviewController()
        ctrl.dataSource = context.coordinator
        return ctrl
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {
        if context.coordinator.url != url {
            context.coordinator.url = url
            uiViewController.reloadData()
        }
    }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL
        init(url: URL) { self.url = url }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

// MARK: - LiDAR Point Cloud 3D Viewer (.ply, .xyz, .asc, .pts)

struct ParsedPointCloudStats: Sendable {
    let pointCount: Int
    let hasColor: Bool
    let sizeX: Float
    let sizeY: Float
    let sizeZ: Float
    let wasSubsampled: Bool
}

struct PointCloud3DPreviewView: View {
    let url: URL
    let onOpenQuickLook: () -> Void

    @State private var scene: SCNScene? = nil
    @State private var stats: ParsedPointCloudStats? = nil
    @State private var errorMessage: String? = nil
    @State private var isLoading: Bool = true
    @State private var resetToken: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                if let scene {
                    InteractiveSceneView(scene: scene, resetToken: resetToken)
                } else if isLoading {
                    ProgressView("Loading point cloud...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text(errorMessage ?? "Unable to parse point cloud.")
                        .font(.subheadline)
                        .foregroundStyle(LabTheme.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(16)
                }
            }
            .frame(height: 300)
            .background(Color(red: 0.06, green: 0.08, blue: 0.12))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            if let stats {
                HStack(spacing: 8) {
                    MetricCell(label: "POINTS", value: stats.wasSubsampled ? "\(stats.pointCount) (sub)" : "\(stats.pointCount)")
                    MetricCell(label: "COLOR", value: stats.hasColor ? "RGB" : "Height")
                    MetricCell(label: "BOUNDS (M)", value: String(format: "%.1f×%.1f×%.1f", stats.sizeX, stats.sizeY, stats.sizeZ))
                }
            }

            HStack(spacing: 8) {
                Button {
                    resetToken &+= 1
                } label: {
                    Label("Reset View", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))

                Button {
                    onOpenQuickLook()
                } label: {
                    Label("Quick Look", systemImage: "eye")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
            }

            Text("Drag to orbit · Pinch to zoom · Two-finger drag to pan.")
                .font(.caption)
                .foregroundStyle(LabTheme.secondaryText)
        }
        .task(id: url) {
            isLoading = true
            errorMessage = nil
            let result = await Task.detached(priority: .userInitiated) {
                Self.loadPointCloudScene(from: url)
            }.value
            if let result {
                scene = result.scene
                stats = result.stats
            } else {
                scene = nil
                stats = nil
                errorMessage = "Could not parse vertex coordinates from \(url.lastPathComponent)."
            }
            isLoading = false
        }
    }

    private nonisolated static func loadPointCloudScene(from url: URL) -> (scene: SCNScene, stats: ParsedPointCloudStats)? {
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let ext = url.pathExtension.lowercased()
        let lines = raw.split(whereSeparator: \.isNewline)
        guard !lines.isEmpty else { return nil }

        var startIndex = 0
        var hasRGBHint = false
        if ext == "ply" {
            var foundEnd = false
            for (i, line) in lines.enumerated() {
                let s = line.trimmingCharacters(in: .whitespaces)
                if s.hasPrefix("property") && (s.contains("red") || s.contains("green") || s.contains("blue")) {
                    hasRGBHint = true
                }
                if s == "end_header" {
                    startIndex = i + 1
                    foundEnd = true
                    break
                }
            }
            if !foundEnd { return nil }
        } else if ext == "pts" {
            // Leica PTS starts with point count on line 1.
            if Int(lines[0].trimmingCharacters(in: .whitespaces)) != nil {
                startIndex = 1
            }
            hasRGBHint = true
        }

        let maxRenderPoints = 120_000
        let remaining = lines.count - startIndex
        guard remaining > 0 else { return nil }
        let strideStep = Swift.max(1, Int(ceil(Double(remaining) / Double(maxRenderPoints))))
        let wasSubsampled = strideStep > 1

        var positions: [SCNVector3] = []
        var colors: [Float] = []
        positions.reserveCapacity(Swift.min(remaining, maxRenderPoints))
        colors.reserveCapacity(Swift.min(remaining, maxRenderPoints) * 3)

        var minX: Float = .greatestFiniteMagnitude, maxX: Float = -.greatestFiniteMagnitude
        var minY: Float = .greatestFiniteMagnitude, maxY: Float = -.greatestFiniteMagnitude
        var minZ: Float = .greatestFiniteMagnitude, maxZ: Float = -.greatestFiniteMagnitude
        var anyColor = false

        var idx = startIndex
        while idx < lines.count {
            let parts = lines[idx].split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "," })
            idx += strideStep
            guard parts.count >= 3,
                  let x = Float(parts[0]),
                  let y = Float(parts[1]),
                  let z = Float(parts[2]),
                  x.isFinite, y.isFinite, z.isFinite else { continue }

            positions.append(SCNVector3(x, y, z))
            if x < minX { minX = x }; if x > maxX { maxX = x }
            if y < minY { minY = y }; if y > maxY { maxY = y }
            if z < minZ { minZ = z }; if z > maxZ { maxZ = z }

            var r: Float = -1, g: Float = -1, b: Float = -1
            if ext == "pts", parts.count >= 7,
               let rr = Float(parts[4]), let gg = Float(parts[5]), let bb = Float(parts[6]) {
                r = rr > 1.0 ? rr / 255.0 : rr
                g = gg > 1.0 ? gg / 255.0 : gg
                b = bb > 1.0 ? bb / 255.0 : bb
                anyColor = true
            } else if parts.count >= 6, (hasRGBHint || ext == "asc" || ext == "ply" || ext == "xyz"),
                      let rr = Float(parts[3]), let gg = Float(parts[4]), let bb = Float(parts[5]) {
                r = rr > 1.0 ? rr / 255.0 : rr
                g = gg > 1.0 ? gg / 255.0 : gg
                b = bb > 1.0 ? bb / 255.0 : bb
                anyColor = true
            }
            colors.append(contentsOf: [r, g, b])
        }

        guard !positions.isEmpty else { return nil }

        let sizeX = Swift.max(0, maxX - minX)
        let sizeY = Swift.max(0, maxY - minY)
        let sizeZ = Swift.max(0, maxZ - minZ)
        let cx = (minX + maxX) * 0.5
        let cy = (minY + maxY) * 0.5
        let cz = (minZ + maxZ) * 0.5
        let spanY = Swift.max(sizeY, 1e-4)

        var centered: [SCNVector3] = []
        centered.reserveCapacity(positions.count)
        var finalColors: [Float] = []
        finalColors.reserveCapacity(positions.count * 3)

        for i in 0..<positions.count {
            let p = positions[i]
            centered.append(SCNVector3(p.x - cx, p.y - cy, p.z - cz))
            if anyColor && colors[i * 3] >= 0 {
                finalColors.append(contentsOf: [colors[i * 3], colors[i * 3 + 1], colors[i * 3 + 2]])
            } else {
                // Elevation gradient (cobalt -> teal -> amber) when no RGB vertex color exists.
                let t: Float = Swift.max(0.0, Swift.min(1.0, (p.y - minY) / spanY))
                let distMid: Float = Swift.abs(t - 0.5)
                let cr: Float = 0.18 + 0.72 * t
                let cg: Float = 0.45 + 0.42 * (1.0 - distMid * 2.0)
                let cb: Float = 0.95 - 0.70 * t
                finalColors.append(contentsOf: [cr, cg, cb])
            }
        }

        let posSource = SCNGeometrySource(vertices: centered)
        let colorData = finalColors.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorSource = SCNGeometrySource(
            data: colorData,
            semantic: .color,
            vectorCount: centered.count,
            usesFloatComponents: true,
            componentsPerVector: 3,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<Float>.size * 3
        )

        var indices = [UInt32]()
        indices.reserveCapacity(centered.count)
        for i in 0..<centered.count { indices.append(UInt32(i)) }
        let indexData = indices.withUnsafeBufferPointer { Data(buffer: $0) }
        let element = SCNGeometryElement(
            data: indexData,
            primitiveType: .point,
            primitiveCount: centered.count,
            bytesPerIndex: MemoryLayout<UInt32>.size
        )
        element.pointSize = 2.6
        element.minimumPointScreenSpaceRadius = 1.5
        element.maximumPointScreenSpaceRadius = 5.0

        let geometry = SCNGeometry(sources: [posSource, colorSource], elements: [element])
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        geometry.materials = [mat]

        let scene = SCNScene()
        let cloudNode = SCNNode(geometry: geometry)
        scene.rootNode.addChildNode(cloudNode)

        let radius = Swift.max(0.5, sqrt(sizeX * sizeX + sizeY * sizeY + sizeZ * sizeZ) * 0.5)
        let camNode = SCNNode()
        camNode.name = "defaultCamera"
        camNode.camera = SCNCamera()
        camNode.camera?.zNear = 0.01
        camNode.camera?.zFar = Double(radius * 20.0 + 50.0)
        camNode.position = SCNVector3(0, radius * 0.35, radius * 2.2)
        camNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(camNode)

        let stats = ParsedPointCloudStats(
            pointCount: centered.count,
            hasColor: anyColor,
            sizeX: sizeX,
            sizeY: sizeY,
            sizeZ: sizeZ,
            wasSubsampled: wasSubsampled
        )
        return (scene, stats)
    }
}

// MARK: - 3D Mesh Viewer (.obj, .stl, .usdz)

struct Model3DPreviewView: View {
    let url: URL
    let onOpenQuickLook: () -> Void

    @State private var scene: SCNScene? = nil
    @State private var boundsText: String = "--"
    @State private var errorMessage: String? = nil
    @State private var isLoading: Bool = true
    @State private var resetToken: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                if let scene {
                    InteractiveSceneView(scene: scene, resetToken: resetToken)
                } else if isLoading {
                    ProgressView("Loading 3D model...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 8) {
                        Text(errorMessage ?? "Could not build inline 3D preview.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                        Button("Open in Quick Look AR / 3D") { onOpenQuickLook() }
                            .buttonStyle(.borderedProminent)
                            .tint(LabTheme.cobalt)
                    }
                    .padding(16)
                }
            }
            .frame(height: 300)
            .background(Color(red: 0.08, green: 0.10, blue: 0.14))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack(spacing: 8) {
                MetricCell(label: "FORMAT", value: url.pathExtension.uppercased())
                MetricCell(label: "BOUNDS (M)", value: boundsText)
            }

            HStack(spacing: 8) {
                Button {
                    resetToken &+= 1
                } label: {
                    Label("Reset View", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))

                Button {
                    onOpenQuickLook()
                } label: {
                    Label(url.pathExtension.lowercased() == "usdz" ? "AR Quick Look" : "Quick Look", systemImage: "arkit")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: url.pathExtension.lowercased() == "usdz"))
            }

            Text("Drag to orbit · Pinch to zoom · Two-finger drag to pan.")
                .font(.caption)
                .foregroundStyle(LabTheme.secondaryText)
        }
        .task(id: url) {
            isLoading = true
            errorMessage = nil
            let loaded = await Task.detached(priority: .userInitiated) {
                Self.loadModelScene(from: url)
            }.value
            if let loaded {
                scene = loaded.scene
                boundsText = loaded.boundsText
            } else {
                scene = nil
                boundsText = "--"
                errorMessage = "Tap Quick Look below to inspect \(url.lastPathComponent) natively."
            }
            isLoading = false
        }
    }

    private nonisolated static func loadModelScene(from url: URL) -> (scene: SCNScene, boundsText: String)? {
        let scene: SCNScene
        if let direct = try? SCNScene(url: url, options: [.checkConsistency: true]) {
            scene = direct
        } else {
            let asset = MDLAsset(url: url)
            asset.loadTextures()
            let converted = SCNScene(mdlAsset: asset)
            guard !converted.rootNode.childNodes.isEmpty else { return nil }
            scene = converted
        }

        let (minB, maxB) = scene.rootNode.boundingBox
        let sizeX = maxB.x - minB.x
        let sizeY = maxB.y - minB.y
        let sizeZ = maxB.z - minB.z
        let cx = (minB.x + maxB.x) * 0.5
        let cy = (minB.y + maxB.y) * 0.5
        let cz = (minB.z + maxB.z) * 0.5

        let wrapper = SCNNode()
        for child in scene.rootNode.childNodes {
            wrapper.addChildNode(child)
        }
        wrapper.position = SCNVector3(-cx, -cy, -cz)
        scene.rootNode.addChildNode(wrapper)

        // Ensure double-sided visibility & gentle neutral lighting on raw LiDAR OBJ/STL meshes.
        wrapper.enumerateChildNodes { node, _ in
            if let geom = node.geometry {
                if geom.materials.isEmpty {
                    let mat = SCNMaterial()
                    mat.diffuse.contents = UIColor(red: 0.52, green: 0.68, blue: 0.88, alpha: 1.0)
                    mat.isDoubleSided = true
                    geom.materials = [mat]
                } else {
                    for mat in geom.materials {
                        mat.isDoubleSided = true
                    }
                }
            }
        }

        let radius = Swift.max(0.5, sqrt(sizeX * sizeX + sizeY * sizeY + sizeZ * sizeZ) * 0.5)
        let camNode = SCNNode()
        camNode.name = "defaultCamera"
        camNode.camera = SCNCamera()
        camNode.camera?.zNear = 0.01
        camNode.camera?.zFar = Double(radius * 20.0 + 50.0)
        camNode.position = SCNVector3(0, radius * 0.5, radius * 2.4)
        camNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(camNode)

        let keyLight = SCNNode()
        keyLight.light = SCNLight()
        keyLight.light?.type = .directional
        keyLight.light?.intensity = 900
        keyLight.eulerAngles = SCNVector3(-0.7, 0.5, 0)
        scene.rootNode.addChildNode(keyLight)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 450
        scene.rootNode.addChildNode(ambient)

        let bounds = String(format: "%.1f×%.1f×%.1f", sizeX, sizeY, sizeZ)
        return (scene, bounds)
    }
}

private struct InteractiveSceneView: UIViewRepresentable {
    let scene: SCNScene
    let resetToken: Int

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = scene
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = true
        view.backgroundColor = UIColor(red: 0.06, green: 0.08, blue: 0.12, alpha: 1.0)
        view.antialiasingMode = .multisampling2X
        view.pointOfView = scene.rootNode.childNode(withName: "defaultCamera", recursively: false)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        if uiView.scene !== scene {
            uiView.scene = scene
            uiView.pointOfView = scene.rootNode.childNode(withName: "defaultCamera", recursively: false)
        }
        if context.coordinator.lastResetToken != resetToken {
            context.coordinator.lastResetToken = resetToken
            if let cam = scene.rootNode.childNode(withName: "defaultCamera", recursively: false) {
                uiView.pointOfView = cam
                uiView.defaultCameraController.target = SCNVector3(0, 0, 0)
            }
        }
    }

    final class Coordinator {
        var lastResetToken: Int = 0
    }
}

// MARK: - Image Preview (.dng, .jpg, .heic, .png)

struct ImageFilePreviewView: View {
    let url: URL
    let onOpenQuickLook: () -> Void

    @State private var image: UIImage? = nil
    @State private var scale: CGFloat = 1.0
    @State private var baseScale: CGFloat = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                Color(red: 0.06, green: 0.08, blue: 0.12)
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .scaleEffect(scale)
                        .gesture(
                            MagnificationGesture()
                                .onChanged { val in scale = Swift.max(1.0, Swift.min(5.0, baseScale * val)) }
                                .onEnded { _ in baseScale = scale }
                        )
                        .onTapGesture(count: 2) {
                            withAnimation(.snappy(duration: 0.2)) {
                                scale = scale > 1.2 ? 1.0 : 2.5
                                baseScale = scale
                            }
                        }
                } else {
                    Text("Decoding image preview...")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(height: 300)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            if let image {
                HStack(spacing: 8) {
                    MetricCell(label: "DIMENSIONS", value: "\(Int(image.size.width * image.scale))×\(Int(image.size.height * image.scale))")
                    MetricCell(label: "FORMAT", value: url.pathExtension.uppercased())
                }
            }

            Button { onOpenQuickLook() } label: {
                Label("Full-Screen Quick Look", systemImage: "arrow.up.left.and.arrow.down.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
        }
        .task(id: url) {
            scale = 1.0
            baseScale = 1.0
            image = await Task.detached(priority: .userInitiated) {
                UIImage(contentsOfFile: url.path)
            }.value
        }
    }
}

// MARK: - Video & Audio Preview (.mov, .mp4, .wav, .m4a)

struct MediaFilePreviewView: View {
    let url: URL
    let isAudioOnly: Bool
    let onOpenQuickLook: () -> Void

    @State private var player: AVPlayer? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let player {
                VideoPlayer(player: player)
                    .frame(height: isAudioOnly ? 110 : 280)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                ProgressView("Preparing player...")
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .background(LabTheme.wellSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Button { onOpenQuickLook() } label: {
                Label("Open in Quick Look", systemImage: "eye")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
        }
        .onAppear {
            player = AVPlayer(url: url)
        }
        .onChange(of: url) { _, newURL in
            player?.pause()
            player = AVPlayer(url: newURL)
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}

// MARK: - Text & Source Code Preview (.txt, .py, .c, .r, .md, .xml, raw .json)

struct TextCodePreviewView: View {
    let url: URL

    @State private var text: String = ""
    @State private var lineCount: Int = 0
    @State private var wasTruncated: Bool = false
    @State private var copied: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                MetricCell(label: "LINES", value: wasTruncated ? "\(lineCount)+" : "\(lineCount)")
                MetricCell(label: "FORMAT", value: url.pathExtension.isEmpty ? "TEXT" : url.pathExtension.uppercased())
                Button {
                    UIPasteboard.general.string = text
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(LabActionButtonStyle(color: copied ? LabTheme.emerald : LabTheme.cobalt))
            }

            ScrollView([.vertical, .horizontal]) {
                Text(text.isEmpty ? "(Empty file)" : text)
                    .font(.caption.monospaced())
                    .foregroundStyle(LabTheme.primaryText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(maxHeight: 320)
            .background(LabTheme.wellSurface)
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            if wasTruncated {
                Text("Preview capped at 256 KB. Share or open in Quick Look for the full file.")
                    .font(.caption)
                    .foregroundStyle(LabTheme.amber)
            }
        }
        .task(id: url) {
            let maxBytes = 256 * 1024
            let loaded = await Task.detached(priority: .userInitiated) { () -> (String, Int, Bool) in
                guard let handle = try? FileHandle(forReadingFrom: url) else {
                    return ("Unable to read file.", 0, false)
                }
                defer { try? handle.close() }
                let data = (try? handle.read(upToCount: maxBytes + 1)) ?? Data()
                let truncated = data.count > maxBytes
                let sliced = truncated ? data.prefix(maxBytes) : data
                let str = String(decoding: sliced, as: UTF8.self)
                let lines = str.reduce(0) { $0 + ($1 == "\n" ? 1 : 0) } + (str.isEmpty ? 0 : 1)
                return (str, lines, truncated)
            }.value
            text = loaded.0
            lineCount = loaded.1
            wasTruncated = loaded.2
        }
    }
}
