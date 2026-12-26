import Foundation
import CoreNFC

enum NFCTarget: Equatable {
    case tool(UUID)
    case folder(UUID)
    case rawCode(String)

    var url: URL? {
        switch self {
        case .tool(let id):
            return URL(string: "toolvault://tool/\(id.uuidString)")
        case .folder(let id):
            return URL(string: "toolvault://folder/\(id.uuidString)")
        case .rawCode:
            return nil
        }
    }

    static func parse(from url: URL) -> NFCTarget {
        if url.scheme == "toolvault",
           let idString = url.pathComponents.dropFirst().first,
           let uuid = UUID(uuidString: idString) {
            if url.host == "tool" { return .tool(uuid) }
            if url.host == "folder" { return .folder(uuid) }
        }
        return .rawCode(url.absoluteString)
    }
}

final class NFCManager: NSObject, NFCNDEFReaderSessionDelegate {
    static var isSupported: Bool {
        NFCNDEFReaderSession.readingAvailable
    }

    private enum Mode {
        case read(onResult: (Result<NFCTarget, Error>) -> Void)
        case write(target: NFCTarget, onResult: (Result<Void, Error>) -> Void)
    }

    private var session: NFCNDEFReaderSession?
    private var mode: Mode?

    // MARK: - Public API

    func startReading(
        prompt: String = "Hold the top of your iPhone near a tool or bin NFC tag.",
        completion: @escaping (Result<NFCTarget, Error>) -> Void
    ) {
        guard Self.isSupported else {
            completion(.failure(NFCVaultError.unsupportedDevice))
            return
        }
        mode = .read(onResult: completion)
        beginSession(alertMessage: prompt)
    }

    func startWriting(
        target: NFCTarget,
        prompt: String = "Hold your iPhone near a writable NFC sticker.",
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        guard Self.isSupported else {
            completion(.failure(NFCVaultError.unsupportedDevice))
            return
        }
        mode = .write(target: target, onResult: completion)
        beginSession(alertMessage: prompt)
    }

    private func beginSession(alertMessage: String) {
        // invalidateAfterFirstRead must be false when using readerSession(_:didDetect tags:)
        let readerSession = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: false)
        readerSession.alertMessage = alertMessage
        self.session = readerSession
        readerSession.begin()
    }

    // MARK: - NFCNDEFReaderSessionDelegate

    func readerSessionDidBecomeActive(_ session: NFCNDEFReaderSession) {}

    // Required by protocol; didDetect tags: below takes precedence for read/write sessions.
    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {}

    func readerSession(_ session: NFCNDEFReaderSession, didDetect tags: [NFCNDEFTag]) {
        if tags.count > 1 {
            session.alertMessage = "Multiple tags detected. Hold near one sticker at a time."
            DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(500)) {
                session.restartPolling()
            }
            return
        }

        guard let tag = tags.first else { return }

        session.connect(to: tag) { [weak self] error in
            guard let self else { return }
            if let error {
                session.invalidate(errorMessage: "Connection failed: \(error.localizedDescription)")
                self.finishWithError(error)
                return
            }

            tag.queryNDEFStatus { status, capacity, statusError in
                if let statusError {
                    session.invalidate(errorMessage: "Unable to read tag status.")
                    self.finishWithError(statusError)
                    return
                }

                switch self.mode {
                case .read:
                    self.performRead(tag: tag, status: status, session: session)
                case .write(let target, _):
                    self.performWrite(tag: tag, target: target, status: status, capacity: capacity, session: session)
                case .none:
                    session.invalidate()
                }
            }
        }
    }

    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        defer {
            self.session = nil
            self.mode = nil
        }

        if let nfcError = error as? NFCReaderError,
           nfcError.code == .readerSessionInvalidationErrorUserCanceled ||
           nfcError.code == .readerSessionInvalidationErrorFirstNDEFTagRead {
            return
        }

        finishWithError(error)
    }

    // MARK: - Read & Write Helpers

    private func performRead(tag: NFCNDEFTag, status: NFCNDEFStatus, session: NFCNDEFReaderSession) {
        guard status != .notSupported else {
            session.invalidate(errorMessage: "This tag is not NDEF-compatible.")
            finishWithError(NFCVaultError.notNDEFCompliant)
            return
        }

        tag.readNDEF { [weak self] message, error in
            guard let self else { return }
            if let error {
                session.invalidate(errorMessage: "Could not read tag.")
                self.finishWithError(error)
                return
            }

            guard let record = message?.records.first else {
                session.invalidate(errorMessage: "This NFC tag is empty.")
                self.finishWithError(NFCVaultError.emptyTag)
                return
            }

            let parsed: NFCTarget
            if let uri = record.wellKnownTypeURIPayload() {
                parsed = NFCTarget.parse(from: uri)
            } else if let text = record.wellKnownTypeTextPayload().0, !text.isEmpty {
                parsed = .rawCode(text)
            } else if let raw = String(data: record.payload, encoding: .utf8), !raw.isEmpty {
                parsed = .rawCode(raw)
            } else {
                session.invalidate(errorMessage: "Unsupported tag format.")
                self.finishWithError(NFCVaultError.unsupportedPayload)
                return
            }

            session.alertMessage = "Tag scanned!"
            session.invalidate()

            if case .read(let callback) = self.mode {
                self.mode = nil
                DispatchQueue.main.async { callback(.success(parsed)) }
            }
        }
    }

    private func performWrite(
        tag: NFCNDEFTag,
        target: NFCTarget,
        status: NFCNDEFStatus,
        capacity: Int,
        session: NFCNDEFReaderSession
    ) {
        guard status == .readWrite else {
            let msg = status == .readOnly ? "This NFC tag is locked (read-only)." : "This tag is not NDEF-writable."
            session.invalidate(errorMessage: msg)
            finishWithError(NFCVaultError.notWritable)
            return
        }

        guard let url = target.url,
              let payload = NFCNDEFPayload.wellKnownTypeURIPayload(url: url) else {
            session.invalidate(errorMessage: "Failed to build NFC payload.")
            finishWithError(NFCVaultError.unsupportedPayload)
            return
        }

        let message = NFCNDEFMessage(records: [payload])
        guard message.length <= capacity else {
            session.invalidate(errorMessage: "Tag capacity (\(capacity) bytes) is too small.")
            finishWithError(NFCVaultError.capacityTooSmall)
            return
        }

        tag.writeNDEF(message) { [weak self] error in
            guard let self else { return }
            if let error {
                session.invalidate(errorMessage: "Write failed: \(error.localizedDescription)")
                self.finishWithError(error)
                return
            }

            session.alertMessage = "NFC tag linked!"
            session.invalidate()

            if case .write(_, let callback) = self.mode {
                self.mode = nil
                DispatchQueue.main.async { callback(.success(())) }
            }
        }
    }

    private func finishWithError(_ error: Error) {
        guard let currentMode = mode else { return }
        mode = nil
        DispatchQueue.main.async {
            switch currentMode {
            case .read(let callback): callback(.failure(error))
            case .write(_, let callback): callback(.failure(error))
            }
        }
    }
}

enum NFCVaultError: LocalizedError {
    case unsupportedDevice
    case notNDEFCompliant
    case notWritable
    case emptyTag
    case unsupportedPayload
    case capacityTooSmall

    var errorDescription: String? {
        switch self {
        case .unsupportedDevice: return "This device does not support NFC tag reading."
        case .notNDEFCompliant: return "This tag is not formatted for NDEF."
        case .notWritable: return "This NFC tag is read-only or incompatible."
        case .emptyTag: return "This NFC sticker is blank. Write a tool or folder to it first."
        case .unsupportedPayload: return "Unrecognized data on this NFC tag."
        case .capacityTooSmall: return "This NFC sticker does not have enough storage."
        }
    }
}
