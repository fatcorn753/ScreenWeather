import Foundation
import Combine

enum WeatherType: String, CaseIterable, Identifiable {
    case off = "オフ"
    case rain = "雨"
    case thunderstorm = "雷雨"
    case snow = "雪"
    case blizzard = "吹雪"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .off: return "sun.max"
        case .rain: return "cloud.rain.fill"
        case .thunderstorm: return "cloud.bolt.rain.fill"
        case .snow: return "snowflake"
        case .blizzard: return "wind.snow"
        }
    }

    var isRainy: Bool {
        self == .rain || self == .thunderstorm
    }

    var isSnowy: Bool {
        self == .snow || self == .blizzard
    }
}

@MainActor
final class WeatherState: ObservableObject {
    @Published var weather: WeatherType = .rain
    @Published var intensity: Double = 0.65      // 0.1 ... 1.0
    @Published var wind: Double = 0.15           // -1.0 ... 1.0
    @Published var opacity: Double = 0.85        // 0.2 ... 1.0

    @Published var windowInteractionEnabled: Bool = true
    @Published var mouseInteractionEnabled: Bool = true
    @Published var umbrellaEnabled: Bool = true
    @Published var townEnabled: Bool = true
    @Published var snowAccumulationEnabled: Bool = true

    // One-shot trigger events
    let lightningTrigger = PassthroughSubject<Void, Never>()
    let clearSnowTrigger = PassthroughSubject<Void, Never>()

    func applyPreset(_ type: WeatherType) {
        weather = type
        switch type {
        case .off:
            break
        case .rain:
            intensity = 0.6
            wind = 0.15
        case .thunderstorm:
            intensity = 0.85
            wind = 0.35
        case .snow:
            intensity = 0.55
            wind = 0.08
        case .blizzard:
            intensity = 0.9
            wind = 0.7
        }
    }
}
