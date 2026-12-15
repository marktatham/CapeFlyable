import Foundation
import BackgroundTasks
import UserNotifications

/// The "8 pm agent": a background refresh task that fetches forecasts,
/// applies your rules and posts a local notification.
///
/// Reality check: iOS decides when background refresh actually runs. Asking
/// for 20:00 means "not before 20:00"; it usually runs within the hour if you
/// use the app regularly, but it can be late or skipped (Low Power Mode,
/// Background App Refresh off, app force-quit). For a guaranteed 20:00 alert,
/// move this logic to a small server job (see NEXT_STEPS.md).
enum NightlyCheck {
    static let taskID = "app.capeflyable.nightly"   // must match Info.plist

    // MARK: Registration and scheduling

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            handle(task)
        }
    }

    static func schedule(settings: AlertSettings) {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
        guard settings.enabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = nextRunDate(hour: settings.hour, minute: settings.minute)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("Could not schedule nightly check: \(error)")
        }
    }

    static func nextRunDate(hour: Int, minute: Int, from now: Date = .now) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Africa/Johannesburg")!
        let comps = DateComponents(hour: hour, minute: minute)
        return cal.nextDate(after: now, matching: comps, matchingPolicy: .nextTime) ?? now.addingTimeInterval(86_400)
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    // MARK: Running

    private static func handle(_ task: BGAppRefreshTask) {
        let snapshot = Persistence.load()
        let settings = snapshot?.alerts ?? AlertSettings()
        schedule(settings: settings)   // queue tomorrow's run first

        let work = Task {
            await run(sites: snapshot?.sites ?? DefaultSites.cape, settings: settings)
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = { work.cancel() }
    }

    /// Fetch, evaluate and notify. Also called by "Run check now" in Settings.
    static func run(sites: [Site], settings: AlertSettings) async {
        let included = sites.filter(\.includeInNightlyCheck)
        let engine = FlyabilityEngine()
        let results = await AppModel.fetchAll(sites: included, service: ForecastService(), engine: engine)
        let forecasts = results.compactMap { try? $0.get() }
        let message = compose(forecasts: forecasts, settings: settings, engine: engine)
        RunLog.append(.init(date: .now, summary: message?.body ?? "Nothing passed your rules", sent: message != nil))

        if let message {
            await post(title: message.title, body: message.body)
        } else if settings.notifyOnQuietNights {
            await post(title: "No flyable windows", body: "Nothing passes your rules in the next \(settings.lookAheadDays) days.")
        }
    }

    // MARK: Message

    struct Message { let title: String; let body: String }

    static func compose(forecasts: [SiteForecast], settings: AlertSettings,
                        engine: FlyabilityEngine, now: Date = .now) -> Message? {
        let cal = engine.calendar
        let horizon = cal.date(byAdding: .day, value: settings.lookAheadDays, to: cal.startOfDay(for: now))!
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!
        let fmt = DateFormatter()
        fmt.dateFormat = "EEE"
        fmt.timeZone = cal.timeZone

        var trips: [String] = []
        var local: [String] = []

        for f in forecasts {
            let days = f.days.filter { $0.date < horizon }
            let rules = f.site.rules
            if rules.requiredConsecutiveDays > 1 {
                if let w = engine.tripWindows(days: days, required: rules.requiredConsecutiveDays).first {
                    trips.append("\(f.site.name) \(fmt.string(from: w.start))–\(fmt.string(from: w.end))")
                }
            } else {
                switch settings.mode {
                case .tripsOnly:
                    break
                case .tripsAndTomorrow:
                    if days.first(where: { $0.date == tomorrow })?.verdict == .flyable {
                        local.append(f.site.name)
                    }
                case .anyFlyableDay:
                    let good = days.filter { $0.verdict == .flyable }.map { fmt.string(from: $0.date) }
                    if !good.isEmpty { local.append("\(f.site.name) (\(good.joined(separator: ", ")))") }
                }
            }
        }

        guard !trips.isEmpty || !local.isEmpty else { return nil }
        let title = trips.isEmpty
            ? "\(local.count) site\(local.count == 1 ? "" : "s") flyable"
            : "Trip on: \(trips.joined(separator: ", "))"
        var body: [String] = []
        if !local.isEmpty {
            body.append((settings.mode == .tripsAndTomorrow ? "Tomorrow: " : "") + local.joined(separator: ", "))
        }
        if trips.count > 1 || (trips.count == 1 && local.isEmpty) {
            body.append("Open the app for hourly wind and cloudbase.")
        }
        return Message(title: title, body: body.joined(separator: "\n"))
    }

    private static func post(title: String, body: String) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: "nightly-\(Int(Date().timeIntervalSince1970))",
                                            content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}

// MARK: - Run log ("Recent runs" list)

struct RunRecord: Codable, Identifiable, Hashable {
    var id: Date { date }
    let date: Date
    let summary: String
    let sent: Bool
}

enum RunLog {
    private static let key = "runLog"

    static func all() -> [RunRecord] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([RunRecord].self, from: data)) ?? []
    }

    static func append(_ record: RunRecord) {
        let records = Array(([record] + all()).prefix(14))
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
