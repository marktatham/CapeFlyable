import Foundation

/// Turns raw hourly forecasts into hour, day and trip verdicts using the
/// site's rules. Pure logic, no networking, so it is easy to unit test.
struct FlyabilityEngine {
    /// How far outside a limit still counts as "marginal" instead of "no".
    var windToleranceKmh: Double = 3
    var gustToleranceKmh: Double = 5
    /// Degrees either side of an accepted direction's centre that pass.
    /// 22.5 means each 8-point direction covers its whole 45° sector.
    var directionHalfWidth: Double = 22.5
    var calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Africa/Johannesburg")!
        return cal
    }()

    // MARK: Hours

    func assess(hour: HourForecast, rules: SiteRules) -> HourAssessment {
        var hard: [String] = []   // fails outright
        var soft: [String] = []   // near a limit

        // Wind strength
        let wind = Int(hour.windKmh.rounded())
        let gust = Int(hour.gustKmh.rounded())
        if hour.windKmh < rules.minWindKmh {
            if rules.minWindKmh - hour.windKmh <= windToleranceKmh {
                soft.append("Light, \(wind) km/h")
            } else {
                hard.append("Too light, \(wind) km/h")
            }
        } else if hour.windKmh > rules.maxWindKmh {
            if hour.windKmh - rules.maxWindKmh <= windToleranceKmh {
                soft.append("Strong, \(wind) km/h")
            } else {
                hard.append("Too strong, \(wind) km/h")
            }
        }

        // Gusts
        if hour.gustKmh > rules.maxGustKmh {
            if hour.gustKmh - rules.maxGustKmh <= gustToleranceKmh {
                soft.append("Gusty, \(gust) km/h")
            } else {
                hard.append("Gusts \(gust) km/h")
            }
        }

        // Direction
        let closest = rules.acceptedDirections
            .map { Compass.angularDistance($0.degrees, hour.directionDeg) }
            .min() ?? 180
        if closest > directionHalfWidth {
            let label = Compass.label16(for: hour.directionDeg)
            if closest <= directionHalfWidth + 22.5 {
                soft.append("Cross, \(label)")
            } else {
                hard.append("Wrong direction, \(label)")
            }
        }

        // Rain
        if hour.rainProbability > rules.maxRainPercent {
            hard.append("Rain \(Int(hour.rainProbability))%")
        }

        let verdict: Verdict = !hard.isEmpty ? .no : (!soft.isEmpty ? .marginal : .flyable)
        return HourAssessment(hour: hour, verdict: verdict, reasons: hard + soft)
    }

    // MARK: Days

    func assessDays(hours: [HourForecast], rules: SiteRules, gridElevationM: Double) -> [DayAssessment] {
        let grouped = Dictionary(grouping: hours) { calendar.startOfDay(for: $0.time) }
        return grouped.keys.sorted().map { day in
            let inWindow = grouped[day]!
                .filter {
                    let h = calendar.component(.hour, from: $0.time)
                    return h >= rules.startHour && h < rules.endHour
                }
                .sorted { $0.time < $1.time }
            let assessed = inWindow.map { assess(hour: $0, rules: rules) }
            let flyable = assessed.filter { $0.verdict == .flyable }.count
            let usable = assessed.filter { $0.verdict != .no }.count

            let verdict: Verdict
            if flyable >= rules.minFlyableHours { verdict = .flyable }
            else if usable >= rules.minFlyableHours { verdict = .marginal }
            else { verdict = .no }

            return DayAssessment(
                date: day,
                verdict: verdict,
                hours: assessed,
                flyableHours: flyable,
                bestWindow: longestRun(of: assessed),
                peakCloudbaseM: inWindow.map { $0.cloudbaseM(gridElevationM: gridElevationM) }.max(),
                maxCape: inWindow.map(\.cape).max() ?? 0
            )
        }
    }

    /// Longest stretch of consecutive flyable hours, as a time range.
    private func longestRun(of hours: [HourAssessment]) -> ClosedRange<Date>? {
        var best: (Date, Date)? = nil
        var bestLen = 0
        var start: Date? = nil
        var len = 0
        for h in hours {
            if h.verdict == .flyable {
                if start == nil { start = h.hour.time }
                len += 1
                if len > bestLen, let s = start {
                    bestLen = len
                    best = (s, h.hour.time.addingTimeInterval(3600))
                }
            } else {
                start = nil
                len = 0
            }
        }
        return best.map { $0.0...$0.1 }
    }

    // MARK: Trips

    /// All runs of consecutive flyable days at least `required` long.
    func tripWindows(days: [DayAssessment], required: Int) -> [TripWindow] {
        var windows: [TripWindow] = []
        var run: [DayAssessment] = []
        func close() {
            if run.count >= required, let first = run.first, let last = run.last {
                windows.append(TripWindow(start: first.date, end: last.date, days: run.count))
            }
            run = []
        }
        for d in days {
            if d.verdict == .flyable { run.append(d) } else { close() }
        }
        close()
        return windows
    }

    func status(days: [DayAssessment], rules: SiteRules) -> SiteStatus {
        let required = max(1, rules.requiredConsecutiveDays)
        if required == 1 {
            if let first = days.first(where: { $0.verdict == .flyable }) { return .flyable(first.date) }
            return days.contains { $0.verdict == .marginal } ? .marginal : .notFlyable
        }
        if let trip = tripWindows(days: days, required: required).first { return .tripOn(trip) }

        // Longest run of flyable days, to show "building 2 of 3".
        var longest = 0, current = 0
        for d in days {
            current = d.verdict == .flyable ? current + 1 : 0
            longest = max(longest, current)
        }
        if longest > 0 { return .building(have: longest, need: required) }
        return days.contains { $0.verdict == .marginal } ? .marginal : .notFlyable
    }

    func forecast(for site: Site, raw: ForecastService.RawForecast, now: Date = .now) -> SiteForecast {
        let today = calendar.startOfDay(for: now)
        let days = assessDays(hours: raw.hours, rules: site.rules, gridElevationM: raw.gridElevationM)
            .filter { $0.date >= today }
        return SiteForecast(site: site, days: days, status: status(days: days, rules: site.rules),
                            gridElevationM: raw.gridElevationM, fetchedAt: now)
    }
}
