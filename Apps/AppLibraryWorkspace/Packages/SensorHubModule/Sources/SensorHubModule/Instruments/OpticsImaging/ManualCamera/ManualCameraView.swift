import SwiftUI

struct ManualCameraView: View {
    @ObservedObject var manualCam: ManualCameraManager
    @ObservedObject var location: LocationHub
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                HStack(spacing: 8) {
                    MetricCell(label: "LENS", value: manualCam.selectedLens.rawValue)
                    MetricCell(label: "STATE", value: manualCam.isSessionRunning ? "LIVE" : "IDLE")
                }
            } else {
                manualPhotoBenchSection
            }
        }
    }

private var manualPhotoBenchSection: some View {
    VStack(alignment: .leading, spacing: 10) {
        HStack {
            Text(manualCam.statusText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)
                .lineLimit(2)
            Spacer()
            Button(manualCam.isSessionRunning ? "Stop" : "Open Cam") {
                if manualCam.isSessionRunning { manualCam.stopCamera() } else { manualCam.startCamera() }
            }
            .buttonStyle(LabActionButtonStyle(color: manualCam.isSessionRunning ? LabTheme.crimson : LabTheme.slate, isActive: manualCam.isSessionRunning, filledWhenInactive: true))
        }
        if manualCam.isSessionRunning {
            VolumeShutterBridge(isEnabled: true) {
                manualCam.capturePhoto(currentLocation: location.lastLocation)
            }
            .frame(width: 0, height: 0)
        }

        ZStack {
            if manualCam.isSessionRunning {
                CameraPreviewView(session: manualCam.captureSession)
                    .frame(height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(LabTheme.wellSurface)
                    .frame(height: 110)
                    .overlay(Text("Tap Open Cam to engage Manual Photonic Bench").font(.system(size: 12, design: .monospaced)).foregroundStyle(LabTheme.secondaryText))
            }
            if manualCam.isCapturing {
                VStack(spacing: 6) {
                    ProgressView(value: manualCam.captureProgress).tint(.white).frame(width: 140)
                    Text(manualCam.longExposureStackEnabled ? "Stacking Long Exposure..." : "Capturing...").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                }
                .padding(12)
                .background(Color.black.opacity(0.75))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }

        LabSegmentBar(items: ManualCameraLens.allCases, selection: Binding(get: { manualCam.selectedLens }, set: { manualCam.selectLens($0) }), title: \.rawValue, accent: LabTheme.slate)

        HStack(spacing: 8) {
            MetricCell(label: "NATIVE F-STOP", value: String(format: "f/%.2f (Fixed)", manualCam.physicalAperture))
            VStack(alignment: .leading, spacing: 4) {
                Text("FLASH").font(.system(size: 9.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                LabSegmentBar(items: ManualFlashSetting.allCases, selection: $manualCam.flashMode, title: \.rawValue, accent: LabTheme.amber)
            }
        }

        VStack(alignment: .leading, spacing: 8) {
            Toggle("Manual Shutter & ISO", isOn: $manualCam.manualExposureEnabled)
                .font(.system(size: 12, weight: .bold))
                .onChange(of: manualCam.manualExposureEnabled) { _, _ in manualCam.applyExposureSettings() }

            if manualCam.manualExposureEnabled {
                HStack {
                    Text("ISO \(Int(manualCam.isoValue))").font(.system(size: 11, weight: .bold, design: .monospaced)).frame(width: 78, alignment: .leading)
                    Slider(value: $manualCam.isoValue, in: manualCam.minISO...Swift.max(manualCam.minISO + 1, manualCam.maxISO))
                        .onChange(of: manualCam.isoValue) { _, _ in manualCam.applyExposureSettings() }
                }
                HStack {
                    Text("Shutter \(OpticalDepthManager.formatShutter(manualCam.shutterSeconds))").font(.system(size: 11, weight: .bold, design: .monospaced)).frame(width: 112, alignment: .leading)
                    Slider(value: $manualCam.shutterSeconds, in: manualCam.minShutterSeconds...Swift.max(manualCam.minShutterSeconds + 0.01, manualCam.maxShutterSeconds))
                        .onChange(of: manualCam.shutterSeconds) { _, _ in manualCam.applyExposureSettings() }
                }
            }
        }
        .padding(10)
        .background(LabTheme.wellSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10))

        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            Toggle("Photonic Engine", isOn: $manualCam.photonicEngineEnabled).font(.system(size: 12, weight: .semibold))
            Toggle("Long Exposure", isOn: $manualCam.longExposureStackEnabled).font(.system(size: 12, weight: .semibold))
            Toggle("HDR Capture", isOn: $manualCam.hdrEnabled).font(.system(size: 12, weight: .semibold))
                .onChange(of: manualCam.hdrEnabled) { _, _ in manualCam.applyExposureSettings() }
            Toggle(manualCam.appleLogSupported ? "Apple Log" : "P3 Wide", isOn: $manualCam.appleLogEnabled).font(.system(size: 12, weight: .semibold))
                .onChange(of: manualCam.appleLogEnabled) { _, _ in manualCam.applyExposureSettings() }
            Toggle("Stabilization", isOn: $manualCam.autoStabilizationEnabled).font(.system(size: 12, weight: .semibold))
                .onChange(of: manualCam.autoStabilizationEnabled) { _, _ in manualCam.applyExposureSettings() }
            Toggle("GPS Geotag", isOn: $manualCam.geotaggingEnabled).font(.system(size: 12, weight: .semibold))
        }
        .padding(10)
        .background(LabTheme.wellSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10))

        if manualCam.longExposureStackEnabled {
            HStack {
                Text(String(format: "Exposure Duration: %.1fs", manualCam.longExposureTotalSeconds)).font(.system(size: 11, weight: .bold, design: .monospaced))
                Slider(value: $manualCam.longExposureTotalSeconds, in: 1.0...15.0, step: 0.5)
            }
        }

        HStack(spacing: 10) {
            Button { manualCam.capturePhoto(currentLocation: location.lastLocation) } label: {
                Label(manualCam.longExposureStackEnabled ? "Capture Long Exp" : "Capture Photo", systemImage: "camera.shutter.button")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: manualCam.isSessionRunning))
            .disabled(!manualCam.isSessionRunning || manualCam.isCapturing)

            if let thumb = manualCam.lastCapturedImage {
                Image(uiImage: thumb).resizable().aspectRatio(contentMode: .fill).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
            }
        }
    }
}
}
