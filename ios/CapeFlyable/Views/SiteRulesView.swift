import SwiftUI

/// Edit one site's location and flyability rules.
struct SiteRulesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var site: Site
    let isNew: Bool

    init(site: Site, isNew: Bool = false) {
        _site = State(initialValue: site)
        self.isNew = isNew
    }

    var body: some View {
        Form {
            Section("Site") {
                TextField("Name", text: $site.name)
                Picker("Type", selection: $site.kind) {
                    ForEach(SiteKind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                LabeledContent("Latitude") {
                    TextField("Latitude", value: $site.latitude, format: .number.precision(.fractionLength(4)))
                        .keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing)
                }
                LabeledContent("Longitude") {
                    TextField("Longitude", value: $site.longitude, format: .number.precision(.fractionLength(4)))
                        .keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing)
                }
                Stepper("Launch \(Int(site.launchElevationM)) m", value: $site.launchElevationM, in: 0...3000, step: 10)
                Stepper("Distance \(Int(site.distanceKm)) km", value: $site.distanceKm, in: 0...1500, step: 5)
            }

            Section {
                CompassPicker(selection: $site.rules.acceptedDirections)
                    .frame(maxWidth: .infinity)
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
            } header: {
                Text("Wind directions (from)")
            } footer: {
                Text("Hours with wind from other directions fail. Directions next to a picked one count as marginal.")
            }

            Section("Wind strength · km/h") {
                Stepper("Minimum \(Int(site.rules.minWindKmh))", value: $site.rules.minWindKmh, in: 0...(site.rules.maxWindKmh - 1))
                Stepper("Maximum \(Int(site.rules.maxWindKmh))", value: $site.rules.maxWindKmh, in: (site.rules.minWindKmh + 1)...50)
                Stepper("Max gust \(Int(site.rules.maxGustKmh))", value: $site.rules.maxGustKmh, in: site.rules.maxWindKmh...60)
            }

            Section("What counts as a flyable day") {
                Stepper("From \(String(format: "%02d:00", site.rules.startHour))", value: $site.rules.startHour, in: 5...(site.rules.endHour - 1))
                Stepper("Until \(String(format: "%02d:00", site.rules.endHour))", value: $site.rules.endHour, in: (site.rules.startHour + 1)...21)
                Stepper("At least \(site.rules.minFlyableHours) flyable hours", value: $site.rules.minFlyableHours, in: 1...12)
                Stepper("Rain chance up to \(Int(site.rules.maxRainPercent))%", value: $site.rules.maxRainPercent, in: 0...100, step: 5)
            }

            Section {
                Stepper("\(site.rules.requiredConsecutiveDays) day\(site.rules.requiredConsecutiveDays == 1 ? "" : "s") in a row",
                        value: $site.rules.requiredConsecutiveDays, in: 1...5)
                Toggle("Include in nightly check", isOn: $site.includeInNightlyCheck)
            } header: {
                Text("Trip rule")
            } footer: {
                Text(site.rules.requiredConsecutiveDays == 1
                     ? "Any single flyable day counts. Best for local sites."
                     : "Only flagged when \(site.rules.requiredConsecutiveDays) flyable days fall back to back, so the drive is worth it.")
            }

            Section("Notes") {
                TextField("Landing, hazards, sea-breeze timing…", text: $site.notes, axis: .vertical)
            }
        }
        .navigationTitle(isNew ? "New site" : "Site rules")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isNew {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    model.upsert(site)
                    Task { await model.refresh() }
                    dismiss()
                }
                .disabled(site.name.trimmingCharacters(in: .whitespaces).isEmpty || site.rules.acceptedDirections.isEmpty)
            }
        }
    }
}

/// 3×3 grid of compass toggles, launch in the middle.
struct CompassPicker: View {
    @Binding var selection: Set<Compass>
    private let layout: [Compass?] = [.NW, .N, .NE, .W, nil, .E, .SW, .S, .SE]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(64), spacing: 8), count: 3), spacing: 8) {
            ForEach(layout.indices, id: \.self) { i in
                if let dir = layout[i] {
                    let on = selection.contains(dir)
                    Button {
                        if on { selection.remove(dir) } else { selection.insert(dir) }
                    } label: {
                        Text(dir.rawValue).font(.subheadline.weight(.bold))
                            .frame(width: 64, height: 50)
                            .background(on ? Theme.flyable : Color(.systemGray6), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(on ? .white : Theme.ink)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                } else {
                    Image(systemName: "scope")
                        .frame(width: 64, height: 50)
                        .foregroundStyle(Theme.secondary)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}
