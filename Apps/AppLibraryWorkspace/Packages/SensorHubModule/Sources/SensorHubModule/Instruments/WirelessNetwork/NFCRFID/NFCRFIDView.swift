#if NFC_ENABLED
import SwiftUI

struct NFCRFIDView: View {
    @ObservedObject var nfcRfid: NFCRFIDManager
    let compact: Bool

    var body: some View {
VStack(alignment: .leading, spacing: 12) {
    HStack(spacing: 8) {
        MetricCell(label: "CARRIER", value: "13.56 MHz HF")
        MetricCell(label: "RANGE", value: "~4–10 cm")
        MetricCell(label: "TAGS LOGGED", value: "\(nfcRfid.scannedTags.count)")
    }
    Text(nfcRfid.statusText).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)

    if !compact {
        HStack(spacing: 8) {
            Button {
                if nfcRfid.isSessionActive { nfcRfid.stop() } else { nfcRfid.startRFIDTagScan() }
            } label: {
                Label(nfcRfid.isSessionActive ? "Cancel NFC" : "Scan RFID / NFC Tag", systemImage: nfcRfid.isSessionActive ? "stop.circle.fill" : "wave.3.right.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: nfcRfid.isSessionActive ? LabTheme.crimson : LabTheme.navy, isActive: true))
        }

        VStack(alignment: .leading, spacing: 8) {
            Text("CUSTOM 13.56 MHz PAYLOAD").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.navy)
            Picker("Pass Profile", selection: Binding(get: { nfcRfid.selectedProfile }, set: { nfcRfid.selectProfile($0) })) {
                ForEach(NFCPayloadProfile.allCases) { prof in Text(prof.rawValue).tag(prof) }
            }.pickerStyle(.menu)
            HStack(spacing: 8) {
                Text("AID").font(.system(size: 11, weight: .bold, design: .monospaced)).frame(width: 34, alignment: .leading)
                TextField("Hex AID", text: $nfcRfid.customAIDHex).font(.system(size: 12, design: .monospaced)).textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .onChange(of: nfcRfid.customAIDHex) { _, _ in nfcRfid.rebuildCustomAPDU() }
            }
            HStack(spacing: 8) {
                Text("DATA").font(.system(size: 11, weight: .bold, design: .monospaced)).frame(width: 34, alignment: .leading)
                TextField("Payload", text: $nfcRfid.customPayloadText).font(.system(size: 12, design: .monospaced)).textFieldStyle(.roundedBorder)
                    .onChange(of: nfcRfid.customPayloadText) { _, _ in nfcRfid.rebuildCustomAPDU() }
            }
            Text(nfcRfid.generatedAPDUHex).font(.system(size: 10, design: .monospaced)).padding(8).frame(maxWidth: .infinity, alignment: .leading).background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 8))
            HStack(spacing: 8) {
                Button { nfcRfid.writeCustomPayloadToTag() } label: { Label("Write Tag", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: true))
                Button("HCE Status") { nfcRfid.triggerActiveHCECheck() }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
            }
        }
        .padding(10).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))

        if !nfcRfid.scannedTags.isEmpty {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(nfcRfid.scannedTags) { tag in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(tag.standard).font(.system(size: 11, weight: .bold)).foregroundStyle(LabTheme.navy)
                                Spacer()
                                Text(tag.frequencyMHz).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.teal)
                            }
                            Text("UID: \(tag.uidHex) · \(tag.details)").font(.system(size: 10, design: .monospaced))
                            Text(tag.ndefSummary).font(.system(size: 10, design: .monospaced)).foregroundStyle(LabTheme.secondaryText).lineLimit(2)
                        }
                        .padding(8).frame(maxWidth: .infinity, alignment: .leading).background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            .frame(maxHeight: 150).padding(6).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}
    }
}
#endif
