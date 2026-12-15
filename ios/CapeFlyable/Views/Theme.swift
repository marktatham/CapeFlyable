import SwiftUI

enum Theme {
    static let ink = Color(red: 0.06, green: 0.11, blue: 0.18)          // #0F1B2D
    static let flyable = Color(red: 0.11, green: 0.31, blue: 0.85)      // #1D4ED8
    static let flyableSoft = Color(red: 0.86, green: 0.92, blue: 1.0)   // #DBEAFE
    static let marginal = Color(red: 0.96, green: 0.62, blue: 0.04)     // #F59E0B
    static let marginalSoft = Color(red: 1.0, green: 0.95, blue: 0.78)  // #FEF3C7
    static let no = Color(red: 0.80, green: 0.84, blue: 0.88)           // #CBD5E1
    static let secondary = Color(red: 0.28, green: 0.33, blue: 0.41)    // #475569
    static let background = Color(red: 0.96, green: 0.96, blue: 0.98)   // #F4F6FA

    static func color(for v: Verdict) -> Color {
        switch v {
        case .flyable: flyable
        case .marginal: marginal
        case .no: no
        }
    }

    static func textColor(for v: Verdict) -> Color {
        switch v {
        case .flyable: .white
        case .marginal: Color(red: 0.23, green: 0.14, blue: 0)
        case .no: secondary
        }
    }
}

/// Small shared formatters.
enum Fmt {
    static let tz = TimeZone(identifier: "Africa/Johannesburg")!

    static func string(_ date: Date, _ format: String) -> String {
        let f = DateFormatter()
        f.dateFormat = format
        f.timeZone = tz
        return f.string(from: date)
    }

    static func day(_ d: Date) -> String { string(d, "EEE") }
    static func hour(_ d: Date) -> String { string(d, "HH") }
    static func time(_ d: Date) -> String { string(d, "HH:mm") }
}

/// Verdict pill used on cards and the detail header.
struct StatusPill: View {
    let status: SiteStatus

    var body: some View {
        Text(label)
            .font(.caption.weight(.bold))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(background, in: Capsule())
            .foregroundStyle(foreground)
    }

    private var label: String {
        switch status {
        case .tripOn(let w): "Trip on · \(Fmt.day(w.start))–\(Fmt.day(w.end))"
        case .flyable(let d): Calendar.current.isDateInToday(d) ? "Flyable today" : "Flyable \(Fmt.day(d))"
        case .building(let have, let need): "Building · \(have) of \(need)"
        case .marginal: "Marginal"
        case .notFlyable: "Not flyable"
        }
    }

    private var background: Color {
        switch status {
        case .tripOn: Theme.flyable
        case .flyable: Theme.flyableSoft
        case .building, .marginal: Theme.marginalSoft
        case .notFlyable: Color(.systemGray5)
        }
    }

    private var foreground: Color {
        switch status {
        case .tripOn: .white
        case .flyable: Color(red: 0.12, green: 0.23, blue: 0.54)
        case .building, .marginal: Color(red: 0.47, green: 0.21, blue: 0.06)
        case .notFlyable: Theme.secondary
        }
    }
}

/// Six-day F/M/N strip.
struct DayStrip: View {
    let days: [DayAssessment]
    var selected: Date? = nil

    var body: some View {
        HStack(spacing: 4) {
            ForEach(days.prefix(7)) { d in
                VStack(spacing: 3) {
                    Text(d.verdict.shortLabel)
                        .font(.caption2.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 22)
                        .background(Theme.color(for: d.verdict), in: RoundedRectangle(cornerRadius: 6))
                        .foregroundStyle(Theme.textColor(for: d.verdict))
                        .overlay {
                            if selected == d.date {
                                RoundedRectangle(cornerRadius: 6).stroke(Theme.ink, lineWidth: 2)
                            }
                        }
                    Text(Fmt.day(d.date)).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(Fmt.day(d.date)) \(d.verdict.rawValue)")
            }
        }
    }
}

/// Arrow showing where the wind blows TO.
struct WindArrow: View {
    let fromDegrees: Double
    var size: CGFloat = 14

    var body: some View {
        Image(systemName: "arrow.up")
            .font(.system(size: size, weight: .bold))
            .rotationEffect(.degrees(fromDegrees + 180))
            .accessibilityLabel("From \(Compass.label16(for: fromDegrees))")
    }
}
