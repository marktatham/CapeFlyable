import Foundation

/// Starter list of Western Cape sites.
///
/// IMPORTANT: coordinates, launch elevations, directions and wind limits are
/// APPROXIMATE starting values, not verified site guides. Check every one
/// against the SAHPA site guide, the local club and your own experience, then
/// edit them in the app (Sites tab > tap a site).
enum DefaultSites {
    static let cape: [Site] = [
        Site(name: "Signal Hill", kind: .ridge,
             latitude: -33.918, longitude: 18.403, launchElevationM: 350, distanceKm: 8,
             rules: SiteRules(acceptedDirections: [.W, .NW], minWindKmh: 8, maxWindKmh: 22, maxGustKmh: 28,
                              startHour: 11, endHour: 19, minFlyableHours: 3, requiredConsecutiveDays: 1)),
        Site(name: "Lion's Head", kind: .ridge,
             latitude: -33.935, longitude: 18.389, launchElevationM: 450, distanceKm: 9,
             rules: SiteRules(acceptedDirections: [.W, .NW], minWindKmh: 8, maxWindKmh: 20, maxGustKmh: 26,
                              startHour: 11, endHour: 19, minFlyableHours: 3, requiredConsecutiveDays: 1)),
        Site(name: "Table Mountain", kind: .ridge,
             latitude: -33.958, longitude: 18.403, launchElevationM: 1060, distanceKm: 6,
             rules: SiteRules(acceptedDirections: [.NW, .W], minWindKmh: 10, maxWindKmh: 20, maxGustKmh: 25,
                              requiredConsecutiveDays: 1),
             includeInNightlyCheck: false),
        Site(name: "Sir Lowry's Pass", kind: .ridge,
             latitude: -34.150, longitude: 18.930, launchElevationM: 420, distanceKm: 50,
             rules: SiteRules(acceptedDirections: [.S, .SW], minWindKmh: 12, maxWindKmh: 25, maxGustKmh: 30,
                              requiredConsecutiveDays: 1)),
        Site(name: "Hermanus · Rotary Way", kind: .ridge,
             latitude: -34.405, longitude: 19.265, launchElevationM: 300, distanceKm: 120,
             rules: SiteRules(acceptedDirections: [.S, .SE], minWindKmh: 12, maxWindKmh: 24, maxGustKmh: 28,
                              requiredConsecutiveDays: 1)),
        Site(name: "Porterville · Dasklip", kind: .thermal,
             latitude: -32.960, longitude: 19.050, launchElevationM: 760, distanceKm: 150,
             rules: SiteRules(acceptedDirections: [.SW, .W, .NW], minWindKmh: 5, maxWindKmh: 20, maxGustKmh: 25,
                              startHour: 10, endHour: 17, minFlyableHours: 4, requiredConsecutiveDays: 2)),
        Site(name: "Gydo Pass · Ceres", kind: .thermal,
             latitude: -33.220, longitude: 19.330, launchElevationM: 1000, distanceKm: 160,
             rules: SiteRules(acceptedDirections: [.NW, .W], minWindKmh: 5, maxWindKmh: 18, maxGustKmh: 25,
                              startHour: 10, endHour: 17, minFlyableHours: 4, requiredConsecutiveDays: 2)),
        Site(name: "Wilderness", kind: .coastal,
             latitude: -33.990, longitude: 22.590, launchElevationM: 200, distanceKm: 430,
             rules: SiteRules(acceptedDirections: [.S, .SW], minWindKmh: 12, maxWindKmh: 24, maxGustKmh: 28,
                              startHour: 10, endHour: 18, minFlyableHours: 4, requiredConsecutiveDays: 3))
    ]
}
