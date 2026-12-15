// Flyability rules engine. Pure functions, no DOM, no network.
// Shared by the web app (browser) and the nightly job (Node).

export const COMPASS = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
const DEG = { N: 0, NE: 45, E: 90, SE: 135, S: 180, SW: 225, W: 270, NW: 315 };
const NAMES16 = ['N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE', 'S', 'SSW', 'SW', 'WSW', 'W', 'WNW', 'NW', 'NNW'];

export const DEFAULT_TUNING = {
  windTolerance: 3,      // km/h outside min/max that still counts as marginal
  gustTolerance: 5,      // km/h over max gust that still counts as marginal
  dirHalfWidth: 22.5     // degrees either side of a picked direction that pass
};

const norm = (b) => ((b % 360) + 360) % 360;
export const label16 = (bearing) => NAMES16[Math.round(norm(bearing) / 22.5) % 16];
export const angularDistance = (a, b) => { const d = Math.abs(norm(a) - norm(b)); return d > 180 ? 360 - d : d; };

/** Rough cumulus base (m AMSL): 125 m per degree C of dew-point spread + grid elevation. */
export const cloudbase = (h, gridElevation) => Math.max(0, (h.temp - h.dew) * 125) + gridElevation;

/** Score one hour against a site's rules. Returns { verdict: 'F'|'M'|'N', reasons: [] }. */
export function assessHour(h, rules, tuning = DEFAULT_TUNING) {
  const hard = [], soft = [];
  const w = Math.round(h.wind), g = Math.round(h.gust);

  const flag = (isSoft, softText, hardText) => (isSoft ? soft.push(softText) : hard.push(hardText));

  if (h.wind < rules.minWind) {
    flag(rules.minWind - h.wind <= tuning.windTolerance, `Light, ${w} km/h`, `Too light, ${w} km/h`);
  } else if (h.wind > rules.maxWind) {
    flag(h.wind - rules.maxWind <= tuning.windTolerance, `Strong, ${w} km/h`, `Too strong, ${w} km/h`);
  }
  if (h.gust > rules.maxGust) {
    flag(h.gust - rules.maxGust <= tuning.gustTolerance, `Gusty, ${g} km/h`, `Gusts ${g} km/h`);
  }
  const closest = Math.min(180, ...rules.directions.map((d) => angularDistance(DEG[d], h.dir)));
  if (closest > tuning.dirHalfWidth) {
    flag(closest <= tuning.dirHalfWidth + 22.5, `Cross, ${label16(h.dir)}`, `Wrong direction, ${label16(h.dir)}`);
  }
  if (h.rain > rules.maxRain) hard.push(`Rain ${Math.round(h.rain)}%`);

  return { verdict: hard.length ? 'N' : soft.length ? 'M' : 'F', reasons: [...hard, ...soft] };
}

/** Group hours by local day and score each day. Hours carry .day ('YYYY-MM-DD') and .hour (0-23) in site-local time. */
export function assessDays(hours, rules, gridElevation = 0, tuning = DEFAULT_TUNING) {
  const byDay = new Map();
  for (const h of hours) {
    if (!byDay.has(h.day)) byDay.set(h.day, []);
    byDay.get(h.day).push(h);
  }
  return [...byDay.keys()].sort().map((day) => {
    const inWindow = byDay.get(day).filter((h) => h.hour >= rules.startHour && h.hour < rules.endHour).sort((a, b) => a.t - b.t);
    const scored = inWindow.map((h) => ({ ...h, ...assessHour(h, rules, tuning) }));
    const flyable = scored.filter((h) => h.verdict === 'F').length;
    const usable = scored.filter((h) => h.verdict !== 'N').length;
    const verdict = flyable >= rules.minHours ? 'F' : usable >= rules.minHours ? 'M' : 'N';
    return {
      day, verdict, hours: scored, flyableHours: flyable,
      best: longestRun(scored),
      cloudbase: inWindow.length ? Math.max(...inWindow.map((h) => cloudbase(h, gridElevation))) : null,
      maxCape: inWindow.length ? Math.max(...inWindow.map((h) => h.cape || 0)) : 0,
      maxRain: inWindow.length ? Math.max(...inWindow.map((h) => h.rain || 0)) : 0
    };
  });
}

function longestRun(scored) {
  let best = null, bestLen = 0, start = null, len = 0;
  for (const h of scored) {
    if (h.verdict === 'F') {
      if (start === null) start = h.hour;
      len += 1;
      if (len > bestLen) { bestLen = len; best = { from: start, to: h.hour + 1 }; }
    } else { start = null; len = 0; }
  }
  return best;
}

/** Runs of consecutive flyable days at least `required` long. */
export function tripWindows(days, required) {
  const out = []; let run = [];
  const close = () => { if (run.length >= required) out.push({ start: run[0].day, end: run[run.length - 1].day, days: run.length }); run = []; };
  for (const d of days) { if (d.verdict === 'F') run.push(d); else close(); }
  close();
  return out;
}

/** Overall site status: { kind: 'trip'|'flyable'|'building'|'marginal'|'no', ... } */
export function siteStatus(days, rules) {
  const need = Math.max(1, rules.daysInRow || 1);
  if (need === 1) {
    const first = days.find((d) => d.verdict === 'F');
    if (first) return { kind: 'flyable', day: first.day };
    return { kind: days.some((d) => d.verdict === 'M') ? 'marginal' : 'no' };
  }
  const trip = tripWindows(days, need)[0];
  if (trip) return { kind: 'trip', ...trip };
  let longest = 0, cur = 0;
  for (const d of days) { cur = d.verdict === 'F' ? cur + 1 : 0; longest = Math.max(longest, cur); }
  if (longest > 0) return { kind: 'building', have: longest, need };
  return { kind: days.some((d) => d.verdict === 'M') ? 'marginal' : 'no' };
}

export const STATUS_RANK = { trip: 0, flyable: 1, building: 2, marginal: 3, no: 4 };

// ---------- Open-Meteo ----------

export const HOURLY_VARS = ['wind_speed_10m', 'wind_direction_10m', 'wind_gusts_10m', 'precipitation_probability',
  'temperature_2m', 'dew_point_2m', 'cloud_cover', 'cape'];

export function forecastUrl(site, days = 7, model = 'best_match') {
  const p = new URLSearchParams({
    latitude: site.lat, longitude: site.lon, hourly: HOURLY_VARS.join(','),
    wind_speed_unit: 'kmh', timezone: 'Africa/Johannesburg', timeformat: 'unixtime',
    forecast_days: String(days), models: model
  });
  return `https://api.open-meteo.com/v1/forecast?${p}`;
}

/** Convert an Open-Meteo JSON response into our hour objects (site-local day/hour). */
export function parseOpenMeteo(json) {
  const H = json.hourly, off = json.utc_offset_seconds || 0;
  const hours = [];
  H.time.forEach((t, i) => {
    const wind = H.wind_speed_10m?.[i], dir = H.wind_direction_10m?.[i];
    if (wind == null || dir == null) return;
    const local = new Date((t + off) * 1000);
    hours.push({
      t, day: local.toISOString().slice(0, 10), hour: local.getUTCHours(),
      wind, dir, gust: H.wind_gusts_10m?.[i] ?? wind,
      rain: H.precipitation_probability?.[i] ?? 0, temp: H.temperature_2m?.[i] ?? 0,
      dew: H.dew_point_2m?.[i] ?? 0, cloud: H.cloud_cover?.[i] ?? 0, cape: H.cape?.[i] ?? 0
    });
  });
  return { gridElevation: json.elevation ?? 0, hours };
}

/** Full pipeline for one site from parsed hours. `today` is 'YYYY-MM-DD' site-local. */
export function evaluateSite(site, parsed, today) {
  const days = assessDays(parsed.hours, site.rules, parsed.gridElevation).filter((d) => d.day >= today);
  return { site, days, status: siteStatus(days, site.rules), gridElevation: parsed.gridElevation };
}

export const localToday = (offsetSeconds = 7200, now = Date.now()) => new Date(now + offsetSeconds * 1000).toISOString().slice(0, 10);

export const dayName = (iso, long = false) =>
  new Date(iso + 'T12:00:00Z').toLocaleDateString('en-ZA', { weekday: long ? 'long' : 'short', timeZone: 'UTC' });

// ---------- Nightly message ----------

/** Build the notification text, or null when nothing qualifies. */
export function composeMessage(results, alerts, today) {
  const horizon = addDays(today, alerts.lookAhead);
  const tomorrow = addDays(today, 1);
  const trips = [], local = [];
  for (const r of results) {
    if (!r.site.nightly) continue;
    const days = r.days.filter((d) => d.day < horizon);
    const need = r.site.rules.daysInRow || 1;
    if (need > 1) {
      const w = tripWindows(days, need)[0];
      if (w) trips.push(`${r.site.name} ${dayName(w.start)}–${dayName(w.end)}`);
    } else if (alerts.mode === 'tripsAndTomorrow') {
      const d = days.find((x) => x.day === tomorrow);
      if (d?.verdict === 'F') local.push(`${r.site.name}${d.best ? ` ${pad(d.best.from)}–${pad(d.best.to)}` : ''}`);
    } else if (alerts.mode === 'any') {
      const good = days.filter((x) => x.verdict === 'F').map((x) => dayName(x.day));
      if (good.length) local.push(`${r.site.name} (${good.join(', ')})`);
    }
  }
  if (!trips.length && !local.length) return null;
  const title = trips.length ? `Trip on: ${trips.join(', ')}` : `${local.length} site${local.length === 1 ? '' : 's'} flyable`;
  const lines = [];
  if (local.length) lines.push((alerts.mode === 'tripsAndTomorrow' ? 'Tomorrow: ' : '') + local.join(', '));
  if (!lines.length) lines.push('Open the app for hourly wind and cloudbase.');
  return { title, body: lines.join('\n') };
}

export const pad = (h) => String(h).padStart(2, '0') + ':00';
export function addDays(iso, n) {
  const d = new Date(iso + 'T00:00:00Z'); d.setUTCDate(d.getUTCDate() + n); return d.toISOString().slice(0, 10);
}
