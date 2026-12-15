import SwiftUI

struct AlertsSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var runs: [RunRecord] = RunLog.all()
    @State private var running = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section {
                    Toggle("Check every night", isOn: $model.alertSettings.enabled)
                    DatePicker("Run at", selection: timeBinding, displayedComponents: .hourAndMinute)
                    Stepper("Look ahead \(model.alertSettings.lookAheadDays) days",
                            value: $model.alertSettings.lookAheadDays, in: 1...7)
                    Toggle("Send on no-fly nights too", isOn: $model.alertSettings.notifyOnQuietNights)
                } footer: {
                    Text("iOS runs background checks at its discretion, usually soon after the time you set. Keep Background App Refresh on and don't force-quit the app.")
                }

                Section("Notify me about") {
                    Picker("Mode", selection: $model.alertSettings.mode) {
                        ForEach(AlertMode.allCases) { mode in
                            VStack(alignment: .leading) {
                                Text(mode.rawValue)
                                Text(mode.help).font(.caption).foregroundStyle(Theme.secondary)
                            }
                            .tag(mode)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section {
                    Button {
                        running = true
                        Task {
                            await NightlyCheck.run(sites: model.sites, settings: model.alertSettings)
                            runs = RunLog.all()
                            running = false
                        }
                    } label: {
                        HStack {
                            Text("Run check now")
                            if running { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(running)
                }

                Section("Recent runs") {
                    if runs.isEmpty {
                        Text("No runs yet").foregroundStyle(Theme.secondary)
                    }
                    ForEach(runs) { r in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Fmt.string(r.date, "EEE d MMM · HH:mm")).font(.subheadline.weight(.semibold))
                                Text(r.summary).font(.caption).foregroundStyle(Theme.secondary).lineLimit(2)
                            }
                            Spacer()
                            Text(r.sent ? "Sent" : "Silent").font(.caption2.weight(.bold))
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(r.sent ? Theme.flyableSoft : Color(.systemGray5), in: Capsule())
                        }
                    }
                }
            }
            .navigationTitle("Nightly check")
            .onChange(of: model.alertSettings) { _, new in
                NightlyCheck.schedule(settings: new)
            }
            .onAppear { runs = RunLog.all() }
        }
    }

    private var timeBinding: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: model.alertSettings.hour, minute: model.alertSettings.minute,
                                  second: 0, of: .now) ?? .now
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            model.alertSettings.hour = c.hour ?? 20
            model.alertSettings.minute = c.minute ?? 0
        }
    }
}
