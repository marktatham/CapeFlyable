import SwiftUI

struct SitesListView: View {
    @Environment(AppModel.self) private var model
    @State private var newSite: Site?

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            List {
                Section {
                    ForEach($model.sites) { $site in
                        HStack {
                            NavigationLink {
                                SiteRulesView(site: site)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(site.name).font(.headline)
                                            .foregroundStyle(site.includeInNightlyCheck ? Theme.ink : Theme.secondary)
                                        Text(site.kind.rawValue).font(.caption2.weight(.bold))
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 5))
                                    }
                                    Text(ruleSummary(site.rules)).font(.caption).foregroundStyle(Theme.secondary)
                                    Text(tripSummary(site)).font(.caption).foregroundStyle(Theme.secondary)
                                }
                            }
                            Toggle("Include \(site.name) in nightly check", isOn: $site.includeInNightlyCheck)
                                .labelsHidden()
                        }
                    }
                    .onDelete { model.delete(at: $0) }
                    .onMove { model.sites.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text("The switch includes a site in the nightly check. Tap a site to change its wind window, directions and required days.")
                }
            }
            .navigationTitle("My sites")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { newSite = blankSite() } label: { Label("Add", systemImage: "plus") }
                }
            }
            .sheet(item: $newSite) { site in
                NavigationStack { SiteRulesView(site: site, isNew: true) }
            }
        }
    }

    private func ruleSummary(_ r: SiteRules) -> String {
        let dirs = Compass.allCases.filter { r.acceptedDirections.contains($0) }.map(\.rawValue).joined(separator: "/")
        return "\(dirs) · \(Int(r.minWindKmh))–\(Int(r.maxWindKmh)) km/h · gust < \(Int(r.maxGustKmh))"
    }

    private func tripSummary(_ s: Site) -> String {
        let n = s.rules.requiredConsecutiveDays
        return "\(Int(s.distanceKm)) km · " + (n > 1 ? "needs \(n) days in a row" : "1 day is enough")
    }

    private func blankSite() -> Site {
        Site(name: "", kind: .ridge, latitude: -33.9, longitude: 18.4, launchElevationM: 300, distanceKm: 0,
             rules: SiteRules(acceptedDirections: [.W], minWindKmh: 8, maxWindKmh: 20, maxGustKmh: 25))
    }
}
