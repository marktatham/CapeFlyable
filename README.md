# Cape Flyable (web app)

Paragliding forecasts for Cape sites, as a home-screen web app, plus a free cloud job that checks every night at 20:00 and pings your iPhone.

- **No Apple Developer account, no Mac, no app store.** Hosting, the nightly job and notifications are all free.
- Forecasts: [Open-Meteo](https://open-meteo.com) (free for non-commercial use, no key).
- Notifications: [ntfy](https://ntfy.sh) (free iPhone app).

```
docs/                  the web app (served by GitHub Pages)
  config.json          sites, rules and alert settings: the nightly job reads this
  js/engine.js         rules engine shared by the app and the nightly job
  js/app.js            screens: Forecast, Site detail, Sites, Site rules, Alerts
scripts/nightly.mjs    the 8 pm check
.github/workflows/nightly.yml   runs it at 18:00 UTC = 20:00 SAST
test/engine.test.mjs   tests for the rules engine
ios/                   native SwiftUI version (parked; needs an Apple developer account)
```

Keep this layout: GitHub Pages serves only `/docs` (or the root), and GitHub Actions only runs workflows from `.github/workflows/` at the repo root.

## Setup (about 20 minutes, all in a browser)

### 1. Put the code on GitHub
1. Sign in at github.com (create a free account if you need one).
2. Click **+ › New repository**. Name it `cape-flyable` and make it **Public**. GitHub Pages is free only for public repos. Only your site list is public; your notification topic stays secret.
3. On the new repo page click **uploading an existing file**. Drag in the *contents* of this folder (`docs`, `scripts`, `test`, `.github`, `package.json`, `README.md`), then **Commit**.
   - The `.github` folder is hidden on a Mac. Press Cmd+Shift+. in Finder to show it. If the upload skips it, create the file by hand: **Add file › Create new file**, name it `.github/workflows/nightly.yml`, and paste in the contents.

### 2. Turn on the web app
1. Repo **Settings › Pages**. Under Source choose **Deploy from a branch**, branch `main`, folder `/docs`, then **Save**.
2. About a minute later your app is live at `https://<your-username>.github.io/CapeFlyable/`.
   - Pages on a free GitHub account needs a **public** repo (Settings › General › Danger Zone › Change visibility).

### 3. Put it on your home screen
1. Open that link in **Safari** on the iPhone.
2. Tap **Share › Add to Home Screen**. It now opens full screen like an app.

### 4. Notifications
1. Install **ntfy** from the App Store.
2. In the web app go to **Alerts › Generate topic**, then copy the topic name.
3. In ntfy tap **+** and subscribe to that topic (server: ntfy.sh).
4. Tap **Run check now** in the web app. You should get a notification within seconds.
5. Give the cloud job the same topic: on GitHub go to repo **Settings › Secrets and variables › Actions › New repository secret**, name it `NTFY_TOPIC`, and paste the topic as the value.
6. Test it: **Actions › Nightly flyable check › Run workflow**. From now on it runs every evening at 20:00.

### 5. Keep the app and the nightly job in sync
Edits you make in the app (sites, rules, alert mode) are saved on your phone. The nightly job reads `docs/config.json` in the repo. After changing rules, go to **Alerts › Copy settings**, tap **Open config.json on GitHub**, select all, paste, and commit. A later version could commit directly with a GitHub token.

## Things to know
- **Verify the starter sites.** Coordinates, elevations, directions and wind limits in `config.json` are approximate.
- **GitHub cron can run 5–30 minutes late** at busy times, and GitHub pauses scheduled jobs in a repo with no activity for 60 days. You'll get an email first. Re-enable it with one click, or commit any change.
- Anyone who knows your ntfy topic can read or post to it. Keep it long and random, which the Generate button does.
- 10 m model wind at a grid point is not launch wind. Treat a "flyable" verdict as "worth checking", and make the final call on site.

## Developing locally
```bash
npm test          # rules engine tests
npm run serve     # http://localhost:3000
DRY_RUN=1 npm run nightly   # run the 8 pm check without sending
```
