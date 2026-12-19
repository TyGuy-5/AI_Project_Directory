#if NFC_ENABLED
import Foundation
import SwiftUI

@MainActor
final class NFCRFIDInstrument: InstrumentPlugin {
    let nfcRfid: NFCRFIDManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.nfcRfid",
        title: "NFC & 13.56 MHz RFID Lab",
        subtitle: "ISO 14443/15693/MIFARE/FeliCa/NDEF & APDU",
        symbol: "wave.3.right.circle",
        accentHex: 0x1F3B85,
        category: .wirelessNetwork,
        tags: [.wireless, .hardware],
        resources: [.nfc],
        permissions: [.nfc],
        requirements: [.nfc],
        isPassiveSafe: false,
        infoOverview: "13.56 MHz HF NFC/RFID reader and writer using CoreNFC plus custom APDU payload builder.",
        hardwareSource: "CoreNFC NFCTagReaderSession | NFCNDEFReaderSession",
        usageTips: "Disable NFC_ENABLED in build settings for free Personal Team builds."
    )

    init(nfcRfid: NFCRFIDManager) { self.nfcRfid = nfcRfid }
    var isRunning: Bool { nfcRfid.isSessionActive }
    func pause() { nfcRfid.stop() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        nfcRfid.sharedContext = context
        return AnyView(NFCRFIDView(nfcRfid: nfcRfid, compact: compact))
    }
}
#endif
