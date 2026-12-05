import Foundation

struct LiveWeatherReport: Sendable {
    let city: String
    let weatherType: WeatherType
    let description: String
    let temperatureC: Double
    let windNormalized: Double
    let intensity: Double
}

final class LiveWeatherService: @unchecked Sendable {
    private struct IPGeoResponse: Decodable {
        let city: String?
        let latitude: Double?
        let longitude: Double?
        let lat: Double?
        let lon: Double?
    }

    private struct OpenMeteoResponse: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let weather_code: Int
            let wind_speed_10m: Double
            let is_day: Int?
        }
        let current: Current
    }

    func fetchCurrentWeather() async throws -> LiveWeatherReport {
        let (lat, lon, city) = try await resolveLocation()

        let urlStr = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code,wind_speed_10m,is_day"
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }

        let (data, _) = try await URLSession.shared.data(from: url)
        let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
        let current = decoded.current

        let mapped = mapWMO(code: current.weather_code, windKmh: current.wind_speed_10m, isDay: (current.is_day ?? 1) == 1)
        let windNorm = min(0.95, max(0.05, current.wind_speed_10m / 45.0))

        return LiveWeatherReport(
            city: city,
            weatherType: mapped.type,
            description: mapped.label,
            temperatureC: current.temperature_2m,
            windNormalized: windNorm,
            intensity: mapped.intensity
        )
    }

    private func resolveLocation() async throws -> (Double, Double, String) {
        // Primary: ipapi.co (HTTPS)
        if let url = URL(string: "https://ipapi.co/json/") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            if let (data, _) = try? await URLSession.shared.data(for: req),
               let geo = try? JSONDecoder().decode(IPGeoResponse.self, from: data),
               let lat = geo.latitude, let lon = geo.longitude {
                return (lat, lon, geo.city ?? "現在地")
            }
        }

        // Fallback: ipwho.is (HTTPS)
        if let url = URL(string: "https://ipwho.is/") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            if let (data, _) = try? await URLSession.shared.data(for: req),
               let geo = try? JSONDecoder().decode(IPGeoResponse.self, from: data),
               let lat = geo.latitude, let lon = geo.longitude {
                return (lat, lon, geo.city ?? "現在地")
            }
        }

        // Ultimate fallback: Tokyo
        return (35.6762, 139.6503, "東京")
    }

    private func mapWMO(code: Int, windKmh: Double, isDay: Bool) -> (type: WeatherType, label: String, intensity: Double) {
        switch code {
        case 0:
            // Clear sky: meteor shower at night, gentle off/clear by day
            return isDay ? (.off, "快晴", 0.4) : (.meteor, "快晴（夜空）", 0.55)
        case 1, 2, 3:
            return isDay ? (.off, "晴れ・くもり", 0.4) : (.meteor, "夜空", 0.4)
        case 45, 48:
            return (.fireflies, "霧", 0.45)
        case 51, 53, 55, 56, 57:
            return (.rain, "霧雨", 0.35)
        case 61, 80:
            return (.rain, "弱い雨", 0.45)
        case 63, 81:
            return (.rain, "雨", 0.65)
        case 65, 66, 67, 82:
            return (.rain, "強い雨", 0.9)
        case 71, 73, 77, 85:
            return windKmh >= 28 ? (.blizzard, "吹雪", 0.75) : (.snow, "雪", 0.55)
        case 75, 86:
            return (.blizzard, "大雪・吹雪", 0.9)
        case 95, 96, 99:
            return (.thunderstorm, "雷雨", 0.9)
        default:
            return (.off, "晴れ", 0.5)
        }
    }
}
