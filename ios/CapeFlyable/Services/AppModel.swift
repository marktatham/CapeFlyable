import Foundation
import Observation

/// App-wide state: the user's sites, alert settings and the latest forecasts.
@Observable
@MainActor
final class AppModel {
    var sites: [Site] { didSet { save() } }
    var alertSettings: AlertSettings { didSet { save() } }
    private(set) var forecasts: [UUID: SiteForecast] = [:]
    private(set) var isLoading = false
    private(set) var lastError: String?
    private(set) var lastUpdated: Date?

    private let service = ForecastService()
    private let engine = FlyabilityEngine()

    init() {
        let stored = Persistence.load()
        sites = stored?.sites ?? DefaultSites.cape
        alertSettings = stored?.alerts ?? AlertSettings()
    }

    // MARK: Forecast

    func refresh() async {
        isLoading = true
        lastError = nil
        defer { isLoading = false }
        let results = await Self.fetchAll(sites: sites, service: service, engine: engine)
        var map: [UUID: SiteForecast] = [:]
        for result in results {
            switch result {
            case .success(let f): map[f.site.id] = f
            case .failure(let e): lastError = e.localizedDescription
            }
        }
        forecasts = map
        lastUpdated = .now
    }

    /// Fetches every site in parallel. Static and nonisolated so the
    /// background task can call it without the UI.
    nonisolated static func fetchAll(sites: [Site], service: ForecastService,
                                     engine: FlyabilityEngine) async -> [Result<SiteForecast, Error>] {
        await withTaskGroup(of: Result<SiteForecast, Error>.self) { group in
            for site in sites {
                group.addTask {
                    do {
                        let raw = try await service.fetch(for: site)
                        return .success(engine.forecast(for: site, raw: raw))
                    } catch {
                        return .failure(error)
                    }
                }
            }
            var out: [Result<SiteForecast, Error>] = []
            for await r in group { out.append(r) }
            return out
        }
    }

    /// Sites in display order: trips first, then flyable, marginal, no.
    var rankedForecasts: [SiteForecast] {
        sites.compactMap { forecasts[$0.id] }.sorted { rank($0.status) < rank($1.status) }
    }

    private func rank(_ s: SiteStatus) -> Int {
        switch s {
        case .tripOn: 0
        case .flyable: 1
        case .building: 2
        case .marginal: 3
        case .notFlyable: 4
        }
    }

    // MARK: Editing

    func upsert(_ site: Site) {
        if let i = sites.firstIndex(where: { $0.id == site.id }) { sites[i] = site } else { sites.append(site) }
    }

    func delete(at offsets: IndexSet) {
        sites.remove(atOffsets: offsets)
    }

    private func save() {
        Persistence.save(.init(sites: sites, alerts: alertSettings))
    }
}

// MARK: - Alert settings

enum AlertMode: String, Codable, CaseIterable, Identifiable {
    case tripsAndTomorrow = "Trips and tomorrow locally"
    case tripsOnly = "Trips only"
    case anyFlyableDay = "Any flyable day"
    var id: String { rawValue }

    var help: String {
        switch self {
        case .tripsAndTomorrow: "Distant sites with a full window, plus 1-day sites flyable tomorrow"
        case .tripsOnly: "Only sites that meet their consecutive-day rule"
        case .anyFlyableDay: "Every site, every day that passes its rules"
        }
    }
}

struct AlertSettings: Codable, Hashable {
    var enabled = true
    var hour = 20
    var minute = 0
    var lookAheadDays = 5
    var mode: AlertMode = .tripsAndTomorrow
    var notifyOnQuietNights = false
}

// MARK: - Persistence

/// Stores settings as JSON in Application Support. Small and dependency-free;
/// swap for SwiftData or iCloud later if you want sync between devices.
enum Persistence {
    struct Snapshot: Codable {
        var sites: [Site]
        var alerts: AlertSettings
    }

    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("capeflyable.json")
    }

    static func load() -> Snapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    static func save(_ snapshot: Snapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
