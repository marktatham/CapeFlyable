// Made-up forecast used when the live forecast can't be reached (offline, or
// previews that block network access). Shaped exactly like parseOpenMeteo().
import { localToday, addDays } from './engine.js';

// Per site: six days of [mean wind km/h, direction deg].
const PROFILES = {
  'signal-hill': [[13, 290], [14, 285], [24, 300], [30, 150], [12, 280], [13, 290]],
  'lions-head': [[14, 275], [15, 280], [23, 300], [30, 150], [20, 220], [14, 270]],
  'table-mountain': [[16, 300], [18, 290], [28, 310], [34, 150], [17, 300], [15, 290]],
  'sir-lowrys': [[27, 160], [32, 150], [34, 150], [18, 200], [17, 210], [23, 190]],
  'hermanus': [[17, 180], [16, 175], [18, 170], [22, 200], [30, 300], [28, 300]],
  'porterville': [[11, 270], [12, 280], [28, 315], [27, 330], [16, 250], [17, 260]],
  'gydo': [[25, 315], [17, 300], [12, 300], [30, 320], [28, 320], [26, 320]],
  'wilderness': [[28, 90], [20, 230], [23, 220], [18, 210], [17, 200], [19, 215]]
};

export function sampleForecast(siteId, elev = 300) {
  const prof = PROFILES[siteId] || [[14, 270], [14, 270], [14, 270], [14, 270], [14, 270], [14, 270]];
  const today = localToday();
  const hours = [];
  prof.forEach(([mean, dir], d) => {
    const day = addDays(today, d);
    for (let hour = 0; hour < 24; hour++) {
      const shape = Math.max(0.35, Math.sin(((hour - 7) / 13) * Math.PI)); // builds to mid-afternoon
      const wind = Math.round(mean * (0.55 + 0.5 * shape));
      hours.push({
        t: Date.parse(day + 'T00:00:00Z') / 1000 + hour * 3600 - 7200, day, hour,
        wind, dir: dir + Math.round(Math.sin(hour) * 8), gust: Math.round(wind * 1.4),
        rain: mean > 26 ? 30 : 5, temp: 18 + 8 * shape, dew: 9, cloud: 20, cape: Math.round(400 * shape)
      });
    }
  });
  return { gridElevation: elev - 150, hours };
}
