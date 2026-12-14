// Nightly 8 pm check. Run by .github/workflows/nightly.yml (or `npm run nightly`).
// Reads docs/config.json, fetches Open-Meteo for each site, applies the rules
// and sends a push via ntfy (https://ntfy.sh) to the topic in NTFY_TOPIC.
//
// Env:
//   NTFY_TOPIC   required to send: your private, hard-to-guess topic name
//   NTFY_SERVER  optional, default https://ntfy.sh
//   DRY_RUN=1    print the message instead of sending it
import { readFile } from 'node:fs/promises';
import { forecastUrl, parseOpenMeteo, evaluateSite, composeMessage, localToday } from '../docs/js/engine.js';

const config = JSON.parse(await readFile(new URL('../docs/config.json', import.meta.url), 'utf8'));
const { alerts, sites } = config;
if (!alerts.enabled) { console.log('Alerts disabled in config.json'); process.exit(0); }

const today = localToday(7200);
const included = sites.filter((s) => s.nightly);
const results = [];
const failures = [];

await Promise.all(included.map(async (site) => {
  try {
    const res = await fetch(forecastUrl(site, Math.max(alerts.lookAhead + 1, 3)));
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    results.push(evaluateSite(site, parseOpenMeteo(await res.json()), today));
  } catch (e) {
    failures.push(`${site.name}: ${e.message}`);
  }
}));

for (const r of results) {
  console.log(`${r.site.name.padEnd(24)} ${r.days.map((d) => d.verdict).join(' ')}  ${r.status.kind}`);
}
if (failures.length) console.warn('Forecast failures:\n  ' + failures.join('\n  '));

let msg = composeMessage(results, alerts, today);
if (!msg && alerts.quietNights) msg = { title: 'No flyable windows', body: `Nothing passes your rules in the next ${alerts.lookAhead} days.` };
if (!msg && failures.length === included.length) msg = { title: 'Flyable check failed', body: 'Could not reach the forecast server tonight.' };

if (!msg) { console.log('Nothing qualifies. Staying quiet.'); process.exit(0); }
console.log(`\n${msg.title}\n${msg.body}`);

const topic = process.env.NTFY_TOPIC;
if (process.env.DRY_RUN || !topic) {
  console.log(topic ? '(dry run, not sent)' : '(NTFY_TOPIC not set, not sent)');
  process.exit(0);
}

const server = process.env.NTFY_SERVER || 'https://ntfy.sh';
const appUrl = process.env.APP_URL || '';
const res = await fetch(`${server}/${encodeURIComponent(topic)}`, {
  method: 'POST',
  headers: {
    Title: msg.title.replace(/[^\x20-\x7E]/g, '-'),   // HTTP headers must be ASCII
    Tags: 'parachute',
    Priority: msg.title.startsWith('Trip') ? 'high' : 'default',
    ...(appUrl ? { Click: appUrl } : {})
  },
  body: msg.body
});
if (!res.ok) { console.error(`ntfy returned HTTP ${res.status}`); process.exit(1); }
console.log('Sent.');
