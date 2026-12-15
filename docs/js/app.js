import {
  COMPASS, label16, forecastUrl, parseOpenMeteo, evaluateSite, composeMessage,
  localToday, dayName, pad, STATUS_RANK
} from './engine.js';
import { sampleForecast } from './sample.js';

// ---------- State ----------

const STORE_KEY = 'capeflyable.config.v1';
const TOPIC_KEY = 'capeflyable.ntfyTopic';
const LOG_KEY = 'capeflyable.runlog';

const state = {
  config: null,
  results: new Map(),   // site id -> evaluateSite() result
  source: null,         // 'live' | 'sample' | 'mixed'
  updated: null,
  loading: false
};

const $app = document.getElementById('app');
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

async function loadConfig() {
  const saved = localStorage.getItem(STORE_KEY);
  if (saved) { try { return JSON.parse(saved); } catch { /* fall through */ } }
  if (window.__DEFAULT_CONFIG__) return structuredClone(window.__DEFAULT_CONFIG__);
  const res = await fetch('config.json', { cache: 'no-cache' });
  return res.json();
}
const saveConfig = () => localStorage.setItem(STORE_KEY, JSON.stringify(state.config));

// ---------- Forecast ----------

async function fetchSite(site) {
  try {
    const res = await fetch(forecastUrl(site, 7));
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const json = await res.json();
    return { parsed: parseOpenMeteo(json), live: true, offset: json.utc_offset_seconds };
  } catch {
    return { parsed: sampleForecast(site.id, site.elev), live: false, offset: 7200 };
  }
}

async function refresh(onlyId) {
  state.loading = true; render();
  const sites = state.config.sites.filter((s) => !onlyId || s.id === onlyId);
  const out = await Promise.all(sites.map(async (s) => [s, await fetchSite(s)]));
  let live = 0;
  for (const [site, f] of out) {
    if (f.live) live++;
    state.results.set(site.id, evaluateSite(site, f.parsed, localToday(f.offset)));
  }
  if (!onlyId) state.source = live === out.length ? 'live' : live === 0 ? 'sample' : 'mixed';
  state.updated = new Date();
  state.loading = false;
  render();
}

const ranked = () => state.config.sites
  .map((s) => state.results.get(s.id)).filter(Boolean)
  .sort((a, b) => STATUS_RANK[a.status.kind] - STATUS_RANK[b.status.kind]);

// ---------- Small pieces ----------

function statusPill(st) {
  const label = {
    trip: () => `Trip on · ${dayName(st.start)}–${dayName(st.end)}`,
    flyable: () => st.day === localToday() ? 'Flyable today' : `Flyable ${dayName(st.day)}`,
    building: () => `Building · ${st.have} of ${st.need}`,
    marginal: () => 'Marginal',
    no: () => 'Not flyable'
  }[st.kind]();
  return `<span class="pill p-${st.kind}">${esc(label)}</span>`;
}

const arrow = (fromDeg, size = 16, color = '#0F1B2D') =>
  `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="${color}" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="From ${label16(fromDeg)}" style="transform:rotate(${(fromDeg + 180) % 360}deg)"><path d="M12 20V4"/><path d="M6 10l6-6 6 6"/></svg>`;

const strip = (days) => `<div class="strip">${days.slice(0, 7).map((d) =>
  `<div><div class="v v-${d.verdict}" aria-label="${dayName(d.day)} ${d.verdict}">${d.verdict}</div>${dayName(d.day)}</div>`).join('')}</div>`;

function windSummary(day) {
  if (!day || !day.hours.length) return { line: 'No hours in your flying window', dir: 0 };
  const winds = day.hours.map((h) => h.wind);
  const peak = day.hours.reduce((a, b) => (b.wind > a.wind ? b : a));
  const gust = Math.max(...day.hours.map((h) => h.gust));
  return { line: `${label16(peak.dir)} ${Math.round(Math.min(...winds))}–${Math.round(Math.max(...winds))} km/h · gust ${Math.round(gust)}`, dir: peak.dir };
}

function dayNote(day) {
  if (!day) return '';
  if (day.best) return `Best ${pad(day.best.from)}–${pad(day.best.to)}`;
  return day.hours.find((h) => h.reasons.length)?.reasons[0] ?? 'Outside your rules';
}

function sourceBanner() {
  if (state.source === 'sample') return `<div class="banner">Showing <b>sample data</b>: the live forecast couldn't be reached. Tap refresh when you're online.</div>`;
  if (state.source === 'mixed') return `<div class="banner">Some sites are showing sample data because their live forecast failed.</div>`;
  return '';
}

function toast(msg) {
  const el = document.createElement('div');
  el.className = 'toast'; el.textContent = msg; document.body.appendChild(el);
  setTimeout(() => el.remove(), 2600);
}

// ---------- Screens ----------

function dashboard() {
  const list = ranked();
  const trips = list.filter((r) => r.status.kind === 'trip');
  const today = list.filter((r) => r.days[0]?.verdict === 'F' && r.days[0]?.day === localToday()).length;
  const updated = state.updated ? state.updated.toLocaleTimeString('en-ZA', { hour: '2-digit', minute: '2-digit' }) : '–';
  return `
  <div class="between">
    <div><div class="sub">${new Date().toLocaleDateString('en-ZA', { weekday: 'short', day: 'numeric', month: 'short' })} · updated ${updated}</div><h1>Flyable</h1></div>
    <button class="iconbtn" data-action="refresh" aria-label="Refresh forecast">
      <svg class="${state.loading ? 'spin' : ''}" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 12a9 9 0 1 1-2.6-6.4"/><path d="M21 3v6h-6"/></svg>
    </button>
  </div>
  ${sourceBanner()}
  <div class="card dark">
    <div class="k">Next ${list[0]?.days.length ?? 0} days</div>
    <div class="big">${trips.length} trip window${trips.length === 1 ? '' : 's'} open · ${today} site${today === 1 ? '' : 's'} flyable today</div>
    ${trips.length ? `<div class="chips">${trips.map((r) => `<span class="chip">${esc(r.site.name.split(' · ')[0])} ${dayName(r.status.start)}–${dayName(r.status.end)}</span>`).join('')}</div>` : ''}
  </div>
  ${!list.length && state.loading ? '<p class="sub">Fetching forecasts…</p>' : ''}
  ${list.map((r) => {
    const w = windSummary(r.days[0]);
    const need = r.site.rules.daysInRow;
    return `<a class="card" href="#/site/${r.site.id}">
      <div class="between" style="align-items:flex-start">
        <div class="grow"><h2>${esc(r.site.name)}</h2><div class="small">${r.site.km} km · ${need > 1 ? `needs ${need} days in a row` : esc(r.site.kind)}</div></div>
        ${statusPill(r.status)}
      </div>
      <div class="row"><div class="arrow">${arrow(w.dir)}</div>
        <div class="grow"><div style="font-weight:600;font-size:14px">${w.line}</div><div class="small">${esc(dayNote(r.days[0]))}</div></div></div>
      ${strip(r.days)}
    </a>`;
  }).join('')}`;
}

function detail(id, dayIdx = 0) {
  const r = state.results.get(id);
  const site = state.config.sites.find((s) => s.id === id);
  if (!site) return `<p>Site not found. <a class="link" href="#/">Back</a></p>`;
  if (!r) return `<a class="link" href="#/">‹ Forecast</a><h1>${esc(site.name)}</h1><p class="sub">Loading forecast…</p>`;
  const day = r.days[Math.min(dayIdx, r.days.length - 1)];
  const rules = site.rules;
  return `
  <div class="between"><a class="link" href="#/">‹ Forecast</a><a class="link" href="#/edit/${id}">Rules</a></div>
  <div><h1 style="font-size:28px">${esc(site.name)}</h1><div class="sub">${esc(site.kind)} · ${site.elev} m · ${site.km} km</div></div>
  <div>${statusPill(r.status)}</div>
  <div class="days">${r.days.slice(0, 7).map((d, i) => `
    <a href="#/site/${id}/${i}" class="${i === dayIdx ? 'sel' : ''}" aria-current="${i === dayIdx}">
      ${dayName(d.day)}<span class="v v-${d.verdict}">${d.verdict}</span><span class="small" style="font-size:10px">${d.flyableHours} h</span></a>`).join('')}</div>
  <div class="card">
    <div class="between"><h2>Wind by hour · ${dayName(day.day, true)}</h2><span class="small">km/h</span></div>
    ${chart(day, rules)}
    <div class="small">Bars: mean wind coloured by verdict. Dark ticks: gusts. Dashed: your min and max.</div>
  </div>
  <div class="stats">
    <div class="card"><span class="small">Cloudbase</span><b>${day.cloudbase != null ? Math.round(day.cloudbase / 50) * 50 + ' m' : '–'}</b><span class="small">est. peak</span></div>
    <div class="card"><span class="small">CAPE</span><b>${Math.round(day.maxCape)}</b><span class="small">J/kg max</span></div>
    <div class="card"><span class="small">Rain</span><b>${Math.round(day.maxRain)}%</b><span class="small">max chance</span></div>
  </div>
  <div class="card">
    <h2>${day.verdict === 'F' ? "Why it's flyable" : "What's failing"}</h2>
    ${day.best ? `<div style="color:var(--fly);font-weight:600">✓ ${day.flyableHours} flyable hours, best ${pad(day.best.from)}–${pad(day.best.to)} (need ${rules.minHours})</div>` : `<div class="small">Needs ${rules.minHours} flyable hours between ${pad(rules.startHour)} and ${pad(rules.endHour)}.</div>`}
    ${day.hours.filter((h) => h.reasons.length).map((h) => `<div class="row" style="align-items:flex-start"><span class="small" style="font-variant-numeric:tabular-nums;width:44px">${pad(h.hour)}</span><span style="font-size:13px">${esc(h.reasons.join(' · '))}</span></div>`).join('')}
  </div>
  <p class="small">Forecast: Open-Meteo, 10 m wind at the model grid point. Cloudbase is a dew-point estimate. Always judge conditions on site.</p>`;
}

function chart(day, rules) {
  const hrs = day.hours;
  if (!hrs.length) return '<p class="small">No hours in your flying window.</p>';
  const W = 340, H = 150, top = 10, bottom = 22;
  const maxV = Math.max(30, rules.maxWind + 5, ...hrs.map((h) => h.gust));
  const y = (v) => top + (H - top - bottom) * (1 - v / maxV);
  const bw = W / hrs.length;
  const col = { F: '#1D4ED8', M: '#F59E0B', N: '#CBD5E1' };
  const bars = hrs.map((h, i) => {
    const x = i * bw + 3, w = bw - 6;
    return `<rect x="${x}" y="${y(h.wind)}" width="${w}" height="${y(0) - y(h.wind)}" rx="4" fill="${col[h.verdict]}"/>
      <rect x="${x - 1}" y="${y(h.gust) - 1.5}" width="${w + 2}" height="3" rx="1.5" fill="#0F1B2D"/>
      <text x="${x + w / 2}" y="${H - 6}" font-size="10" text-anchor="middle" fill="#475569">${pad(h.hour).slice(0, 2)}</text>`;
  }).join('');
  const line = (v, c, label) => `<line x1="0" x2="${W}" y1="${y(v)}" y2="${y(v)}" stroke="${c}" stroke-width="1.5" stroke-dasharray="4 3"/>
    <text x="${W - 2}" y="${y(v) - 3}" font-size="10" text-anchor="end" fill="${c}" font-weight="600">${label}</text>`;
  const arrows = hrs.map((h, i) => `<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:2px">${arrow(h.dir, 13, '#475569')}<span style="font-size:9px;color:#475569">${label16(h.dir)}</span><span style="font-size:11px;font-weight:700">${Math.round(h.wind)}</span></div>`).join('');
  return `<svg viewBox="0 0 ${W} ${H}" width="100%" role="img" aria-label="Hourly wind chart">${bars}${line(rules.maxWind, '#B45309', `max ${rules.maxWind}`)}${line(rules.minWind, '#334155', `min ${rules.minWind}`)}</svg>
    <div style="display:flex">${arrows}</div>`;
}

function sitesScreen() {
  const sites = state.config.sites;
  return `
  <div class="between">
    <div><div class="sub">${sites.length} sites · ${sites.filter((s) => s.nightly).length} in nightly check</div><h1>My sites</h1></div>
    <a class="btn" href="#/edit/new">+ Add</a>
  </div>
  <div class="list">${sites.map((s) => `
    <div class="row">
      <a class="grow" href="#/edit/${s.id}">
        <div class="row" style="gap:6px"><b style="${s.nightly ? '' : 'color:var(--sub)'}">${esc(s.name)}</b><span class="tag">${esc(s.kind)}</span></div>
        <div class="small">${s.rules.directions.join('/')} · ${s.rules.minWind}–${s.rules.maxWind} km/h · gust &lt; ${s.rules.maxGust}</div>
        <div class="small">${s.km} km · ${s.rules.daysInRow > 1 ? `needs ${s.rules.daysInRow} days in a row` : '1 day is enough'}</div>
      </a>
      <input type="checkbox" class="switch" data-action="toggle-nightly" data-id="${s.id}" ${s.nightly ? 'checked' : ''} aria-label="Include ${esc(s.name)} in nightly check">
    </div>`).join('')}
  </div>
  <p class="small">The switch includes a site in the 8 pm check. Changes here live on this phone. Use <a class="link" href="#/alerts" style="min-height:0">Alerts › Sync to nightly job</a> to send them to the cloud check.</p>`;
}

const NEW_SITE = () => ({ id: 'site-' + Math.random().toString(36).slice(2, 8), name: '', kind: 'Ridge', lat: -33.9, lon: 18.4, elev: 300, km: 0, nightly: true,
  rules: { directions: ['W'], minWind: 8, maxWind: 20, maxGust: 25, startHour: 10, endHour: 17, minHours: 4, maxRain: 20, daysInRow: 1 } });

let draft = null;
function editScreen(id) {
  if (!draft || draft._for !== id) {
    const src = id === 'new' ? NEW_SITE() : state.config.sites.find((s) => s.id === id);
    if (!src) return `<p>Site not found.</p>`;
    draft = { ...structuredClone(src), _for: id };
  }
  const s = draft, r = s.rules;
  const layout = ['NW', 'N', 'NE', 'W', null, 'E', 'SW', 'S', 'SE'];
  const stepper = (key, label, help, unit = '') => `
    <div class="between"><div><div style="font-weight:600">${label}</div><div class="small">${help}</div></div>
      <div class="stepper"><button data-action="step" data-key="${key}" data-d="-1" aria-label="Decrease ${label}">−</button><output>${r[key]}${unit}</output><button data-action="step" data-key="${key}" data-d="1" aria-label="Increase ${label}">+</button></div></div>`;
  return `
  <div class="between"><a class="link" href="${id === 'new' ? '#/sites' : `#/site/${id}`}">Cancel</a><b>${id === 'new' ? 'New site' : 'Site rules'}</b><button class="link" data-action="save-site">Save</button></div>
  <div class="card">
    <label class="field">Site name<input data-field="name" value="${esc(s.name)}" placeholder="e.g. Signal Hill"></label>
    <label class="field">Type<select data-field="kind">${['Ridge', 'Thermal / XC', 'Coastal'].map((k) => `<option ${k === s.kind ? 'selected' : ''}>${k}</option>`).join('')}</select></label>
    <div class="grid2">
      <label class="field">Latitude<input data-field="lat" type="number" step="0.001" inputmode="decimal" value="${s.lat}"></label>
      <label class="field">Longitude<input data-field="lon" type="number" step="0.001" inputmode="decimal" value="${s.lon}"></label>
      <label class="field">Launch elevation (m)<input data-field="elev" type="number" inputmode="numeric" value="${s.elev}"></label>
      <label class="field">Distance from home (km)<input data-field="km" type="number" inputmode="numeric" value="${s.km}"></label>
    </div>
    <button class="btn ghost" data-action="here">Use my current location</button>
  </div>
  <div class="card">
    <div class="row" style="align-items:flex-start">
      <div class="compass">${layout.map((d) => d ? `<button class="${r.directions.includes(d) ? 'on' : ''}" data-action="dir" data-dir="${d}" aria-pressed="${r.directions.includes(d)}">${d}</button>` : '<span>launch</span>').join('')}</div>
      <div class="grow"><h2>Wind directions</h2><p class="small">Tap the directions the wind may blow from. Neighbouring directions count as marginal, anything else fails the hour.</p></div>
    </div>
  </div>
  <div class="card"><h2>Wind strength · km/h at launch</h2>
    ${stepper('minWind', 'Minimum wind', 'Too light below this')}
    ${stepper('maxWind', 'Maximum wind', 'Too strong above this')}
    ${stepper('maxGust', 'Maximum gust', 'Any gust above this fails')}
  </div>
  <div class="card"><h2>What counts as a flyable day</h2>
    ${stepper('startHour', 'From', 'First hour scored', ':00')}
    ${stepper('endHour', 'Until', 'Scoring stops at', ':00')}
    ${stepper('minHours', 'Flyable hours', 'At least this many pass', ' h')}
    ${stepper('maxRain', 'Rain chance', 'Above this the hour fails', '%')}
  </div>
  <div class="card dark">
    <div class="between"><div><h2>Consecutive flyable days</h2><div style="color:#A5B4CB;font-size:12px">Needed before this site counts as a trip</div></div>
      <div class="stepper"><button data-action="step" data-key="daysInRow" data-d="-1" aria-label="Fewer days" style="background:#24344D;color:#fff">−</button><output style="font-size:24px">${r.daysInRow}</output><button data-action="step" data-key="daysInRow" data-d="1" aria-label="More days" style="background:#24344D;color:#fff">+</button></div></div>
    <div style="font-size:13px;color:#DBEAFE">${r.daysInRow === 1 ? 'Any single flyable day counts. Best for local sites.' : `Only flagged when ${r.daysInRow} flyable days fall back to back, so the drive is worth it.`}</div>
  </div>
  ${id !== 'new' ? `<button class="btn danger" data-action="delete-site">Delete site</button>` : ''}`;
}

const LIMITS = { minWind: [0, 49], maxWind: [1, 60], maxGust: [1, 70], startHour: [5, 20], endHour: [6, 21], minHours: [1, 12], maxRain: [0, 100], daysInRow: [1, 5] };

function alertsScreen() {
  const a = state.config.alerts;
  const topic = localStorage.getItem(TOPIC_KEY) || '';
  const log = JSON.parse(localStorage.getItem(LOG_KEY) || '[]');
  const repo = repoFromLocation();
  const modes = [
    ['tripsAndTomorrow', 'Trips and tomorrow locally', 'Distant sites with a full window, plus 1-day sites flyable tomorrow'],
    ['tripsOnly', 'Trips only', 'Only sites that meet their consecutive-day rule'],
    ['any', 'Any flyable day', 'Every site, every day that passes its rules']
  ];
  return `
  <div><div class="sub">Runs in the cloud at 20:00, even with your phone off</div><h1>Nightly check</h1></div>
  <div class="list">
    <div class="between"><div><b>Check every night</b><div class="small">Turns the cloud job on or off</div></div><input type="checkbox" class="switch" data-action="alert-toggle" data-key="enabled" ${a.enabled ? 'checked' : ''} aria-label="Check every night"></div>
    <div class="between"><div><b>Look ahead</b><div class="small">Beyond 5 days the models disagree a lot</div></div>
      <div class="stepper"><button data-action="look" data-d="-1" aria-label="Fewer days">−</button><output>${a.lookAhead} d</output><button data-action="look" data-d="1" aria-label="More days">+</button></div></div>
    <div class="between"><div><b>Send on no-fly nights too</b><div class="small">Off: silence means nothing worth flying</div></div><input type="checkbox" class="switch" data-action="alert-toggle" data-key="quietNights" ${a.quietNights ? 'checked' : ''} aria-label="Send on no-fly nights"></div>
  </div>
  <h2 style="padding:0 4px">Notify me about</h2>
  <div class="list">${modes.map(([v, l, h]) => `<label class="radio"><input type="radio" name="mode" value="${v}" data-action="mode" ${a.mode === v ? 'checked' : ''}><span><b>${l}</b><br><span class="small">${h}</span></span></label>`).join('')}</div>

  <div class="card">
    <h2>Notifications on this phone (ntfy)</h2>
    <p class="small">Install the free <b>ntfy</b> app, subscribe to the topic below, and save the same topic as the <code>NTFY_TOPIC</code> secret in GitHub. Anyone who knows the topic can read it, so keep it long and random.</p>
    <label class="field">Topic<input data-action="topic" value="${esc(topic)}" placeholder="flyable-…" autocomplete="off" autocapitalize="off"></label>
    <div class="row" style="flex-wrap:wrap">
      <button class="btn ghost" data-action="gen-topic">Generate topic</button>
      <button class="btn" data-action="run-now" ${topic ? '' : 'disabled'}>Run check now</button>
    </div>
  </div>

  <div class="card">
    <h2>Sync to nightly job</h2>
    <p class="small">Edits you make in this app are saved on this phone. The 8 pm job reads <code>docs/config.json</code> in your GitHub repo. Copy your settings, then paste them over that file.</p>
    <div class="row" style="flex-wrap:wrap">
      <button class="btn" data-action="copy-config">Copy settings</button>
      ${repo ? `<a class="btn ghost" href="https://github.com/${repo}/edit/main/docs/config.json" target="_blank" rel="noopener">Open config.json on GitHub</a>` : ''}
      <button class="btn ghost" data-action="reset-config">Reset to repo version</button>
    </div>
  </div>

  <h2 style="padding:0 4px">Runs from this phone</h2>
  <div class="list">${log.length ? log.map((x) => `<div class="between"><div><b style="font-size:14px">${esc(x.when)}</b><div class="small">${esc(x.summary)}</div></div><span class="pill ${x.sent ? 'p-flyable' : 'p-no'}">${x.sent ? 'Sent' : 'Silent'}</span></div>`).join('') : '<div class="small">No runs yet. The cloud job\'s history is under Actions in your GitHub repo.</div>'}</div>`;
}

function repoFromLocation() {
  const m = location.hostname.match(/^([^.]+)\.github\.io$/);
  if (!m) return null;
  const repo = location.pathname.split('/').filter(Boolean)[0];
  return repo ? `${m[1]}/${repo}` : null;
}

// ---------- Router ----------

function route() {
  const parts = location.hash.replace(/^#\/?/, '').split('/');
  const [page, id, extra] = parts;
  let html, tab = 'forecast';
  if (page === 'site') html = detail(id, Number(extra) || 0);
  else if (page === 'sites') { html = sitesScreen(); tab = 'sites'; }
  else if (page === 'edit') { html = editScreen(id); tab = 'sites'; }
  else if (page === 'alerts') { html = alertsScreen(); tab = 'alerts'; }
  else html = dashboard();
  if (page !== 'edit') draft = null;
  return { html, tab };
}

function render() {
  if (!state.config) return;
  const { html, tab } = route();
  $app.innerHTML = html;
  document.querySelectorAll('nav.tabs a').forEach((a) => a.classList.toggle('on', a.dataset.tab === tab));
}

// ---------- Events ----------

document.addEventListener('click', async (e) => {
  const el = e.target.closest('[data-action]');
  if (!el) return;
  const act = el.dataset.action;
  const cfg = state.config;

  if (act === 'refresh') refresh();
  if (act === 'dir') {
    const d = el.dataset.dir, dirs = draft.rules.directions;
    draft.rules.directions = dirs.includes(d) ? dirs.filter((x) => x !== d) : COMPASS.filter((c) => c === d || dirs.includes(c));
    render();
  }
  if (act === 'step') {
    const k = el.dataset.key, [lo, hi] = LIMITS[k], step = k === 'maxRain' ? 5 : 1;
    draft.rules[k] = Math.max(lo, Math.min(hi, draft.rules[k] + step * Number(el.dataset.d)));
    if (draft.rules.minWind >= draft.rules.maxWind) draft.rules.maxWind = draft.rules.minWind + 1;
    if (draft.rules.startHour >= draft.rules.endHour) draft.rules.endHour = draft.rules.startHour + 1;
    render();
  }
  if (act === 'here') {
    navigator.geolocation?.getCurrentPosition((p) => {
      draft.lat = +p.coords.latitude.toFixed(4); draft.lon = +p.coords.longitude.toFixed(4);
      if (p.coords.altitude) draft.elev = Math.round(p.coords.altitude);
      render();
    }, () => toast('Location not available'));
  }
  if (act === 'save-site') {
    if (!draft.name.trim()) return toast('Give the site a name');
    if (!draft.rules.directions.length) return toast('Pick at least one wind direction');
    const { _for, ...site } = draft;
    const i = cfg.sites.findIndex((s) => s.id === site.id);
    if (i >= 0) cfg.sites[i] = site; else cfg.sites.push(site);
    saveConfig(); draft = null;
    location.hash = `#/site/${site.id}`;
    refresh(site.id);
  }
  if (act === 'delete-site') {
    cfg.sites = cfg.sites.filter((s) => s.id !== draft.id);
    state.results.delete(draft.id);
    saveConfig(); draft = null; location.hash = '#/sites';
  }
  if (act === 'look') { cfg.alerts.lookAhead = Math.max(1, Math.min(7, cfg.alerts.lookAhead + Number(el.dataset.d))); saveConfig(); render(); }
  if (act === 'gen-topic') {
    const t = 'flyable-' + crypto.getRandomValues(new Uint32Array(3)).reduce((s, n) => s + n.toString(36), '');
    localStorage.setItem(TOPIC_KEY, t); render(); toast('Topic created. Subscribe to it in ntfy.');
  }
  if (act === 'run-now') runNow(el);
  if (act === 'copy-config') {
    try { await navigator.clipboard.writeText(JSON.stringify(cfg, null, 2) + '\n'); toast('Settings copied'); }
    catch { toast('Copy failed. Your browser blocked the clipboard.'); }
  }
  if (act === 'reset-config') {
    localStorage.removeItem(STORE_KEY);
    state.config = await loadConfig(); state.results.clear(); refresh(); toast('Reset to the repo version');
  }
});

document.addEventListener('change', (e) => {
  const el = e.target, cfg = state.config;
  if (el.dataset.action === 'toggle-nightly') {
    const s = cfg.sites.find((x) => x.id === el.dataset.id); s.nightly = el.checked; saveConfig(); render();
  }
  if (el.dataset.action === 'alert-toggle') { cfg.alerts[el.dataset.key] = el.checked; saveConfig(); }
  if (el.dataset.action === 'mode') { cfg.alerts.mode = el.value; saveConfig(); }
  if (el.dataset.field === 'kind') draft.kind = el.value;
});

document.addEventListener('input', (e) => {
  const el = e.target;
  if (el.dataset.field && draft) {
    const f = el.dataset.field;
    draft[f] = ['lat', 'lon', 'elev', 'km'].includes(f) ? Number(el.value) : el.value;
  }
  if (el.dataset.action === 'topic') {
    localStorage.setItem(TOPIC_KEY, el.value.trim());
    document.querySelector('[data-action="run-now"]')?.toggleAttribute('disabled', !el.value.trim());
  }
});

async function runNow(btn) {
  btn.disabled = true; btn.textContent = 'Checking…';
  await refresh();
  const today = localToday();
  const results = state.config.sites.filter((s) => s.nightly).map((s) => state.results.get(s.id)).filter(Boolean);
  let msg = composeMessage(results, state.config.alerts, today);
  const sent = !!msg;
  if (!msg) msg = { title: 'No flyable windows', body: `Nothing passes your rules in the next ${state.config.alerts.lookAhead} days.` };
  if (state.source !== 'live') msg.body += '\n(Sample data: live forecast unreachable)';
  try {
    const topic = localStorage.getItem(TOPIC_KEY);
    const res = await fetch(`https://ntfy.sh/${encodeURIComponent(topic)}`, {
      method: 'POST', body: msg.body, headers: { Title: msg.title.replace(/[^\x20-\x7E]/g, '-'), Tags: 'parachute' }
    });
    toast(res.ok ? 'Sent to ntfy' : `ntfy returned ${res.status}`);
  } catch { toast(`${msg.title}: ${msg.body}`); }
  const log = JSON.parse(localStorage.getItem(LOG_KEY) || '[]');
  log.unshift({ when: new Date().toLocaleString('en-ZA', { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }), summary: sent ? msg.title : 'Nothing passed your rules', sent });
  localStorage.setItem(LOG_KEY, JSON.stringify(log.slice(0, 10)));
  render();
}

window.addEventListener('hashchange', () => { render(); window.scrollTo(0, 0); });

// ---------- Boot ----------

(async () => {
  state.config = await loadConfig();
  render();
  refresh();
  if ('serviceWorker' in navigator && location.protocol === 'https:' && !window.__DEFAULT_CONFIG__) {
    navigator.serviceWorker.register('sw.js').catch(() => {});
  }
})();
