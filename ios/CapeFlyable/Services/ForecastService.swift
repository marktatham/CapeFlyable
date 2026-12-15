import Foundation

/// Fetches hourly forecasts from Open-Meteo (https://open-meteo.com).
/// Free for non-commercial use, no API key needed. Check their terms before
/// you share or sell the app.
struct ForecastService {
    struct RawForecast {
        let gridElevationM: Double
        let hours: [HourForecast]
    }

    enum ServiceError: Error, LocalizedError {
        case badResponse(Int)
        case decoding(String)
        var errorDescription: String? {
            switch self {
            case .badResponse(let code): "Forecast server returned HTTP \(code)"
            case .decoding(let msg): "Could not read the forecast: \(msg)"
            }
        }
    }

    var session: URLSession = .shared
    /// "best_match" lets Open-Meteo pick. Try e.g. "ecmwf_ifs025" or
    /// "gfs_seamless" (check the model list on open-meteo.com/en/docs).
    var model: String = "best_match"
    var forecastDays: Int = 7

    func fetch(for site: Site) async throws -> RawForecast {
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        comps.queryItems = [
            .init(name: "latitude", value: String(site.latitude)),
            .init(name: "longitude", value: String(site.longitude)),
            .init(name: "hourly", value: [
                "wind_speed_10m", "wind_direction_10m", "wind_gusts_10m",
                "precipitation_probability", "temperature_2m", "dew_point_2m",
                "cloud_cover", "cape"
            ].joined(separator: ",")),
            .init(name: "wind_speed_unit", value: "kmh"),
            .init(name: "timezone", value: "Africa/Johannesburg"),
            .init(name: "timeformat", value: "unixtime"),
            .init(name: "forecast_days", value: String(forecastDays)),
            .init(name: "models", value: model)
        ]

        let (data, response) = try await session.data(from: comps.url!)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw ServiceError.badResponse(http.statusCode)
        }

        do {
            let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
            return RawForecast(gridElevationM: decoded.elevation ?? site.launchElevationM,
                               hours: decoded.hourly.toHours())
        } catch {
            throw ServiceError.decoding(error.localizedDescription)
        }
    }
}

// MARK: - Wire format

private struct OpenMeteoResponse: Decodable {
    let elevation: Double?
    let hourly: Hourly

    struct Hourly: Decodable {
        let time: [TimeInterval]
        let wind_speed_10m: [Double?]
        let wind_direction_10m: [Double?]
        let wind_gusts_10m: [Double?]
        let precipitation_probability: [Double?]?
        let temperature_2m: [Double?]
        let dew_point_2m: [Double?]
        let cloud_cover: [Double?]?
        let cape: [Double?]?

        func toHours() -> [HourForecast] {
            time.indices.compactMap { i in
                guard let wind = wind_speed_10m[safe: i] ?? nil,
                      let dir = wind_direction_10m[safe: i] ?? nil else { return nil }
                return HourForecast(
                    time: Date(timeIntervalSince1970: time[i]),
                    windKmh: wind,
                    gustKmh: (wind_gusts_10m[safe: i] ?? nil) ?? wind,
                    directionDeg: dir,
                    rainProbability: (precipitation_probability?[safe: i] ?? nil) ?? 0,
                    temperatureC: (temperature_2m[safe: i] ?? nil) ?? 0,
                    dewPointC: (dew_point_2m[safe: i] ?? nil) ?? 0,
                    cloudCover: (cloud_cover?[safe: i] ?? nil) ?? 0,
                    cape: (cape?[safe: i] ?? nil) ?? 0
                )
            }
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
