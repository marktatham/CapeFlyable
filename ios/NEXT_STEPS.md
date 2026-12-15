# Cape Flyable: next steps and native vs web

## Key takeaway

The hard part of this app isn't the screens. It's the **reliable 8 pm alert**. On iOS a background task can't be relied on to run at an exact time, and real push notifications need the paid Apple Developer Program. So whichever front end you pick, the dependable design is a **small scheduled job in the cloud** that does the 8 pm check and pushes the result to your phone. With that in place, a **web app (PWA) is the most economical route**: $0 a year, and no re-signing every 7 days.

---

## 1. Path to a finished native iPhone app

| Step | What | Effort |
|---|---|---|
| 1 | Open the project in Xcode (see README), build and run on your phone | 30 min |
| 2 | **Verify every site**: launch coordinates, elevation, accepted directions, wind limits. The defaults are approximations. | 1–2 h |
| 3 | Fly with it for 2–3 weeks. Compare verdicts against what actually happened, then tune the tolerances in `FlyabilityEngine` (marginal bands, direction width). | ongoing |
| 4 | Decide on signing (see below). Free means reinstalling every 7 days. $99 a year means 1-year profiles and TestFlight. | 5 min |
| 5 | Make the 8 pm alert reliable. Either accept iOS's best-effort timing, or add the cloud job (section 3) and send pushes to the app. | 2–4 h |
| 6 | Polish: app icon, wind at 80 m for high launches, model comparison (ECMWF vs GFS spread as a confidence badge), a home-screen widget showing "next flyable" | as wanted |
| 7 | Optional: TestFlight to share with flying mates (needs the paid program) | 1 h |

### Apple signing: free vs paid

| | Free Apple ID (Personal Team) | Apple Developer Program, $99/yr |
|---|---|---|
| Install on your iPhone | Yes, from Xcode | Yes |
| App keeps working | **7 days**, then rebuild from Xcode | 1 year, or install via TestFlight |
| Local notifications (the current code) | Yes | Yes |
| Background refresh | Yes, best-effort timing | Same |
| Remote push from a server | **No** | Yes |
| Share with friends | No | TestFlight, up to 10,000 testers |

Sources: [Expo: Apple Developer Program, free vs paid](https://expo.dev/blog/apple-developer-program-explained-free-vs-paid), [Apple: Choosing a membership](https://developer.apple.com/support/compare-memberships).

**Second-order effect:** on the free tier the app silently stops opening after 7 days. That includes the nightly check, so you'd miss alerts without noticing until you open it. If you go native, $99 a year is effectively the price of a working alert.

### What the current code does for 8 pm

`NightlyCheck` asks iOS for a background refresh at or after 20:00. iOS decides the real time based on battery, network and how often you open the app. In practice it often runs within the hour, but it can be late or skipped, for example in Low Power Mode, after a force-quit, or with Background App Refresh off. That's fine for "tomorrow looks good". It's not fine if the alert is what gets you on the road by 06:00.

---

## 2. The web app (PWA) alternative

A PWA is a website you "Add to Home Screen". It then opens full screen like an app, and since iOS 16.4 it can receive real push notifications ([WebKit: Web Push for web apps on iOS](https://webkit.org/?p=13878), [Apple: Sending web push notifications](https://developer.apple.com/documentation/usernotifications/sending-web-push-notifications-in-web-apps-and-browsers)).

**Architecture:**

```
GitHub Pages (free)           GitHub Actions cron 18:00 UTC = 20:00 SAST (free)
  PWA: dashboard, detail,       script: fetch Open-Meteo for each site
  sites, rules  ──── rules.json ──► apply the same rules engine
  calls Open-Meteo directly          └─► push: Web Push (VAPID) or ntfy.sh
```

- **Rules** live in a `rules.json` in the repo, edited from the PWA or by hand. That's the only shared state.
- **Push**: the simplest option is [ntfy](https://ntfy.sh). Install their free iPhone app, subscribe to a private topic, and the job does one HTTP POST. Web Push to the PWA itself is more elegant but means generating VAPID keys and storing your phone's subscription.
- **Logic is portable**: `FlyabilityEngine.swift` is about 150 lines of plain logic that translates directly to TypeScript. The same code runs in the browser and in the cron job.

### Native vs web, side by side

| | Native SwiftUI | PWA + cloud cron |
|---|---|---|
| Cost | $0 (7-day re-sign) or $99/yr | **$0** |
| 8 pm alert reliability | Best-effort without a server | **Fires on schedule** (GitHub cron can lag 5–30 min at busy times) |
| Needs your Mac | For every install or re-sign | Only to edit code. Deploys from git. |
| Feel | Best: native charts, widgets, haptics | Very close for this kind of UI. No widgets. |
| Offline | Last forecast cached | Can cache with a service worker |
| Share with friends | TestFlight ($99) | Send a link |
| Updates | Rebuild and reinstall | Push to git, live in a minute |
| Lock-in or risk | Apple signing rules | Apple has been inconsistent about PWAs in the past (the 2024 EU episode), but web push works today |

### Recommendation

1. **Build the cloud nightly job first** (a GitHub Actions cron plus ntfy). It gives you the alert you actually care about, it's free, and it works with either front end. That's about 2–3 hours of work.
2. For the on-demand view, **start with the PWA**. Move to native only if you later want widgets, Apple Watch, or to put it on the App Store.
3. Keep the SwiftUI project as the reference design. If you go native later, point it at the same `rules.json` so both stay in sync.

**Challenge to the brief:** a nightly check at 20:00 makes a trip decision on that evening's model run. The 00Z/06Z runs often change the picture for the next day. A second, morning "still on?" check at 06:00, or a "trip fell through" follow-up (already a toggle in the Alerts screen), is worth adding before you trust it with a 430 km drive to Wilderness.

---

## 3. Data caveats

- Open-Meteo is **free for non-commercial use** with fair-use limits. Eight sites, a few calls a day, is well inside them. You'd need their commercial plan if you sell or publish the app. ([open-meteo.com](https://open-meteo.com/))
- 10 m model wind at a ~10–25 km grid point is not launch wind. Ridge sites like Signal Hill and Lion's Head are strongly affected by local terrain and sea-breeze timing. Treat verdicts as "worth checking", and keep the final call on site.
- The cloudbase estimate (125 m per °C of dew-point spread) is a rough surface-based rule of thumb. For XC days at Porterville, cross-check with a dedicated soaring forecast.
