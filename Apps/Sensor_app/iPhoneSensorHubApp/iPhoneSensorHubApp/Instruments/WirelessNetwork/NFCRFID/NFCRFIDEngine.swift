#if NFC_ENABLED
import Foundation
import Combine
@preconcurrency import CoreNFC

// CoreNFC reader session & tag APIs are not annotated Sendable in the SDK,
// but Apple explicitly permits invoking invalidate()/query/write across queues.
private struct NFCSendableBox<T>: @unchecked Sendable {
    let value: T
}

enum NFCPayloadProfile: String, CaseIterable, Identifiable {
    case tapToPay = "Tap-to-Pay (EMV)"
    case transitPass = "Transit Pass"
    case accessKey = "Access Key"
    case loyaltyPass = "Loyalty Pass"
    case customText = "Custom NDEF"

    var id: String { rawValue }

    var defaultAIDHex: String {
        switch self {
        case .tapToPay:    return "A0000000031010"
        case .transitPass: return "A0000000041010"
        case .accessKey:   return "F0010203040506"
        case .loyaltyPass: return "F04C4F59414C54"
        case .customText:  return "D2760000850101"
        }
    }

    var mimeType: String {
        switch self {
        case .tapToPay:    return "application/vnd.emv.token"
        case .transitPass: return "application/vnd.transit.pass"
        case .accessKey:   return "application/vnd.access.key"
        case .loyaltyPass: return "application/vnd.loyalty.pass"
        case .customText:  return "text/plain"
        }
    }
}

struct ScannedRFTagItem: Identifiable, Sendable {
    let id = UUID()
    let standard: String
    let frequencyMHz: String
    let uidHex: String
    let details: String
    let ndefSummary: String
    let scannedAt: Date
}

@MainActor
final class NFCRFIDManager: NSObject, ObservableObject, NFCTagReaderSessionDelegate, NFCNDEFReaderSessionDelegate {
    @Published var isHardwareAvailable: Bool = NFCNDEFReaderSession.readingAvailable
    @Published var isSessionActive: Bool = false
    @Published var statusText: String = NFCNDEFReaderSession.readingAvailable
        ? "13.56 MHz HF NFC/RFID Radio Ready"
        : "NFC Radio Unavailable (Simulator / Unsupported Device)"

    @Published var scannedTags: [ScannedRFTagItem] = []
    @Published var selectedProfile: NFCPayloadProfile = .accessKey
    @Published var customAIDHex: String = NFCPayloadProfile.accessKey.defaultAIDHex
    @Published var customPayloadText: String = "KEY-01-LAB-ACCESS"
    @Published var generatedAPDUHex: String = ""

    private var tagSession: NFCTagReaderSession?
    private var ndefWriteSession: NFCNDEFReaderSession?
    private var pendingWriteMessage: NFCNDEFMessage?
    weak var sharedContext: SharedSensorContext?

    override init() {
        super.init()
        rebuildCustomAPDU()
    }

    func selectProfile(_ profile: NFCPayloadProfile) {
        selectedProfile = profile
        customAIDHex = profile.defaultAIDHex
        switch profile {
        case .tapToPay:    customPayloadText = "EMV-TOKEN-TEST-0001"
        case .transitPass: customPayloadText = "TRANSIT-ZONE-1-PASS"
        case .accessKey:   customPayloadText = "KEY-01-LAB-ACCESS"
        case .loyaltyPass: customPayloadText = "MEMBER-ID-849201"
        case .customText:  customPayloadText = "SENSORHUB-13.56MHZ"
        }
        rebuildCustomAPDU()
    }

    func rebuildCustomAPDU() {
        let cleanAID = customAIDHex.uppercased().filter { "0123456789ABCDEF".contains($0) }
        let aidByteLen = cleanAID.count / 2
        let lcHex = String(format: "%02X", aidByteLen)
        let selectAPDU = "00 A4 04 00 \(lcHex) \(chunkHex(cleanAID)) 00"
        let payloadHex = Data(customPayloadText.utf8).map { String(format: "%02X", $0) }.joined(separator: " ")
        generatedAPDUHex = "SELECT: \(selectAPDU)\nDATA:   \(payloadHex) 90 00"
    }

    private func chunkHex(_ hex: String) -> String {
        var out: [String] = []
        var idx = hex.startIndex
        while idx < hex.endIndex {
            let next = hex.index(idx, offsetBy: 2, limitedBy: hex.endIndex) ?? hex.endIndex
            out.append(String(hex[idx..<next]))
            idx = next
        }
        return out.joined(separator: " ")
    }

    // MARK: 13.56 MHz RFID / NFC Multi-Protocol Reader (ISO 14443 / ISO 15693 / MIFARE / FeliCa)

    func stop() {
        tagSession?.invalidate()
        tagSession = nil
        ndefWriteSession?.invalidate()
        ndefWriteSession = nil
        pendingWriteMessage = nil
        isSessionActive = false
        sharedContext?.releaseResources(ownerID: "instrument.nfcRfid")
    }

    func startRFIDTagScan() {
        guard NFCTagReaderSession.readingAvailable else {
            statusText = "13.56 MHz NFC/RFID reader unavailable on this device"
            return
        }
        sharedContext?.acquireResources([.nfc], ownerID: "instrument.nfcRfid", label: "NFC / RFID") { [weak self] in
            self?.stop()
        }
        tagSession?.invalidate()
        ndefWriteSession?.invalidate()
        ndefWriteSession = nil
        let session = NFCTagReaderSession(
            pollingOption: [.iso14443, .iso15693, .iso18092],
            delegate: self,
            queue: nil
        )
        session?.alertMessage = "Hold top of iPhone within 4 cm of a 13.56 MHz NFC or HF RFID tag."
        session?.begin()
        tagSession = session
        isSessionActive = true
        statusText = "Polling 13.56 MHz field (ISO 14443 / 15693 / 18092)..."
    }

    // MARK: Write Custom NDEF Payload to Physical 13.56 MHz Tag

    func writeCustomPayloadToTag() {
        guard NFCNDEFReaderSession.readingAvailable else {
            statusText = "NFC Writer unavailable on this device"
            return
        }
        let cleanAID = customAIDHex.uppercased().filter { "0123456789ABCDEF".contains($0) }
        guard !cleanAID.isEmpty && cleanAID.count % 2 == 0 else {
            statusText = "AID must be non-empty even-length hex bytes."
            return
        }
        rebuildCustomAPDU()
        sharedContext?.acquireResources([.nfc], ownerID: "instrument.nfcRfid", label: "NFC Writer") { [weak self] in
            self?.stop()
        }

        let mimeData = Data(selectedProfile.mimeType.utf8)
        let payloadBytes = Data("\(cleanAID)|\(customPayloadText)".utf8)
        let record: NFCNDEFPayload
        if selectedProfile == .customText {
            record = NFCNDEFPayload.wellKnownTypeTextPayload(string: customPayloadText, locale: Locale(identifier: "en"))
                ?? NFCNDEFPayload(format: .media, type: mimeData, identifier: Data(), payload: payloadBytes)
        } else {
            record = NFCNDEFPayload(format: .media, type: mimeData, identifier: Data(), payload: payloadBytes)
        }

        pendingWriteMessage = NFCNDEFMessage(records: [record])
        tagSession?.invalidate()
        tagSession = nil
        ndefWriteSession?.invalidate()
        let session = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: false)
        session.alertMessage = "Hold writable 13.56 MHz tag near top of iPhone to output \(selectedProfile.rawValue)."
        session.begin()
        ndefWriteSession = session
        isSessionActive = true
        statusText = "Ready to write \(selectedProfile.rawValue) over 13.56 MHz..."
    }

    func triggerActiveHCECheck() {
        rebuildCustomAPDU()
        statusText = "HCE Frame Ready (\(selectedProfile.rawValue)). Note: Direct contactless card emulation (CardSession) requires Apple's restricted com.apple.developer.nfc.hce entitlement; use Write 13.56 MHz Tag to output onto physical tokens."
    }

    // MARK: NFCTagReaderSessionDelegate

    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {
        Task { @MainActor [weak self] in
            self?.isSessionActive = true
        }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.tagSession = nil
            if self.ndefWriteSession == nil {
                self.isSessionActive = false
                self.sharedContext?.releaseResources(ownerID: "instrument.nfcRfid")
            }
            if !msg.lowercased().contains("canceled") && !msg.lowercased().contains("first") {
                self.statusText = "RFID Session Ended: \(msg)"
            }
        }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else { return }
        session.connect(to: tag) { [weak self] err in
            if let err {
                session.invalidate(errorMessage: "Tag connection failed: \(err.localizedDescription)")
                return
            }

            let standard: String
            let uidData: Data
            let extraInfo: String

            switch tag {
            case .iso7816(let t):
                standard = "ISO 14443-4 / ISO 7816"
                uidData = t.identifier
                extraInfo = "AID: \(t.initialSelectedAID)"
            case .iso15693(let t):
                standard = "ISO 15693 (HF RFID)"
                uidData = t.identifier
                extraInfo = "IC Mfr: 0x\(String(format: "%02X", t.icManufacturerCode))"
            case .miFare(let t):
                standard = "MIFARE (ISO 14443-A)"
                uidData = t.identifier
                extraInfo = "Family: \(t.mifareFamily.rawValue)"
            case .feliCa(let t):
                standard = "FeliCa (ISO 18092)"
                uidData = t.currentIDm
                let sysHex = t.currentSystemCode.map { String(format: "%02X", $0) }.joined()
                extraInfo = "SysCode: \(sysHex)"
            @unknown default:
                standard = "13.56 MHz HF Tag"
                uidData = Data()
                extraInfo = "Generic"
            }

            let uidHex = uidData.map { String(format: "%02X", $0) }.joined(separator: ":")
            let ndefCapable: NFCNDEFTag? = {
                switch tag {
                case .iso7816(let t):  return t
                case .iso15693(let t): return t
                case .miFare(let t):   return t
                case .feliCa(let t):   return t
                @unknown default:      return nil
                }
            }()

            if let ndefTag = ndefCapable {
                let sessionBox = NFCSendableBox(value: session)
                ndefTag.readNDEF { message, _ in
                    let summary: String
                    if let recs = message?.records, !recs.isEmpty {
                        summary = recs.compactMap { rec in
                            String(data: rec.payload, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
                        }.joined(separator: " | ")
                    } else {
                        summary = "Raw RFID / No NDEF Records"
                    }
                    sessionBox.value.alertMessage = "Detected \(standard) [\(uidHex)]"
                    sessionBox.value.invalidate()

                    let item = ScannedRFTagItem(
                        standard: standard,
                        frequencyMHz: "13.56 MHz",
                        uidHex: uidHex.isEmpty ? "N/A" : uidHex,
                        details: extraInfo,
                        ndefSummary: summary.isEmpty ? "Binary Payload" : summary,
                        scannedAt: Date()
                    )
                    Task { @MainActor [weak self] in
                        self?.scannedTags.insert(item, at: 0)
                        self?.statusText = "Captured \(standard) UID \(item.uidHex)"
                    }
                }
            } else {
                session.invalidate()
                let item = ScannedRFTagItem(
                    standard: standard,
                    frequencyMHz: "13.56 MHz",
                    uidHex: uidHex.isEmpty ? "N/A" : uidHex,
                    details: extraInfo,
                    ndefSummary: "Non-NDEF RFID",
                    scannedAt: Date()
                )
                Task { @MainActor [weak self] in
                    self?.scannedTags.insert(item, at: 0)
                    self?.statusText = "Captured \(standard) UID \(item.uidHex)"
                }
            }
        }
    }

    // MARK: NFCNDEFReaderSessionDelegate (Tag Writer)

    nonisolated func readerSessionDidBecomeActive(_ session: NFCNDEFReaderSession) {}

    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.ndefWriteSession = nil
            if self.tagSession == nil {
                self.isSessionActive = false
                self.sharedContext?.releaseResources(ownerID: "instrument.nfcRfid")
            }
            if !msg.lowercased().contains("canceled") {
                self.statusText = "NFC Write Session: \(msg)"
            }
        }
    }

    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {}

    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didDetect tags: [NFCNDEFTag]) {
        guard let tag = tags.first else { return }
        let sessionBox = NFCSendableBox(value: session)
        let tagBox = NFCSendableBox(value: tag)
        session.connect(to: tag) { [weak self] err in
            if let err {
                sessionBox.value.invalidate(errorMessage: "Connect error: \(err.localizedDescription)")
                return
            }
            tagBox.value.queryNDEFStatus { status, _, queryErr in
                if let queryErr {
                    sessionBox.value.invalidate(errorMessage: "Query error: \(queryErr.localizedDescription)")
                    return
                }
                guard status == .readWrite else {
                    sessionBox.value.invalidate(errorMessage: "Tag is read-only or not NDEF formatted.")
                    return
                }
                Task { @MainActor [weak self] in
                    guard let msg = self?.pendingWriteMessage else {
                        sessionBox.value.invalidate(errorMessage: "No payload queued.")
                        return
                    }
                    tagBox.value.writeNDEF(msg) { writeErr in
                        if let writeErr {
                            sessionBox.value.invalidate(errorMessage: "Write failed: \(writeErr.localizedDescription)")
                        } else {
                            sessionBox.value.alertMessage = "13.56 MHz Payload Written Successfully."
                            sessionBox.value.invalidate()
                            Task { @MainActor [weak self] in
                                self?.statusText = "Wrote \(self?.selectedProfile.rawValue ?? "NDEF") to 13.56 MHz tag."
                            }
                        }
                    }
                }
            }
        }
    }
}
#endif
