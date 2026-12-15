import SwiftUI

@main
struct CapeFlyableApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Must happen before the app finishes launching.
        NightlyCheck.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task {
                    _ = await NightlyCheck.requestPermission()
                    NightlyCheck.schedule(settings: model.alertSettings)
                    await model.refresh()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                NightlyCheck.schedule(settings: model.alertSettings)
            }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            DashboardView()
                .tabItem { Label("Forecast", systemImage: "wind") }
            SitesListView()
                .tabItem { Label("Sites", systemImage: "mountain.2") }
            AlertsSettingsView()
                .tabItem { Label("Alerts", systemImage: "bell") }
        }
        .tint(Theme.flyable)
    }
}
