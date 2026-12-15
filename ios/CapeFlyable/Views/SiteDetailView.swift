import SwiftUI
import Charts

struct SiteDetailView: View {
    @Environment(AppModel.self) private var model
    let siteID: UUID
    @State private var selectedDay: Date?
    @State private var editing = false

    var body: some View {
        if let f = model.forecasts[siteID] {
            content(f)
        } else {
            ContentUnavailableView("No forecast yet", systemImage: "wind", description: Text("Pull to refresh on the Forecast tab."))
        }
    }

    private func content(_ f: SiteForecast) -> some View {
        let day = f.days.first { $0.date == selectedDay } ?? f.days.first
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("\(f.site.kind.rawValue) · \(Int(f.site.launchElevationM)) m · \(Int(f.site.distanceKm)) km")
                    .font(.subheadline).foregroundStyle(Theme.secondary)
                StatusPill(status: f.status)

                // Day picker
                HStack(spacing: 6) {
                    ForEach(f.days.prefix(7)) { d in
                        Button { selectedDay = d.date } label: {
                            VStack(spacing: 4) {
                                Text(Fmt.day(d.date)).font(.caption.weight(.bold))
                                Text(d.verdict.shortLabel).font(.caption2.weight(.bold))
                                    .frame(width: 22, height: 22)
                                    .background(Theme.color(for: d.verdict), in: RoundedRectangle(cornerRadius: 6))
                                    .foregroundStyle(Theme.textColor(for: d.verdict))
                                Text("\(d.flyableHours) h").font(.system(size: 10)).foregroundStyle(Theme.secondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(.white, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12)
                                .stroke(d.date == day?.date ? Theme.flyable : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }

                if let day {
                    WindChart(day: day, rules: f.site.rules)
                    StatsRow(day: day)
                    ReasonsCard(day: day)
                }

                Text("Forecast: Open-Meteo, 10 m wind at the model grid point. Cloudbase is a dew-point estimate. Always check conditions on site.")
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
            .padding(16)
        }
        .background(Theme.background)
        .navigationTitle(f.site.name)
        .toolbar {
            Button("Rules") { editing = true }
        }
        .sheet(isPresented: $editing) {
            NavigationStack { SiteRulesView(site: f.site) }
        }
    }
}

private struct WindChart: View {
    let day: DayAssessment
    let rules: SiteRules

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Wind by hour · \(Fmt.string(day.date, "EEEE"))").font(.headline)
            Chart {
                ForEach(day.hours) { h in
                    BarMark(x: .value("Hour", Fmt.hour(h.hour.time)), y: .value("Wind", h.hour.windKmh))
                        .foregroundStyle(Theme.color(for: h.verdict))
                        .cornerRadius(4)
                    PointMark(x: .value("Hour", Fmt.hour(h.hour.time)), y: .value("Gust", h.hour.gustKmh))
                        .symbol(.circle).symbolSize(30)
                        .foregroundStyle(Theme.ink)
                }
                RuleMark(y: .value("Max", rules.maxWindKmh))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3])).foregroundStyle(.orange)
                    .annotation(position: .top, alignment: .trailing) { Text("max \(Int(rules.maxWindKmh))").font(.caption2) }
                RuleMark(y: .value("Min", rules.minWindKmh))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3])).foregroundStyle(.gray)
                    .annotation(position: .top, alignment: .trailing) { Text("min \(Int(rules.minWindKmh))").font(.caption2) }
            }
            .frame(height: 160)

            HStack(spacing: 0) {
                ForEach(day.hours) { h in
                    VStack(spacing: 4) {
                        WindArrow(fromDegrees: h.hour.directionDeg, size: 12)
                        Text(Compass.label16(for: h.hour.directionDeg)).font(.system(size: 9))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(Theme.secondary)
            Text("Bars: mean wind (km/h), coloured by verdict. Dots: gusts.")
                .font(.caption2).foregroundStyle(Theme.secondary)
        }
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct StatsRow: View {
    let day: DayAssessment
    var body: some View {
        HStack(spacing: 8) {
            stat("Cloudbase", day.peakCloudbaseM.map { "\(Int($0 / 50) * 50) m" } ?? "–", "est. peak")
            stat("CAPE", "\(Int(day.maxCape))", "J/kg max")
            stat("Rain", "\(Int(day.hours.map(\.hour.rainProbability).max() ?? 0))%", "max chance")
        }
    }

    private func stat(_ title: String, _ value: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
            Text(value).font(.title3.weight(.bold))
            Text(sub).font(.caption2).foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.white, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct ReasonsCard: View {
    let day: DayAssessment
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(day.verdict == .flyable ? "Why it's flyable" : "What's failing").font(.headline)
            if let w = day.bestWindow {
                Label("\(day.flyableHours) flyable hours, best \(Fmt.time(w.lowerBound))–\(Fmt.time(w.upperBound))",
                      systemImage: "checkmark.circle.fill").foregroundStyle(Theme.flyable)
            }
            ForEach(day.hours.filter { !$0.reasons.isEmpty }) { h in
                HStack(alignment: .top) {
                    Text(Fmt.time(h.hour.time)).font(.caption.monospacedDigit()).foregroundStyle(Theme.secondary)
                    Text(h.reasons.joined(separator: " · ")).font(.caption)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
    }
}
