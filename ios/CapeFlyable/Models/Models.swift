import Foundation

// MARK: - Compass

/// 8-point compass used for "wind from" directions.
enum Compass: String, Codable, CaseIterable, Identifiable, Hashable {
    case N, NE, E, SE, S, SW, W, NW
    var id: String { rawValue }

    /// Centre bearing in degrees (direction the wind blows FROM).
    var degrees: Double {
        switch self {
        case .N: 0
        case .NE: 45
        case .E: 90
        case .SE: 135
        case .S: 180
        case .SW: 225
        case .W: 270
        case .NW: 315
        }
    }

    /// Nearest 8-point direction for a bearing.
    static func nearest(to bearing: Double) -> Compass {
        let normalised = (bearing.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let index = Int((normalised / 45).rounded()) % 8
        return Compass.allCases[index]
    }

    /// 16-point label, nicer for display ("WNW").
    static func label16(for bearing: Double) -> String {
        let names = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE",
                     "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        let normalised = (bearing.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return names[Int((normalised / 22.5).rounded()) % 16]
    }

    /// Smallest angular difference between two bearings, 0...180.
    static func angularDistance(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return d > 180 ? 360 - d : d
    }
}

// MARK: - Site

enum SiteKind: String, Codable, CaseIterable, Identifiable {
    case ridge = "Ridge"
    case thermal = "Thermal / XC"
    case coastal = "Coastal"
    var id: String { rawValue }
}

/// Everything the user configures for one flying site.
struct SiteRules: Codable, Hashable {
    var acceptedDirections: Set<Compass>
    var minWindKmh: Double
    var maxWindKmh: Double
    var maxGustKmh: Double
    /// First and last hour (local, 24h) that are scored. endHour is exclusive.
    var startHour: Int = 10
    var endHour: Int = 17
    /// A day is flyable when at least this many hours pass.
    var minFlyableHours: Int = 4
    /// Hours with a higher precipitation probability fail.
    var maxRainPercent: Double = 20
    /// Consecutive flyable days needed before a distant site counts as a trip.
    var requiredConsecutiveDays: Int = 1
}

struct Site: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var kind: SiteKind
    var latitude: Double
    var longitude: Double
    var launchElevationM: Double
    var distanceKm: Double
    var rules: SiteRules
    var includeInNightlyCheck: Bool = true
    var notes: String = ""
}

// MARK: - Forecast

struct HourForecast: Identifiable, Hashable {
    var id: Date { time }
    let time: Date
    let windKmh: Double
    let gustKmh: Double
    let directionDeg: Double
    let rainProbability: Double
    let temperatureC: Double
    let dewPointC: Double
    let cloudCover: Double
    let cape: Double

    /// Rough cumulus base estimate (m AMSL): 125 m per °C of dew-point spread,
    /// added to the model grid elevation. Good enough for a go/no-go glance.
    func cloudbaseM(gridElevationM: Double) -> Double {
        max(0, (temperatureC - dewPointC) * 125) + gridElevationM
    }
}

enum Verdict: String, Codable, Hashable {
    case flyable, marginal, no

    var shortLabel: String {
        switch self {
        case .flyable: "F"
        case .marginal: "M"
        case .no: "N"
        }
    }
}

/// Why an hour passed or failed, used for the "why it's flyable" list.
struct HourAssessment: Identifiable, Hashable {
    var id: Date { hour.time }
    let hour: HourForecast
    let verdict: Verdict
    let reasons: [String]
}

struct DayAssessment: Identifiable, Hashable {
    var id: Date { date }
    let date: Date
    let verdict: Verdict
    let hours: [HourAssessment]
    let flyableHours: Int
    let bestWindow: ClosedRange<Date>?
    let peakCloudbaseM: Double?
    let maxCape: Double
}

struct TripWindow: Hashable {
    let start: Date
    let end: Date
    let days: Int
}

enum SiteStatus: Hashable {
    /// Single-day site that is flyable on the given day.
    case flyable(Date)
    /// Multi-day site with a full run of flyable days.
    case tripOn(TripWindow)
    /// Multi-day site one day short of its rule.
    case building(have: Int, need: Int)
    case marginal
    case notFlyable
}

struct SiteForecast: Identifiable {
    var id: UUID { site.id }
    let site: Site
    let days: [DayAssessment]
    let status: SiteStatus
    let gridElevationM: Double
    let fetchedAt: Date
}
