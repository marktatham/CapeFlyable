import test from 'node:test';
import assert from 'node:assert/strict';
import { assessHour, assessDays, tripWindows, siteStatus, composeMessage, parseOpenMeteo, addDays } from '../docs/js/engine.js';

const rules = { directions: ['W', 'NW'], minWind: 8, maxWind: 20, maxGust: 25, startHour: 10, endHour: 16, minHours: 4, maxRain: 20, daysInRow: 2 };
const h = (o) => ({ wind: 14, gust: 18, dir: 270, rain: 0, temp: 25, dew: 10, cape: 300, ...o });
const day = (iso, wind) => Array.from({ length: 24 }, (_, hour) => h({ day: iso, hour, t: hour, wind, gust: wind + 4 }));

test('hour inside rules is flyable', () => assert.equal(assessHour(h({}), rules).verdict, 'F'));
test('slightly too strong is marginal', () => assert.equal(assessHour(h({ wind: 22, gust: 26 }), rules).verdict, 'M'));
test('way too strong is no', () => assert.equal(assessHour(h({ wind: 35, gust: 45 }), rules).verdict, 'N'));
test('wrong direction is no', () => assert.equal(assessHour(h({ dir: 135 }), rules).verdict, 'N'));
test('adjacent direction is marginal', () => assert.equal(assessHour(h({ dir: 225 }), rules).verdict, 'M'));
test('north wraps', () => assert.equal(assessHour(h({ dir: 355 }), { ...rules, directions: ['N'] }).verdict, 'F'));

test('trip needs consecutive days', () => {
  const days = assessDays([...day('2026-12-12', 14), ...day('2026-12-13', 40), ...day('2026-12-14', 14), ...day('2026-12-15', 14)], rules);
  assert.deepEqual(tripWindows(days, 2), [{ start: '2026-12-14', end: '2026-12-15', days: 2 }]);
});

test('building when one day short', () => {
  const r3 = { ...rules, daysInRow: 3 };
  const days = assessDays([...day('2026-12-12', 14), ...day('2026-12-13', 14), ...day('2026-12-14', 40)], r3);
  assert.deepEqual(siteStatus(days, r3), { kind: 'building', have: 2, need: 3 });
});

test('message lists trips and tomorrow', () => {
  const today = '2026-12-11';
  const mk = (name, need, verdicts) => ({ site: { name, nightly: true, rules: { daysInRow: need } },
    days: verdicts.split('').map((v, i) => ({ day: addDays(today, i), verdict: v, best: { from: 13, to: 18 } })) });
  const msg = composeMessage([mk('Porterville', 2, 'NFFNN'), mk('Signal Hill', 1, 'NFNNN'), mk('Gydo', 2, 'FNFNF')],
    { lookAhead: 5, mode: 'tripsAndTomorrow' }, today);
  assert.equal(msg.title, 'Trip on: Porterville Sat–Sun');
  assert.equal(msg.body, 'Tomorrow: Signal Hill 13:00–18:00');
});

test('parses Open-Meteo shape with local time', () => {
  const json = { elevation: 500, utc_offset_seconds: 7200, hourly: { time: [1765576800], wind_speed_10m: [10], wind_direction_10m: [270],
    wind_gusts_10m: [15], precipitation_probability: [0], temperature_2m: [20], dew_point_2m: [10], cloud_cover: [0], cape: [0] } };
  const p = parseOpenMeteo(json);
  assert.equal(p.hours[0].hour, 0);           // 2025-12-12T22:00Z = 00:00 SAST
  assert.equal(p.hours[0].day, '2025-12-13');
});
