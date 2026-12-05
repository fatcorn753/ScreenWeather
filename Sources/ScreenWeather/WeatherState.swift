import Foundation
import Combine
import ServiceManagement

enum WeatherType: String, CaseIterable, Identifiable {
    case off = "オフ"
    case rain = "雨"
    case thunderstorm = "雷雨"
    case snow = "雪"
    case blizzard = "吹雪"
    case sakura = "桜吹雪"
    case autumn = "落ち葉"
    case fireflies = "ホタル"
    case meteor = "流れ星"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .off: return "sun.max"
        case .rain: return "cloud.rain.fill"
        case .thunderstorm: return "cloud.bolt.rain.fill"
        case .snow: return "snowflake"
        case .blizzard: return "wind.snow"
        case .sakura: return "camera.macro"
        case .autumn: return "leaf.fill"
        case .fireflies: return "sparkles"
        case .meteor: return "moon.stars.fill"
        }
    }

    var isRainy: Bool {
        self == .rain || self == .thunderstorm
    }

    var isSnowy: Bool {
        self == .snow || self == .blizzard
    }

    var hasFallingPetalsOrLeaves: Bool {
        self == .sakura || self == .autumn
    }
}

enum TownTimeMode: String, CaseIterable, Identifiable {
    case auto = "時刻連動"
    case day = "昼"
    case evening = "夕方"
    case night = "夜"

    var id: String { rawValue }
}

enum FocusPhase: String {
    case idle = "待機中"
    case focus = "集中中"
    case breakTime = "休憩中"
}

@MainActor
final class WeatherState: ObservableObject {
    private enum Keys {
        static let weather = "sw.weather"
        static let lastActiveWeather = "sw.lastActiveWeather"
        static let intensity = "sw.intensity"
        static let wind = "sw.wind"
        static let opacity = "sw.opacity"
        static let windowInteraction = "sw.windowInteraction"
        static let mouseInteraction = "sw.mouseInteraction"
        static let umbrella = "sw.umbrella"
        static let glassDrops = "sw.glassDrops"
        static let town = "sw.town"
        static let townTimeMode = "sw.townTimeMode"
        static let snowAccumulation = "sw.snowAccumulation"
        static let liveWeatherSync = "sw.liveWeatherSync"
    }

    private let defaults = UserDefaults.standard
    private var isInitializing = true

    @Published var weather: WeatherType = .rain {
        didSet {
            guard !isInitializing else { return }
            defaults.set(weather.rawValue, forKey: Keys.weather)
            if weather != .off {
                lastActiveWeather = weather
                defaults.set(weather.rawValue, forKey: Keys.lastActiveWeather)
            }
        }
    }

    private(set) var lastActiveWeather: WeatherType = .rain

    @Published var intensity: Double = 0.65 {
        didSet { if !isInitializing { defaults.set(intensity, forKey: Keys.intensity) } }
    }

    @Published var wind: Double = 0.15 {
        didSet { if !isInitializing { defaults.set(wind, forKey: Keys.wind) } }
    }

    @Published var opacity: Double = 0.85 {
        didSet { if !isInitializing { defaults.set(opacity, forKey: Keys.opacity) } }
    }

    @Published var windowInteractionEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(windowInteractionEnabled, forKey: Keys.windowInteraction) } }
    }

    @Published var mouseInteractionEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(mouseInteractionEnabled, forKey: Keys.mouseInteraction) } }
    }

    @Published var umbrellaEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(umbrellaEnabled, forKey: Keys.umbrella) } }
    }

    @Published var glassDropsEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(glassDropsEnabled, forKey: Keys.glassDrops) } }
    }

    @Published var townEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(townEnabled, forKey: Keys.town) } }
    }

    @Published var townTimeMode: TownTimeMode = .auto {
        didSet { if !isInitializing { defaults.set(townTimeMode.rawValue, forKey: Keys.townTimeMode) } }
    }

    @Published var snowAccumulationEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(snowAccumulationEnabled, forKey: Keys.snowAccumulation) } }
    }

    @Published var liveWeatherSyncEnabled: Bool = false {
        didSet { if !isInitializing { defaults.set(liveWeatherSyncEnabled, forKey: Keys.liveWeatherSync) } }
    }

    @Published var liveWeatherStatus: String = ""
    @Published var launchAtLogin: Bool = false

    // Pomodoro / Focus timer state
    @Published var focusPhase: FocusPhase = .idle
    @Published var focusRemainingSeconds: Int = 25 * 60
    @Published var focusRunning: Bool = false

    // One-shot trigger events
    let lightningTrigger = PassthroughSubject<Void, Never>()
    let meteorTrigger = PassthroughSubject<Void, Never>()
    let rainbowTrigger = PassthroughSubject<Void, Never>()
    let clearSnowTrigger = PassthroughSubject<Void, Never>()

    init() {
        loadSavedSettings()
        refreshLaunchAtLoginStatus()
        isInitializing = false
    }

    private func loadSavedSettings() {
        if let raw = defaults.string(forKey: Keys.weather), let w = WeatherType(rawValue: raw) {
            weather = w
        }
        if let rawLast = defaults.string(forKey: Keys.lastActiveWeather), let w = WeatherType(rawValue: rawLast), w != .off {
            lastActiveWeather = w
        } else if weather != .off {
            lastActiveWeather = weather
        }
        if defaults.object(forKey: Keys.intensity) != nil {
            intensity = max(0.1, min(1.0, defaults.double(forKey: Keys.intensity)))
        }
        if defaults.object(forKey: Keys.wind) != nil {
            wind = max(-1.0, min(1.0, defaults.double(forKey: Keys.wind)))
        }
        if defaults.object(forKey: Keys.opacity) != nil {
            opacity = max(0.2, min(1.0, defaults.double(forKey: Keys.opacity)))
        }
        if defaults.object(forKey: Keys.windowInteraction) != nil {
            windowInteractionEnabled = defaults.bool(forKey: Keys.windowInteraction)
        }
        if defaults.object(forKey: Keys.mouseInteraction) != nil {
            mouseInteractionEnabled = defaults.bool(forKey: Keys.mouseInteraction)
        }
        if defaults.object(forKey: Keys.umbrella) != nil {
            umbrellaEnabled = defaults.bool(forKey: Keys.umbrella)
        }
        if defaults.object(forKey: Keys.glassDrops) != nil {
            glassDropsEnabled = defaults.bool(forKey: Keys.glassDrops)
        }
        if defaults.object(forKey: Keys.town) != nil {
            townEnabled = defaults.bool(forKey: Keys.town)
        }
        if let rawMode = defaults.string(forKey: Keys.townTimeMode), let mode = TownTimeMode(rawValue: rawMode) {
            townTimeMode = mode
        }
        if defaults.object(forKey: Keys.snowAccumulation) != nil {
            snowAccumulationEnabled = defaults.bool(forKey: Keys.snowAccumulation)
        }
        if defaults.object(forKey: Keys.liveWeatherSync) != nil {
            liveWeatherSyncEnabled = defaults.bool(forKey: Keys.liveWeatherSync)
        }
    }

    func applyPreset(_ type: WeatherType, disableLiveSync: Bool = true) {
        let wasRainy = weather.isRainy
        if disableLiveSync && liveWeatherSyncEnabled {
            liveWeatherSyncEnabled = false
        }
        weather = type
        if wasRainy && type == .off {
            rainbowTrigger.send()
        }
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
        case .sakura:
            intensity = 0.6
            wind = 0.25
        case .autumn:
            intensity = 0.55
            wind = 0.22
        case .fireflies:
            intensity = 0.65
            wind = 0.04
        case .meteor:
            intensity = 0.6
            wind = 0.0
        }
    }

    func toggleOnOff() {
        if weather == .off {
            weather = lastActiveWeather
        } else {
            let wasRainy = weather.isRainy
            weather = .off
            if wasRainy {
                rainbowTrigger.send()
            }
        }
    }

    var focusTimeFormatted: String {
        let m = focusRemainingSeconds / 60
        let s = focusRemainingSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }

    func refreshLaunchAtLoginStatus() {
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Best-effort; status refresh reflects actual state
        }
        refreshLaunchAtLoginStatus()
    }
}
