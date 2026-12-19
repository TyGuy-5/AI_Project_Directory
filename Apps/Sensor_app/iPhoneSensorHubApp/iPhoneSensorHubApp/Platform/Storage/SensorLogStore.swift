import Foundation
import Combine
import Darwin

// MARK: - 10. Black-Box Telemetry Recorder (CSV & JSON Export)

struct TelemetrySample: Codable {
    let timestampISO: String
    let offsetMs: Double
    let batteryPct: Int
    let netWatts: Double?
    let lat: Double?
    let lon: Double?
    let altM: Double?
    let speedMps: Double?
    let headingDeg: Double?
    let totalG: Double
    let vibG: Double
    let magUT: Double
    let pressureHPa: Double?
    let lidarCenterM: Float?
    let mainLux: Double?
    let estSPL: Float
    let cpuPct: Double
    let netDownKBps: Double
    let liveHz: Int
}

@MainActor
final class TelemetryRecorderManager: ObservableObject {
    @Published var isRecording: Bool = false
    @Published var samples: [TelemetrySample] = []
    @Published var csvFileURL: URL? = nil
    @Published var jsonFileURL: URL? = nil

    private var timer: Timer?
    private let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    func startRecording(captureClosure: @escaping @MainActor () -> TelemetrySample) {
        samples.removeAll()
        csvFileURL = nil
        jsonFileURL = nil
        isRecording = true

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isRecording else { return }
                self.samples.append(captureClosure())
            }
        }
    }

    func stopRecording() {
        isRecording = false
        timer?.invalidate()
        timer = nil
        generateExportFiles()
    }

    private func generateExportFiles() {
        guard !samples.isEmpty else { return }
        let stamp = Int(Date().timeIntervalSince1970)
        let dir = LocalLogLibraryManager.logsDirectoryURL()

        var csv = "timestamp,offset_ms,battery_pct,net_watts,lat,lon,alt_m,speed_mps,heading_deg,total_g,vib_g,mag_ut,pressure_hpa,lidar_m,main_lux,est_spl,cpu_pct,net_down_kbps,live_hz\n"
        for sample in samples {
            csv += csvRow(for: sample) + "\n"
        }
        let csvURL = dir.appendingPathComponent("sensor_hub_\(stamp).csv")
        if (try? csv.write(to: csvURL, atomically: true, encoding: .utf8)) != nil {
            csvFileURL = csvURL
        }

        let jsonURL = dir.appendingPathComponent("sensor_hub_\(stamp).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let jsonData = try? encoder.encode(samples),
           (try? jsonData.write(to: jsonURL)) != nil {
            jsonFileURL = jsonURL
        }
    }

    private func csvRow(for s: TelemetrySample) -> String {
        var cols: [String] = []
        cols.reserveCapacity(19)
        cols.append(s.timestampISO)
        cols.append(String(format: "%.2f", s.offsetMs))
        cols.append("\(s.batteryPct)")
        cols.append(s.netWatts.map { String(format: "%.2f", $0) } ?? "")
        cols.append(s.lat.map { String(format: "%.6f", $0) } ?? "")
        cols.append(s.lon.map { String(format: "%.6f", $0) } ?? "")
        cols.append(s.altM.map { String(format: "%.2f", $0) } ?? "")
        cols.append(s.speedMps.map { String(format: "%.2f", $0) } ?? "")
        cols.append(s.headingDeg.map { String(format: "%.1f", $0) } ?? "")
        cols.append(String(format: "%.4f", s.totalG))
        cols.append(String(format: "%.4f", s.vibG))
        cols.append(String(format: "%.2f", s.magUT))
        cols.append(s.pressureHPa.map { String(format: "%.2f", $0) } ?? "")
        cols.append(s.lidarCenterM.map { String(format: "%.3f", $0) } ?? "")
        cols.append(s.mainLux.map { String(format: "%.1f", $0) } ?? "")
        cols.append(String(format: "%.1f", s.estSPL))
        cols.append(String(format: "%.1f", s.cpuPct))
        cols.append(String(format: "%.1f", s.netDownKBps))
        cols.append("\(s.liveHz)")
        return cols.joined(separator: ",")
    }

    func isoTimestamp(for date: Date) -> String {
        isoFormatter.string(from: date)
    }
}

// MARK: - 10C. Persistent Local CSV/JSON Log Library & Universal Parser

struct LocalLogFileItem: Identifiable, Hashable {
    let id: URL
    let url: URL
    let name: String
    let ext: String
    let modifiedAt: Date
    let byteSize: Int64
}

struct ParsedDataset {
    let fileName: String
    let fileURL: URL
    let timeLabels: [String]
    let numericColumns: [String]
    let columnValues: [String: [Double]]
    let rowCount: Int
}

@MainActor
final class LocalLogLibraryManager: ObservableObject {
    static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    @Published var files: [LocalLogFileItem] = []

    nonisolated static func logsDirectoryURL() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("SensorLogs", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    init() {
        refreshFiles()
    }

    func refreshFiles() {
        let dir = Self.logsDirectoryURL()
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            files = []
            return
        }

        let mapped: [LocalLogFileItem] = urls.compactMap { url in
            let ext = url.pathExtension.lowercased()
            guard ext == "csv" || ext == "json" || ext == "gpx" || ext == "kml" else { return nil }
            let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            return LocalLogFileItem(
                id: url,
                url: url,
                name: url.lastPathComponent,
                ext: ext.uppercased(),
                modifiedAt: vals?.contentModificationDate ?? Date(),
                byteSize: Int64(vals?.fileSize ?? 0)
            )
        }
        files = mapped.sorted { $0.modifiedAt > $1.modifiedAt }
    }

    func deleteFile(_ item: LocalLogFileItem) {
        try? FileManager.default.removeItem(at: item.url)
        refreshFiles()
    }

    func importExternalFile(from sourceURL: URL) -> LocalLogFileItem? {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let dir = Self.logsDirectoryURL()
        let dest = dir.appendingPathComponent(sourceURL.lastPathComponent)
        if FileManager.default.fileExists(atPath: dest.path) {
            try? FileManager.default.removeItem(at: dest)
        }
        do {
            try FileManager.default.copyItem(at: sourceURL, to: dest)
            refreshFiles()
            return files.first(where: { $0.url == dest })
        } catch {
            return nil
        }
    }

    func parseFile(at url: URL) -> ParsedDataset? {
        let ext = url.pathExtension.lowercased()
        if ext == "csv" { return parseCSV(url: url) }
        if ext == "json" { return parseJSON(url: url) }
        if ext == "gpx" || ext == "kml" { return parseTrackSummary(url: url) }
        return nil
    }

    private func splitCSVLine(_ line: String) -> [String] {
        var result: [String] = []
        var field = ""
        var inQuotes = false
        for ch in line {
            if ch == "\"" {
                inQuotes.toggle()
            } else if ch == "," && !inQuotes {
                result.append(field.trimmingCharacters(in: .whitespacesAndNewlines))
                field = ""
            } else {
                field.append(ch)
            }
        }
        result.append(field.trimmingCharacters(in: .whitespacesAndNewlines))
        return result
    }

    private func parseTrackSummary(url: URL) -> ParsedDataset? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let ext = url.pathExtension.lowercased()
        var lats: [Double] = []
        var lons: [Double] = []
        var labels: [String] = []
        if ext == "gpx" {
            let parts = text.components(separatedBy: "<trkpt ")
            for part in parts.dropFirst() {
                if let lat = extractAttr("lat", in: part), let lon = extractAttr("lon", in: part) {
                    lats.append(lat); lons.append(lon); labels.append("Pt \(lats.count)")
                }
            }
        } else {
            let coordChunks = text.components(separatedBy: "<coordinates>")
            for chunk in coordChunks.dropFirst() {
                let body = chunk.components(separatedBy: "</coordinates>").first ?? ""
                for tok in body.split(whereSeparator: { $0.isWhitespace || $0.isNewline }) {
                    let nums = tok.split(separator: ",").compactMap { Double($0) }
                    if nums.count >= 2 {
                        lons.append(nums[0]); lats.append(nums[1]); labels.append("Pt \(lats.count)")
                    }
                }
            }
        }
        guard !lats.isEmpty else { return nil }
        return ParsedDataset(
            fileName: url.lastPathComponent,
            fileURL: url,
            timeLabels: labels,
            numericColumns: ["latitude", "longitude"],
            columnValues: ["latitude": lats, "longitude": lons],
            rowCount: lats.count
        )
    }

    private func extractAttr(_ name: String, in text: String) -> Double? {
        let key = "\(name)=\""
        guard let r = text.range(of: key) else { return nil }
        let rest = text[r.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return Double(rest[..<end])
    }

    private func parseCSV(url: URL) -> ParsedDataset? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let rawLines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard rawLines.count >= 2 else { return nil }

        let headers = splitCSVLine(rawLines[0])
        guard !headers.isEmpty else { return nil }

        var colStrings: [[String]] = Array(repeating: [], count: headers.count)
        let dataLines = rawLines.dropFirst()
        for line in dataLines {
            let parts = splitCSVLine(line)
            for i in 0..<headers.count {
                colStrings[i].append(i < parts.count ? parts[i] : "")
            }
        }

        let rowCount = dataLines.count
        var timeLabels: [String] = []
        let timeColIdx = headers.firstIndex {
            let l = $0.lowercased()
            return l.contains("time") || l.contains("elapsed") || l == "t"
        }

        if let tIdx = timeColIdx {
            timeLabels = colStrings[tIdx].enumerated().map { idx, val in
                if let sec = Double(val) { return String(format: "%.2fs", sec) }
                return val.isEmpty ? "#\(idx)" : val
            }
        } else {
            timeLabels = (0..<rowCount).map { "Row \($0 + 1)" }
        }

        var numericCols: [String] = []
        var colVals: [String: [Double]] = [:]

        for (i, header) in headers.enumerated() {
            if i == timeColIdx && header.lowercased().contains("timestamp") { continue }
            var nums: [Double] = []
            var validCount = 0
            for raw in colStrings[i] {
                if let d = Double(raw), d.isFinite {
                    nums.append(d)
                    validCount += 1
                } else {
                    nums.append(nums.last ?? 0.0)
                }
            }
            if validCount > 0 {
                numericCols.append(header)
                colVals[header] = nums
            }
        }

        guard !numericCols.isEmpty else { return nil }
        return ParsedDataset(
            fileName: url.lastPathComponent,
            fileURL: url,
            timeLabels: timeLabels,
            numericColumns: numericCols,
            columnValues: colVals,
            rowCount: rowCount
        )
    }

    private func parseJSON(url: URL) -> ParsedDataset? {
        guard let data = try? Data(contentsOf: url),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              !raw.isEmpty else { return nil }

        var allKeysSet = Set<String>()
        for obj in raw {
            for k in obj.keys { allKeysSet.insert(k) }
        }
        let sortedKeys = allKeysSet.sorted()
        let timeKey = sortedKeys.first {
            let l = $0.lowercased()
            return l.contains("time") || l.contains("elapsed") || l.contains("iso")
        }

        let timeLabels: [String] = raw.enumerated().map { idx, obj in
            if let tk = timeKey, let val = obj[tk] {
                if let d = val as? Double { return String(format: "%.2fs", d) }
                if let s = val as? String { return s }
            }
            return "Row \(idx + 1)"
        }

        var numericCols: [String] = []
        var colVals: [String: [Double]] = [:]

        for key in sortedKeys {
            var nums: [Double] = []
            var validCount = 0
            for obj in raw {
                if let num = obj[key] as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID(), num.doubleValue.isFinite {
                    nums.append(num.doubleValue)
                    validCount += 1
                } else {
                    nums.append(nums.last ?? 0.0)
                }
            }
            if validCount > 0 {
                numericCols.append(key)
                colVals[key] = nums
            }
        }

        guard !numericCols.isEmpty else { return nil }
        return ParsedDataset(
            fileName: url.lastPathComponent,
            fileURL: url,
            timeLabels: timeLabels,
            numericColumns: numericCols,
            columnValues: colVals,
            rowCount: raw.count
        )
    }
}
