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

enum TownGrowthMode: String, CaseIterable, Identifiable {
    case auto = "自動"
    case quiet = "静か"
    case cozy = "標準"
    case lively = "にぎやか"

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
        static let lightMode = "sw.lightMode"
        static let autoLite = "sw.autoLiteLowPower"
        static let townChat = "sw.townChat"
        static let townDogs = "sw.townDogs"
        static let townCats = "sw.townCats"
        static let townSeasonal = "sw.townSeasonal"
        static let town = "sw.town"
        static let townTimeMode = "sw.townTimeMode"
        static let townGrowthMode = "sw.townGrowthMode"
        static let townGrowthProgress = "sw.townGrowthProgress"
        static let townLastActiveTimestamp = "sw.townLastActiveTimestamp"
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

    /// 軽量モード: 30fps・粒子数半減・窓ガラスの水滴オフ・ウィンドウ走査を間引き(GPU/CPU 負荷を下げる)
    @Published var lightModeEnabled: Bool = false {
        didSet { if !isInitializing { defaults.set(lightModeEnabled, forKey: Keys.lightMode) } }
    }

    /// 低電力モードのときは自動で軽量モードにする
    @Published var autoLiteOnLowPower: Bool = true {
        didSet { if !isInitializing { defaults.set(autoLiteOnLowPower, forKey: Keys.autoLite) } }
    }

    @Published var townChatEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(townChatEnabled, forKey: Keys.townChat) } }
    }

    @Published var townCatsEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(townCatsEnabled, forKey: Keys.townCats) } }
    }

    @Published var townDogsEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(townDogsEnabled, forKey: Keys.townDogs) } }
    }

    /// 季節の行動(落ち葉掃き・お花見)
    @Published var townSeasonalEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(townSeasonalEnabled, forKey: Keys.townSeasonal) } }
    }

    @Published var townEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(townEnabled, forKey: Keys.town) } }
    }

    @Published var townTimeMode: TownTimeMode = .auto {
        didSet { if !isInitializing { defaults.set(townTimeMode.rawValue, forKey: Keys.townTimeMode) } }
    }

    @Published var townGrowthMode: TownGrowthMode = .auto {
        didSet { if !isInitializing { defaults.set(townGrowthMode.rawValue, forKey: Keys.townGrowthMode) } }
    }

    /// 0.0 (静かな町) ... 0.5 (暮らしの街) ... 1.0 (にぎやかな街)
    @Published var townGrowthProgress: Double = 0.45 {
        didSet { if !isInitializing { defaults.set(townGrowthProgress, forKey: Keys.townGrowthProgress) } }
    }

    var effectiveTownVitality: Double {
        switch townGrowthMode {
        case .auto: return townGrowthProgress
        case .quiet: return 0.15
        case .cozy: return 0.50
        case .lively: return 0.92
        }
    }

    var townStageLabel: String {
        let v = effectiveTownVitality
        if v < 0.35 { return "静かな町" }
        if v < 0.72 { return "暮らしの街" }
        return "にぎやかな街"
    }

    @Published var snowAccumulationEnabled: Bool = true {
        didSet { if !isInitializing { defaults.set(snowAccumulationEnabled, forKey: Keys.snowAccumulation) } }
    }

    @Published var liveWeatherSyncEnabled: Bool = false {
        didSet { if !isInitializing { defaults.set(liveWeatherSyncEnabled, forKey: Keys.liveWeatherSync) } }
    }

    @Published var liveWeatherStatus: String = ""
    @Published var launchAtLogin: Bool = false
    @Published var launchAtLoginMessage: String = ""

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
        if defaults.object(forKey: Keys.lightMode) != nil {
            lightModeEnabled = defaults.bool(forKey: Keys.lightMode)
        }
        if defaults.object(forKey: Keys.autoLite) != nil {
            autoLiteOnLowPower = defaults.bool(forKey: Keys.autoLite)
        }
        if defaults.object(forKey: Keys.townChat) != nil {
            townChatEnabled = defaults.bool(forKey: Keys.townChat)
        }
        if defaults.object(forKey: Keys.townCats) != nil {
            townCatsEnabled = defaults.bool(forKey: Keys.townCats)
        }
        if defaults.object(forKey: Keys.townDogs) != nil {
            townDogsEnabled = defaults.bool(forKey: Keys.townDogs)
        }
        if defaults.object(forKey: Keys.townSeasonal) != nil {
            townSeasonalEnabled = defaults.bool(forKey: Keys.townSeasonal)
        }
        if defaults.object(forKey: Keys.town) != nil {
            townEnabled = defaults.bool(forKey: Keys.town)
        }
        if let rawMode = defaults.string(forKey: Keys.townTimeMode), let mode = TownTimeMode(rawValue: rawMode) {
            townTimeMode = mode
        }
        if let rawGrowth = defaults.string(forKey: Keys.townGrowthMode), let gm = TownGrowthMode(rawValue: rawGrowth) {
            townGrowthMode = gm
        }
        if defaults.object(forKey: Keys.townGrowthProgress) != nil {
            townGrowthProgress = max(0.0, min(1.0, defaults.double(forKey: Keys.townGrowthProgress)))
        }
        applyIdleTownSettling()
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
        // 同じ天気を押し直しても、調整済みの強さ・風向きは保つ
        if type == weather { return }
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

    /// 集中完了や利用時間に応じて街を少しずつ育てる
    func addTownGrowth(_ delta: Double) {
        townGrowthProgress = max(0.15, min(1.0, townGrowthProgress + delta))
        defaults.set(Date().timeIntervalSince1970, forKey: Keys.townLastActiveTimestamp)
    }

    /// しばらく使わなかった日は荒廃させず、穏やかに静かな町へ落ち着かせる
    private func applyIdleTownSettling() {
        let now = Date().timeIntervalSince1970
        let last = defaults.double(forKey: Keys.townLastActiveTimestamp)
        if last > 0 {
            let daysAway = (now - last) / 86400.0
            if daysAway >= 3.0 {
                let settle = min(0.35, (daysAway - 2.0) * 0.06)
                townGrowthProgress = max(0.20, townGrowthProgress - settle)
            }
        }
        defaults.set(now, forKey: Keys.townLastActiveTimestamp)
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
            launchAtLoginMessage = ""
        } catch {
            launchAtLoginMessage = "自動起動を変更できませんでした（アプリを /Applications に置くと成功しやすくなります）"
        }
        refreshLaunchAtLoginStatus()
        if enabled && SMAppService.mainApp.status == .requiresApproval {
            launchAtLoginMessage = "システム設定 > 一般 > ログイン項目 で許可してください"
        }
    }
}
