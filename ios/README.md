# Cape Flyable (iOS, SwiftUI)

Paragliding forecast for Cape sites: per-site rules, flyable verdicts, trip windows for distant sites, and a nightly 8 pm check with a local notification.

- iOS 17+, SwiftUI, Swift Charts, no third-party dependencies
- Forecast data: [Open-Meteo](https://open-meteo.com/en/docs), free for non-commercial use, no API key

## Open it in Xcode

**Option A, XcodeGen (2 minutes)**

```bash
brew install xcodegen
cd cape-flyable-ios
xcodegen generate
open CapeFlyable.xcodeproj
```

**Option B, by hand**

1. Xcode > File > New > Project > iOS App. Name `CapeFlyable`, Interface SwiftUI, Storage None.
2. Delete the generated `ContentView.swift` and `CapeFlyableApp.swift`.
3. Drag the `CapeFlyable/App`, `Models`, `Services` and `Views` folders into the project (Copy items if needed, add to the app target).
4. Target > Signing & Capabilities > + Capability > **Background Modes** > tick **Background fetch**.
5. Target > Info > add `Permitted background task scheduler identifiers` (BGTaskSchedulerPermittedIdentifiers) with one item: `app.capeflyable.nightly`.
6. Set Minimum Deployments to iOS 17.0.
7. Optional: add a Unit Testing Bundle target and drop in `CapeFlyableTests/FlyabilityEngineTests.swift`.

## Run on your iPhone

1. Plug in the iPhone, or pair it over Wi-Fi. On the phone, turn on Settings > Privacy & Security > Developer Mode.
2. Xcode > Signing & Capabilities: tick Automatically manage signing, pick your Apple ID team, and set a unique bundle ID.
3. Choose your iPhone as the run destination and press Run.
4. First launch: allow notifications. Keep Settings > General > Background App Refresh on.

## Code map

| File | What it does |
|---|---|
| `Models/Models.swift` | Site, rules, hourly forecast, verdicts, trip windows |
| `Models/DefaultSites.swift` | Starter Cape sites. **Coordinates and rules are approximate, so verify them.** |
| `Services/ForecastService.swift` | Open-Meteo request and decoding |
| `Services/FlyabilityEngine.swift` | Hour, day and trip scoring (pure logic, unit tested) |
| `Services/AppModel.swift` | App state, parallel fetch, JSON persistence, alert settings |
| `Services/NightlyCheck.swift` | Background task at about 20:00, message composition, local notification, run log |
| `Views/*` | Dashboard, site detail with chart, sites list, rules editor, alerts settings |

## Testing the nightly check without waiting for 8 pm

- Alerts tab > **Run check now** runs the same code path and posts the notification.
- To make iOS fire the real background task while debugging: run the app from Xcode, send it to the background, pause in the debugger and type:
  `e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"app.capeflyable.nightly"]`
  then continue.

See `NEXT_STEPS.md` for the road to a finished app and the web-app alternative.
