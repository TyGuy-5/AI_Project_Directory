import Foundation
import Combine
import AVFoundation
import Darwin

struct RadioStationItem: Identifiable, Sendable {
    let id: String
    let name: String
    let streamURL: String
    let tags: String
    let codec: String
    let bitrate: Int
    let state: String
    let distanceKm: Double?
}

@MainActor
final class RadioStationManager: ObservableObject {
    @Published var isScanning: Bool = false
    @Published var statusText: String = "Tap Scan to find local broadcast streams"
    @Published var stations: [RadioStationItem] = []
    @Published var playingStationID: String? = nil

    private var player: AVPlayer?
    private var scanTask: Task<Void, Never>? = nil
    weak var sharedContext: SharedSensorContext?

    private struct RawStationDTO: Decodable {
        let stationuuid: String?
        let name: String?
        let url_resolved: String?
        let url: String?
        let tags: String?
        let codec: String?
        let bitrate: Int?
        let state: String?
        let geo_lat: Double?
        let geo_long: Double?
    }

    func scanNearbyStations(lat: Double?, lon: Double?, countryCode: String?, state: String?) {
        scanTask?.cancel()
        isScanning = true
        let cc = (countryCode ?? Locale.current.region?.identifier ?? "US").uppercased()
        statusText = state.map { "Scanning stations near \($0), \(cc)..." } ?? "Scanning \(cc) broadcast stations..."

        scanTask = Task { [weak self] in
            guard let self else { return }
            let mirrors = [
                "https://de1.api.radio-browser.info",
                "https://nl1.api.radio-browser.info",
                "https://at1.api.radio-browser.info"
            ]

            var fetched: [RawStationDTO] = []
            for host in mirrors {
                if Task.isCancelled { return }
                var comps = URLComponents(string: "\(host)/json/stations/search")
                var items: [URLQueryItem] = [
                    URLQueryItem(name: "countrycode", value: cc),
                    URLQueryItem(name: "hidebroken", value: "true"),
                    URLQueryItem(name: "order", value: "clickcount"),
                    URLQueryItem(name: "reverse", value: "true"),
                    URLQueryItem(name: "limit", value: "40")
                ]
                if let state, !state.isEmpty {
                    items.append(URLQueryItem(name: "state", value: state))
                }
                comps?.queryItems = items
                guard let url = comps?.url else { continue }

                var req = URLRequest(url: url)
                req.setValue("iPhoneSensorHub/3.0", forHTTPHeaderField: "User-Agent")
                req.timeoutInterval = 8.0

                if let (data, _) = try? await URLSession.shared.data(for: req),
                   let decoded = try? JSONDecoder().decode([RawStationDTO].self, from: data),
                   !decoded.isEmpty {
                    fetched = decoded
                    break
                }
            }

            if fetched.isEmpty {
                for host in mirrors {
                    if Task.isCancelled { return }
                    guard let url = URL(string: "\(host)/json/stations/search?countrycode=\(cc)&hidebroken=true&order=clickcount&reverse=true&limit=35") else { continue }
                    var req = URLRequest(url: url)
                    req.setValue("iPhoneSensorHub/3.0", forHTTPHeaderField: "User-Agent")
                    req.timeoutInterval = 8.0
                    if let (data, _) = try? await URLSession.shared.data(for: req),
                       let decoded = try? JSONDecoder().decode([RawStationDTO].self, from: data),
                       !decoded.isEmpty {
                        fetched = decoded
                        break
                    }
                }
            }

            guard !Task.isCancelled else { return }

            let mapped: [RadioStationItem] = fetched.compactMap { dto in
                guard let stream = dto.url_resolved ?? dto.url, !stream.isEmpty else { return nil }
                let cleanName = (dto.name ?? "Unknown Station").trimmingCharacters(in: .whitespacesAndNewlines)
                let dist: Double?
                if let lat, let lon, let sLat = dto.geo_lat, let sLon = dto.geo_long {
                    dist = Self.haversineKm(lat1: lat, lon1: lon, lat2: sLat, lon2: sLon)
                } else {
                    dist = nil
                }
                return RadioStationItem(
                    id: dto.stationuuid ?? stream,
                    name: cleanName.isEmpty ? "Live Broadcast" : cleanName,
                    streamURL: stream,
                    tags: dto.tags ?? "",
                    codec: dto.codec ?? "MP3",
                    bitrate: dto.bitrate ?? 0,
                    state: dto.state ?? cc,
                    distanceKm: dist
                )
            }

            let sorted = mapped.sorted { a, b in
                switch (a.distanceKm, b.distanceKm) {
                case let (da?, db?): return da < db
                case (_?, nil):      return true
                case (nil, _?):      return false
                default:             return a.bitrate > b.bitrate
                }
            }

            self.stations = sorted
            self.isScanning = false
            self.statusText = sorted.isEmpty
                ? "No stations reached (check internet connection)"
                : "Found \(sorted.count) local broadcast streams (IP)"
        }
    }

    func togglePlay(_ station: RadioStationItem) {
        if playingStationID == station.id {
            stopPlayback()
            return
        }
        guard let url = URL(string: station.streamURL) else { return }
        sharedContext?.acquireResources([.audioPlayback], ownerID: "instrument.internetRadio", label: "IP Radio") { [weak self] in
            self?.stopPlayback()
        }
        try? SharedAudioSessionHelper.configure(category: .playback, mode: .default)

        player?.pause()
        let newPlayer = AVPlayer(playerItem: AVPlayerItem(url: url))
        newPlayer.play()
        player = newPlayer
        playingStationID = station.id
    }

    func stopPlayback() {
        player?.pause()
        player = nil
        playingStationID = nil
        sharedContext?.releaseResources(ownerID: "instrument.internetRadio")
    }

    func stopAll() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
        stopPlayback()
    }

    nonisolated private static func haversineKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let r = 6371.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a1 = Darwin.sin(dLat / 2.0)
        let a2 = Darwin.sin(dLon / 2.0)
        let a = (a1 * a1) + Darwin.cos(lat1 * .pi / 180.0) * Darwin.cos(lat2 * .pi / 180.0) * (a2 * a2)
        let c = 2.0 * Darwin.atan2(Darwin.sqrt(a), Darwin.sqrt(Swift.max(0.0, 1.0 - a)))
        return r * c
    }
}
