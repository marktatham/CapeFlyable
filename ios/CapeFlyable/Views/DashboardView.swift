import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SummaryCard(forecasts: model.rankedForecasts)
                    if let error = model.lastError {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(.red)
                    }
                    ForEach(model.rankedForecasts) { f in
                        NavigationLink(value: f.site.id) {
                            SiteCard(forecast: f)
                        }
                        .buttonStyle(.plain)
                    }
                    if model.forecasts.isEmpty && model.isLoading {
                        ProgressView("Fetching forecasts…").frame(maxWidth: .infinity).padding(.top, 40)
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("Flyable")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await model.refresh() } } label: {
                        if model.isLoading { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                    }
                    .accessibilityLabel("Refresh forecast")
                }
            }
            .refreshable { await model.refresh() }
            .navigationDestination(for: UUID.self) { id in
                SiteDetailView(siteID: id)
            }
            .safeAreaInset(edge: .top) {
                if let updated = model.lastUpdated {
                    Text("Updated \(Fmt.time(updated))")
                        .font(.caption).foregroundStyle(Theme.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
                }
            }
        }
    }
}

private struct SummaryCard: View {
    let forecasts: [SiteForecast]

    var body: some View {
        let trips = forecasts.compactMap { f -> String? in
            if case .tripOn(let w) = f.status { return "\(f.site.name) \(Fmt.day(w.start))–\(Fmt.day(w.end))" }
            return nil
        }
        let flyableToday = forecasts.filter { f in
            f.days.first.map { Calendar.current.isDateInToday($0.date) && $0.verdict == .flyable } ?? false
        }.count

        VStack(alignment: .leading, spacing: 10) {
            Text("NEXT \(forecasts.first?.days.count ?? 0) DAYS")
                .font(.caption.weight(.semibold)).foregroundStyle(Color(white: 0.7))
            Text("\(trips.count) trip window\(trips.count == 1 ? "" : "s") open · \(flyableToday) site\(flyableToday == 1 ? "" : "s") flyable today")
                .font(.title3.weight(.semibold))
            if !trips.isEmpty {
                FlowChips(items: trips)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.ink, in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct FlowChips: View {
    let items: [String]
    var body: some View {
        ViewThatFits {
            HStack { chips }
            VStack(alignment: .leading) { chips }
        }
    }
    @ViewBuilder private var chips: some View {
        ForEach(items, id: \.self) { item in
            Text(item).font(.caption.weight(.semibold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Theme.flyable, in: Capsule())
        }
    }
}

struct SiteCard: View {
    let forecast: SiteForecast

    private var today: DayAssessment? { forecast.days.first }
    private var peakHour: HourForecast? {
        today?.hours.max { $0.hour.windKmh < $1.hour.windKmh }?.hour
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(forecast.site.name).font(.headline)
                    Text(meta).font(.caption).foregroundStyle(Theme.secondary)
                }
                Spacer()
                StatusPill(status: forecast.status)
            }
            if let h = peakHour, let today {
                HStack(spacing: 10) {
                    WindArrow(fromDegrees: h.directionDeg)
                        .frame(width: 30, height: 30)
                        .background(Color(.systemGray6), in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(windRange(today)).font(.subheadline.weight(.semibold))
                        Text(detail(today)).font(.caption).foregroundStyle(Theme.secondary)
                    }
                }
            }
            DayStrip(days: forecast.days)
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
    }

    private var meta: String {
        let need = forecast.site.rules.requiredConsecutiveDays
        let km = "\(Int(forecast.site.distanceKm)) km"
        return need > 1 ? "\(km) · needs \(need) days in a row" : "\(km) · \(forecast.site.kind.rawValue)"
    }

    private func windRange(_ d: DayAssessment) -> String {
        let winds = d.hours.map(\.hour.windKmh)
        let gust = d.hours.map(\.hour.gustKmh).max() ?? 0
        guard let lo = winds.min(), let hi = winds.max(), let h = peakHour else { return "No data" }
        return "\(Compass.label16(for: h.directionDeg)) \(Int(lo))–\(Int(hi)) km/h · gust \(Int(gust))"
    }

    private func detail(_ d: DayAssessment) -> String {
        if let w = d.bestWindow { return "Best \(Fmt.time(w.lowerBound))–\(Fmt.time(w.upperBound))" }
        return d.hours.first(where: { !$0.reasons.isEmpty })?.reasons.first ?? "Outside your rules"
    }
}
