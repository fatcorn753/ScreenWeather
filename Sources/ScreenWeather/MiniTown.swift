import AppKit
import CoreGraphics

enum RoofStyle {
    case flat
    case gabled
    case slopedLeft
    case slopedRight
}

struct TownWindow {
    let col: Int
    let row: Int
    var isLit: Bool
    var warmth: CGFloat   // 0 = warm amber, 1 = soft yellow-white
}

enum ShopKind {
    case cafe
    case bookstore
}

struct TownBuilding {
    let x: CGFloat
    let width: CGFloat
    let height: CGFloat
    let roofStyle: RoofStyle
    let roofHeight: CGFloat
    let shade: CGFloat    // 0.08 ... 0.18 darkness
    let depthLayer: Int   // 0 = background, 1 = foreground
    let cols: Int
    let rows: Int
    var windows: [TownWindow]
    var snowDepth: CGFloat = 0
    // (1) 煙突
    var hasChimney: Bool = false
    var chimneyOffset: CGFloat = 0     // 建物左端からの x
    var smokeTimer: CGFloat = 0
    var smokeFactor: CGFloat = 1
    // (2) 物干し（屋上 or ベランダ）& 干す/取り込む住人
    var hasClothesline: Bool = false
    var isBalconyLaundry: Bool = false
    var balconyY: CGFloat = 0
    var laundryAmount: CGFloat = 1     // 1 = 干してある, 0 = 取り込み済み
    var laundryPersonFade: CGFloat = 0 // 0...1 作業中の住人の表示度
    var laundryIsRetrieving: Bool = false
    var laundryHues: [CGFloat] = []
    var laundrySeed: CGFloat = 0
    // (6) 1階の小さなお店(カフェ / 本屋)
    var hasShop: Bool = false
    var shopKind: ShopKind = .cafe
    var shopAwningHue: CGFloat = 0.02
    var shopDoorOffset: CGFloat = 10
    var shopDoorOpen: CGFloat = 0
    var shopResidentGuests: Int = 1    // 店内でくつろぐ常連客 (0...2)
    var shopCafePhase: CGFloat = 0     // コーヒーを飲む・話すアニメーション位相
    var shopResidentTimer: CGFloat = 20

    var roofTopY: CGFloat {
        height + roofHeight
    }
}

struct StreetLamp {
    let x: CGFloat
    let height: CGFloat
}

struct TownTree {
    let x: CGFloat
    let trunkHeight: CGFloat
    let crownRadius: CGFloat
    var snowDepth: CGFloat = 0
}

struct TownPerson {
    var x: CGFloat
    var direction: CGFloat        // +1 right, -1 left
    var baseSpeed: CGFloat        // pt/s
    var walkPhase: CGFloat
    var height: CGFloat           // 14 ... 18 pt
    var umbrellaHue: CGFloat      // colorful small umbrellas
    var umbrellaOpen: CGFloat     // 0.0 (closed) ... 1.0 (open)
    var umbrellaTilt: CGFloat
    var startledTimer: CGFloat    // brief speed-up on lightning
    var pauseTimer: CGFloat       // occasional brief stop
    var shelteredAmount: CGFloat = 0  // 0...1 when sharing the mouse umbrella
    var heartPhase: CGFloat = 0
    var buildingSnowmanID: UUID? = nil
    var isShoveling: Bool = false
    var shovelPhase: CGFloat = 0
    var shovelDuration: CGFloat = 0
    var didScoopThisCycle: Bool = false

    let id = UUID()
    var standing: Bool = false        // 毎フレーム更新。立ち止まり中の描画用
    var idlePhase: CGFloat = CGFloat.random(in: 0...(2 * .pi))
    var fade: CGFloat = 1             // 電停での乗降フェード
    // (4) 犬
    var hasDog: Bool = false
    var dogX: CGFloat = 0
    var dogPhase: CGFloat = 0
    var dogTail: CGFloat = 0
    var dogHop: CGFloat = 0
    var dogCoat: Int = 0
    // (3) 立ち話
    var chatPartnerID: UUID? = nil
    var chatTimer: CGFloat = 0
    var chatPhase: CGFloat = 0
    var chatRole: CGFloat = 0
    var chatSlotX: CGFloat = 0
    var chatOriginalDirection: CGFloat = 1
    var chatCooldown: CGFloat = 0
    // (3) 電停
    var stopIndex: Int? = nil
    var waitTimer: CGFloat = 0
    var isBoarding: Bool = false
    var boardDelay: CGFloat = 0
    var boardTargetX: CGFloat = 0
    var isRiding: Bool = false
    var isAlighting: Bool = false
    var alightDelay: CGFloat = 0      // 降車時の時間差
    var isOffDuty: Bool = false       // 時間帯(夜/深夜など)でお休み中
    // (5) 落ち葉掃き / お花見
    var isSweeping: Bool = false
    var sweepPhase: CGFloat = 0
    var sweepDuration: CGFloat = 0
    var sweepPileID: UUID? = nil
    var picnicID: UUID? = nil
    var seatX: CGFloat = 0
    var isSitting: Bool = false
    var sitBlend: CGFloat = 0
    // (6) お店への出入り & 買い物紙袋
    var shopBuildingIndex: Int? = nil
    var shopTimer: CGFloat = 0
    var isEnteringShop: Bool = false
    var isInShop: Bool = false
    var isExitingShop: Bool = false
    var bagTimer: CGFloat = 0
    var shopCooldown: CGFloat = 0
    // (7) 雨の日に相合い傘で歩く2人組
    var isCouple: Bool = false
}

struct TownCyclist {
    var x: CGFloat
    var direction: CGFloat        // +1 right, -1 left
    var baseSpeed: CGFloat        // 42 ... 56 pt/s
    var pedalPhase: CGFloat
    var wheelAngle: CGFloat
    var frameHue: CGFloat
    var raincoatHue: CGFloat
    var active: Bool
    var cooldown: CGFloat
}

struct TownSnowman {
    let id: UUID = UUID()
    let x: CGFloat
    var progress: CGFloat         // 0.0 ... 1.0
    var scale: CGFloat            // 0.85 ... 1.15
    var scarfHue: CGFloat
    var isComplete: Bool = false
}

struct TownCar {
    var x: CGFloat
    var direction: CGFloat        // +1 right, -1 left
    var speed: CGFloat
    var length: CGFloat
    var height: CGFloat
    var colorHue: CGFloat
    var isOffDuty: Bool = false
}

struct TownTram {
    var x: CGFloat
    var direction: CGFloat
    var speed: CGFloat
    var length: CGFloat
    var height: CGFloat
    var active: Bool
    var cooldown: CGFloat
    var currentSpeed: CGFloat = 0
    var isDwelling: Bool = false
    var dwellTimer: CGFloat = 0
    var servedStops: Set<Int> = []
}

struct TramStop {
    let x: CGFloat
}

struct SmokePuff {
    var x: CGFloat
    var y: CGFloat
    var vy: CGFloat
    var age: CGFloat
    var life: CGFloat
    var radius: CGFloat
    var peak: CGFloat
    var seed: CGFloat
}

struct LeafPile {
    let id = UUID()
    var x: CGFloat
    var amount: CGFloat
    var isBurning: Bool = false
    var burnTimer: CGFloat = 0
    var smokeTimer: CGFloat = 0
    var glowPhase: CGFloat = CGFloat.random(in: 0...(2 * .pi))
}

struct PicnicSpot {
    let id = UUID()
    var x: CGFloat
    var amount: CGFloat = 0
    var age: CGFloat = 0
    var hue: CGFloat
}

struct TownPuddle {
    let x: CGFloat
    let width: CGFloat
    let hasWarmReflection: Bool
}

struct PuddleRipple {
    let x: CGFloat
    let maxRadius: CGFloat
    var life: CGFloat
    var maxLife: CGFloat
}

final class MiniTownEngine {
    private(set) var size: CGSize = .zero
    private(set) var buildings: [TownBuilding] = []
    private(set) var lamps: [StreetLamp] = []
    private(set) var trees: [TownTree] = []
    private(set) var people: [TownPerson] = []
    private(set) var snowmen: [TownSnowman] = []
    private(set) var cars: [TownCar] = []
    private(set) var cyclists: [TownCyclist] = []
    private(set) var tram = TownTram(x: -120, direction: 1, speed: 52, length: 68, height: 18, active: false, cooldown: 5.0)
    private(set) var stops: [TramStop] = []
    private(set) var smoke: [SmokePuff] = []
    private(set) var leafPiles: [LeafPile] = []
    private(set) var picnics: [PicnicSpot] = []
    private(set) var puddles: [TownPuddle] = []
    private(set) var ripples: [PuddleRipple] = []
    private var puddleAmount: CGFloat = 0
    private var rippleTimer: CGFloat = 0.25
    private var clock: CGFloat = 0
    private var windNow: CGFloat = 0
    private var picnicCooldown: CGFloat = 3.0
    private var dogsVisible = true
    private var celestialVisible = true
    // 建物・木・街灯は変化が少ないのでレイヤーにキャッシュし、変わったときだけ描き直す
    private var staticVersion = 0
    private var staticImage: CGImage?
    private var staticKey = 0

    private var windowToggleTimer: CGFloat = 0
    private var snowmanSpawnCooldown: CGFloat = 4.0
    private var streetClockX: CGFloat = 0
    /// この世界独自の時刻 (0.0 ..< 24.0)。約10分で1日が1周する（初期値 7:15 朝の通勤時間から開始）
    private var worldHour: CGFloat = 7.25
    private var smoothedLighting: TownLighting?
    private var smoothedSkyRGBA: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat)?
    private var smoothedDaylightRim: CGFloat = 1.0

    func resize(to newSize: CGSize) {
        guard newSize.width > 100, newSize.height > 100 else { return }
        if abs(size.width - newSize.width) > 20 || buildings.isEmpty {
            size = newSize
            generateTown(width: newSize.width)
        } else {
            size = newSize
        }
    }

    func notifyLightning() {
        for i in 0..<people.count {
            if CGFloat.random(in: 0...1) < 0.7 {
                people[i].startledTimer = CGFloat.random(in: 1.2...2.6)
                people[i].pauseTimer = 0
            }
        }
    }

    func clearSnow() {
        for i in 0..<buildings.count {
            buildings[i].snowDepth = 0
        }
        for i in 0..<trees.count {
            trees[i].snowDepth = 0
        }
        snowmen.removeAll()
        for i in 0..<people.count {
            people[i].buildingSnowmanID = nil
            people[i].isShoveling = false
        }
    }

    /// Returns roof height at `x` for foreground buildings (used for rain splashes on roofs).
    func roofY(at x: CGFloat) -> CGFloat? {
        for b in buildings where b.depthLayer == 1 {
            if x >= b.x && x <= b.x + b.width {
                switch b.roofStyle {
                case .flat:
                    return b.height
                case .gabled:
                    let mid = b.x + b.width * 0.5
                    let t = 1.0 - abs(x - mid) / (b.width * 0.5)
                    return b.height + b.roofHeight * max(0, t)
                case .slopedLeft:
                    let t = (x - b.x) / b.width
                    return b.height + b.roofHeight * t
                case .slopedRight:
                    let t = 1.0 - (x - b.x) / b.width
                    return b.height + b.roofHeight * t
                }
            }
        }
        return nil
    }

    func step(
        dt: CGFloat,
        settings: WeatherSettingsSnapshot,
        umbrella: UmbrellaState,
        groundSnowHeight: (CGFloat) -> CGFloat,
        onScoopSnow: (CGFloat, CGFloat) -> Void
    ) {
        guard size.width > 0 else { return }
        clock += dt
        if settings.townTimeMode == .world {
            // 1日 = 600秒 (10分) → 実時間25秒で街の1時間
            worldHour += dt * (24.0 / 600.0)
            if worldHour >= 24.0 { worldHour -= 24.0 }
        }
        // ライティングと空の色を目標値へ毎フレーム滑らかに補間（手動切替・天気変化もふわっと遷移）
        let displayH = currentDisplayHour(for: settings.townTimeMode)
        let targetLight = sampleLighting(hour: displayH, weather: settings.weather)
        let targetSky = sampleSkyRGBA(hour: displayH, weather: settings.weather)
        let targetRim = sampleDaylightRim(hour: displayH)
        let blend = min(1.0, dt * 1.8)
        if let cur = smoothedLighting {
            smoothedLighting = TownLighting(
                buildingTintR: cur.buildingTintR + (targetLight.buildingTintR - cur.buildingTintR) * blend,
                buildingTintG: cur.buildingTintG + (targetLight.buildingTintG - cur.buildingTintG) * blend,
                buildingTintB: cur.buildingTintB + (targetLight.buildingTintB - cur.buildingTintB) * blend,
                windowLightAlpha: cur.windowLightAlpha + (targetLight.windowLightAlpha - cur.windowLightAlpha) * blend,
                litWindowFraction: cur.litWindowFraction + (targetLight.litWindowFraction - cur.litWindowFraction) * blend,
                lampGlowAlpha: cur.lampGlowAlpha + (targetLight.lampGlowAlpha - cur.lampGlowAlpha) * blend,
                headlightAlpha: cur.headlightAlpha + (targetLight.headlightAlpha - cur.headlightAlpha) * blend
            )
        } else {
            smoothedLighting = targetLight
        }
        if let curS = smoothedSkyRGBA {
            smoothedSkyRGBA = (
                r: curS.r + (targetSky.r - curS.r) * blend,
                g: curS.g + (targetSky.g - curS.g) * blend,
                b: curS.b + (targetSky.b - curS.b) * blend,
                a: curS.a + (targetSky.a - curS.a) * blend
            )
        } else {
            smoothedSkyRGBA = targetSky
        }
        smoothedDaylightRim += (targetRim - smoothedDaylightRim) * blend
        windNow = settings.wind
        dogsVisible = settings.dogsEnabled
        celestialVisible = settings.celestialEnabled
        let seasonalWeather: WeatherType = settings.seasonalEnabled ? settings.weather : .off

        // 1. Update roof & tree snow accumulation / melting
        let isSnowing = settings.weather.isSnowy && settings.snowAccumulationEnabled
        let snowRate = (settings.weather == .blizzard ? 1.4 : 0.75) * (0.4 + settings.intensity * 0.8)
        let meltRate: CGFloat = settings.weather.isRainy ? 2.8 : 1.2

        for i in 0..<buildings.count {
            if isSnowing {
                buildings[i].snowDepth = min(6.5, buildings[i].snowDepth + snowRate * dt * 0.35)
            } else {
                buildings[i].snowDepth = max(0, buildings[i].snowDepth - meltRate * dt)
            }
        }
        for i in 0..<trees.count {
            if isSnowing {
                trees[i].snowDepth = min(5.0, trees[i].snowDepth + snowRate * dt * 0.35)
            } else {
                trees[i].snowDepth = max(0, trees[i].snowDepth - meltRate * dt)
            }
        }

        // 2. Occasionally toggle a random building window light for living-city feel
        windowToggleTimer -= dt
        if windowToggleTimer <= 0 {
            windowToggleTimer = CGFloat.random(in: 1.5...4.0)
            if let bIdx = buildings.indices.randomElement(), !buildings[bIdx].windows.isEmpty {
                if let wIdx = buildings[bIdx].windows.indices.randomElement() {
                    buildings[bIdx].windows[wIdx].isLit.toggle()
                    staticVersion += 1
                }
            }
        }

        // 3. Update walking pedestrians (24h rhythm + morning/evening rush)
        let profile = dayCycleProfile(for: settings.townTimeMode)
        let activePeopleLimit = max(2, Int(round(CGFloat(people.count) * profile.activePeopleRatio)))
        let wantsUmbrella = settings.weather.isRainy
        let weatherSpeedMult: CGFloat = {
            switch settings.weather {
            case .off, .sakura, .autumn, .fireflies, .meteor: return 0.85
            case .rain: return 1.15
            case .thunderstorm: return 1.45
            case .snow: return 0.92
            case .blizzard: return 1.1
            }
        }() * profile.walkSpeedMult

        for i in 0..<people.count {
            var p = people[i]

            if p.isOffDuty {
                if i < activePeopleLimit {
                    p.isOffDuty = false
                    p.direction = Bool.random() ? 1 : -1
                    p.x = p.direction > 0 ? -18 : size.width + 18
                    if p.hasDog { p.dogX = p.x + p.direction * 10 }
                    p.fade = 1
                } else {
                    people[i] = p
                    continue
                }
            }

            p.standing = false
            p.idlePhase += dt * 1.3
            p.chatCooldown = max(0, p.chatCooldown - dt)
            p.shopCooldown = max(0, p.shopCooldown - dt)
            if p.bagTimer > 0 { p.bagTimer = max(0, p.bagTimer - dt) }
            p.sitBlend += ((p.isSitting ? 1.0 : 0.0) - p.sitBlend) * min(1, dt * 4.0)
            if p.isAlighting {
                if p.alightDelay > 0 {
                    p.alightDelay -= dt
                    p.standing = true
                    people[i] = p
                    continue
                }
                p.fade = min(1, p.fade + dt * 2.0)
                if p.fade >= 1 { p.isAlighting = false }
            }

            // Check if the user is holding the mouse umbrella right over this person!
            let underMouseUmbrella = settings.umbrellaEnabled
                && !p.isRiding && !p.isBoarding && !p.isInShop && !p.isEnteringShop && p.fade > 0.9
                && umbrella.isActive
                && abs(p.x - umbrella.position.x) < (umbrella.radius * 0.95)
                && umbrella.position.y > 10
                && umbrella.position.y < 200

            if underMouseUmbrella {
                p.shelteredAmount = min(1.0, p.shelteredAmount + dt * 4.5)
                p.heartPhase += dt * 3.8
            } else {
                p.shelteredAmount = max(0.0, p.shelteredAmount - dt * 2.5)
            }

            // Close own umbrella when sharing the mouse umbrella, or when not raining
            let targetUmbrellaOpen: CGFloat = (wantsUmbrella && !underMouseUmbrella) ? 1.0 : 0.0
            p.umbrellaOpen += (targetUmbrellaOpen - p.umbrellaOpen) * min(1, dt * 4.5)

            // Tilt umbrella slightly into the wind
            let targetTilt = settings.wind * 0.32 + p.direction * 0.06
            p.umbrellaTilt += (targetTilt - p.umbrellaTilt) * min(1, dt * 5.0)

            if p.startledTimer > 0 {
                p.startledTimer = max(0, p.startledTimer - dt)
            }

            if p.isInShop {
                p.standing = true
                p.fade = 0
                p.shopTimer -= dt
                if p.shopTimer <= 0 {
                    p.isInShop = false
                    p.isExitingShop = true
                    p.bagTimer = CGFloat.random(in: 24...42)
                    p.direction = Bool.random() ? 1 : -1
                    p.shopCooldown = CGFloat.random(in: 35...60)
                }
            } else if p.isEnteringShop {
                p.standing = true
                p.fade = max(0, p.fade - dt * 2.4)
                if let bIdx = p.shopBuildingIndex, buildings.indices.contains(bIdx) {
                    buildings[bIdx].shopDoorOpen = min(1, buildings[bIdx].shopDoorOpen + dt * 6.0)
                }
                if p.fade <= 0 {
                    p.isEnteringShop = false
                    p.isInShop = true
                    p.shopTimer = CGFloat.random(in: 6.5...14.0)
                }
            } else if p.isExitingShop {
                p.standing = true
                p.fade = min(1, p.fade + dt * 2.4)
                if let bIdx = p.shopBuildingIndex, buildings.indices.contains(bIdx) {
                    buildings[bIdx].shopDoorOpen = min(1, buildings[bIdx].shopDoorOpen + dt * 6.0)
                }
                if p.fade >= 1 {
                    p.isExitingShop = false
                    p.shopBuildingIndex = nil
                }
            } else if p.isRiding {
                p.standing = true
            } else if p.isBoarding {
                if !tram.isDwelling {
                    p.isBoarding = false
                    p.stopIndex = nil
                    p.fade = 1
                } else if p.boardDelay > 0 {
                    p.boardDelay -= dt
                    p.standing = true
                } else if abs(p.boardTargetX - p.x) > 1.5 {
                    p.direction = p.boardTargetX > p.x ? 1 : -1
                    p.x += p.direction * 22 * dt
                    p.walkPhase += dt * 6.2
                } else {
                    // ドア付近でフェードアウトして乗車
                    p.standing = true
                    p.fade = max(0, p.fade - dt * 2.2)
                    if p.fade <= 0 {
                        p.isBoarding = false
                        p.isRiding = true
                        p.stopIndex = nil
                    }
                }
            } else if let pid = p.chatPartnerID {
                if let pj = people.firstIndex(where: { $0.id == pid }), people[pj].chatPartnerID == p.id {
                    p.chatTimer -= dt
                    p.chatPhase += dt
                    p.standing = true
                    let dx = p.chatSlotX - p.x
                    if abs(dx) > 0.6 {
                        p.x += (dx > 0 ? 1 : -1) * min(abs(dx), 16 * dt)
                        p.walkPhase += dt * 4.5
                        p.standing = false
                    }
                    if p.chatTimer <= 0 {
                        p.chatPartnerID = nil
                        p.direction = p.chatOriginalDirection
                        p.chatCooldown = 14
                    }
                } else {
                    p.chatPartnerID = nil
                    p.direction = p.chatOriginalDirection
                    p.chatCooldown = 14
                }
            } else if let sIdx = p.stopIndex, stops.indices.contains(sIdx) {
                // 電停で列を作って電車を待つ(朝・夕は最大4〜5人が整列)
                p.waitTimer -= dt
                let mates = people.indices.filter { people[$0].stopIndex == sIdx }
                let k = mates.firstIndex(of: i) ?? 0
                let slot = stops[sIdx].x - 10.5 + CGFloat(k) * 5.6
                if abs(slot - p.x) > 0.9 {
                    p.direction = slot > p.x ? 1 : -1
                    p.x += p.direction * 16 * dt
                    p.walkPhase += dt * 4.5
                } else {
                    p.standing = true
                    if tram.active { p.direction = -tram.direction }
                }
                if p.waitTimer <= 0 || !profile.tramRunning || (!tram.active && tram.cooldown > 22) {
                    p.stopIndex = nil
                }
            } else if p.isSweeping {
                let pileIdx = leafPiles.firstIndex(where: { $0.id == p.sweepPileID })
                p.sweepDuration -= dt
                if seasonalWeather != .autumn || p.sweepDuration <= 0 || pileIdx == nil {
                    p.isSweeping = false
                    p.sweepPileID = nil
                } else {
                    p.standing = true
                    p.sweepPhase += dt * 3.4
                    if p.sweepPhase >= 2 * .pi {
                        p.sweepPhase -= 2 * .pi
                        if let pi = pileIdx { leafPiles[pi].amount = min(1, leafPiles[pi].amount + 0.15) }
                    }
                }
            } else if let pid = p.picnicID {
                if seasonalWeather == .sakura, let spot = picnics.first(where: { $0.id == pid }) {
                    if !p.isSitting {
                        let dx = p.seatX - p.x
                        if abs(dx) > 1.2 {
                            p.direction = dx > 0 ? 1 : -1
                            p.x += p.direction * 24 * dt
                            p.walkPhase += dt * 6.5
                        } else {
                            p.isSitting = true
                            p.direction = p.seatX < spot.x ? 1 : -1
                        }
                    } else {
                        p.standing = true
                    }
                } else {
                    p.picnicID = nil
                    p.isSitting = false
                }
            } else if p.isShoveling {
                let targetX = p.x + p.direction * 9
                let snowHere = groundSnowHeight(targetX)
                p.shovelDuration -= dt
                if snowHere < 2.5 || p.shovelDuration <= 0 || settings.weather.isRainy {
                    p.isShoveling = false
                } else {
                    // Cycle 0 ... 2*pi: scoop at bottom, toss snow upward around pi
                    let prevPhase = p.shovelPhase
                    p.shovelPhase += dt * 6.0
                    if p.shovelPhase >= 2 * .pi {
                        p.shovelPhase -= 2 * .pi
                        p.didScoopThisCycle = false
                    }
                    if !p.didScoopThisCycle && prevPhase < .pi * 0.95 && p.shovelPhase >= .pi * 0.95 {
                        p.didScoopThisCycle = true
                        onScoopSnow(targetX, p.direction)
                    }
                }
            } else if let smID = p.buildingSnowmanID {
                // Actively building a snowman
                if let smIdx = snowmen.firstIndex(where: { $0.id == smID }), !snowmen[smIdx].isComplete && isSnowing {
                    snowmen[smIdx].progress = min(1.0, snowmen[smIdx].progress + dt * 0.22)
                    p.walkPhase += dt * 4.5
                    if snowmen[smIdx].progress >= 1.0 {
                        snowmen[smIdx].isComplete = true
                        p.buildingSnowmanID = nil
                    }
                } else {
                    p.buildingSnowmanID = nil
                }
            } else if p.pauseTimer > 0 {
                p.pauseTimer = max(0, p.pauseTimer - dt)
            } else {
                // Check if snow is deep enough here to start shoveling!
                // 降雪量と釣り合うよう、人数に応じて雪かきの担当を増やす
                let activeShovelers = people.filter { $0.isShoveling }.count
                let maxShovelers = max(3, people.count / 3)
                let snowAhead = groundSnowHeight(p.x + p.direction * 9)
                if !settings.weather.isRainy && snowAhead >= 8.0 && activeShovelers < maxShovelers && CGFloat.random(in: 0...1) < dt * 1.2 {
                    p.isShoveling = true
                    p.shovelPhase = 0
                    p.shovelDuration = CGFloat.random(in: 5.0...10.0)
                    p.didScoopThisCycle = false
                } else if isSnowing && snowmen.count < 4 && snowmanSpawnCooldown <= 0 && p.x > 60 && p.x < size.width - 60 {
                    let tooClose = snowmen.contains(where: { abs($0.x - p.x) < 120 })
                    if !tooClose {
                        let sm = TownSnowman(
                            x: p.x + p.direction * 11,
                            progress: 0.08,
                            scale: CGFloat.random(in: 0.88...1.15),
                            scarfHue: [0.0, 0.08, 0.58, 0.88].randomElement() ?? 0.0
                        )
                        snowmen.append(sm)
                        p.buildingSnowmanID = sm.id
                        snowmanSpawnCooldown = CGFloat.random(in: 6.0...12.0)
                    }
                }

                // 電停で待つ(朝・夕は列を作って並ぶ) / 落ち葉掃き / カフェ入店（相合い傘カップルは散歩を続ける）
                if !p.isCouple && p.buildingSnowmanID == nil && !p.isShoveling && p.sitBlend < 0.2 {
                    if profile.tramRunning, !p.hasDog, !stops.isEmpty, !tram.isDwelling,
                       tram.active || tram.cooldown < 18,
                       let sIdx = stops.firstIndex(where: { abs($0.x - p.x) < 22 }),
                       people.filter({ $0.stopIndex == sIdx }).count < profile.maxQueuePerStop,
                       !(tram.active && (tram.servedStops.contains(sIdx) || (stops[sIdx].x - tram.x) * tram.direction < 0)),
                       CGFloat.random(in: 0...1) < dt * profile.queueJoinRate {
                        p.stopIndex = sIdx
                        p.waitTimer = CGFloat.random(in: 18...32)
                    } else if seasonalWeather == .autumn, !p.hasDog,
                              p.x > 50, p.x < size.width - 50,
                              people.filter({ $0.isSweeping }).count < 2,
                              leafPiles.count < 3,
                              !leafPiles.contains(where: { abs($0.x - (p.x + p.direction * 10)) < 70 }),
                              CGFloat.random(in: 0...1) < dt * 0.3 {
                        let pile = LeafPile(x: p.x + p.direction * 10, amount: 0.12)
                        leafPiles.append(pile)
                        p.isSweeping = true
                        p.sweepPileID = pile.id
                        p.sweepPhase = 0
                        p.sweepDuration = CGFloat.random(in: 9...16)
                    } else if profile.cafeOpen, !p.hasDog, p.bagTimer <= 0, p.shopCooldown <= 0,
                              let bIdx = buildings.indices.first(where: { idx in
                                  let b = buildings[idx]
                                  return b.hasShop && abs((b.x + b.shopDoorOffset) - p.x) < 3.5
                              }),
                              people.filter({ $0.shopBuildingIndex == bIdx }).count < 2,
                              CGFloat.random(in: 0...1) < dt * 0.9 {
                        p.shopBuildingIndex = bIdx
                        p.isEnteringShop = true
                        p.x = buildings[bIdx].x + buildings[bIdx].shopDoorOffset
                    }
                }

                if p.stopIndex != nil || p.isSweeping || p.isEnteringShop {
                    // 状態切り替え直後のフレームは動かない
                    p.standing = true
                } else if p.sitBlend >= 0.2 {
                    p.standing = true
                } else if p.buildingSnowmanID == nil && !p.isShoveling {
                    if !settings.weather.isRainy && CGFloat.random(in: 0...1) < dt * 0.06 {
                        p.pauseTimer = CGFloat.random(in: 1.5...3.5)
                    } else {
                        let rushMult: CGFloat = p.startledTimer > 0 ? 1.55 : 1.0
                        let speed = p.baseSpeed * weatherSpeedMult * rushMult
                        p.x += p.direction * speed * dt
                        p.walkPhase += dt * (speed * 0.28)
                    }
                }
            }

            // Wrap around screen edges smoothly (or rest off-screen when fewer people are out)
            let xBeforeWrap = p.x
            if p.x > size.width + 24 {
                if i >= activePeopleLimit && !p.isRiding && !p.isInShop {
                    p.isOffDuty = true
                } else {
                    p.x = -24
                }
            } else if p.x < -24 {
                if i >= activePeopleLimit && !p.isRiding && !p.isInShop {
                    p.isOffDuty = true
                } else {
                    p.x = size.width + 24
                }
            }
            p.dogX += p.x - xBeforeWrap

            if p.hasDog {
                updateDog(&p, dt: dt, weather: settings.weather)
            }

            people[i] = p
        }

        // 3.2. 立ち話の開始(すれ違う2人が低確率で向かい合う)
        if settings.chatEnabled && people.filter({ $0.chatPartnerID != nil }).count < 4 {
            outer: for i in 0..<people.count {
                for j in (i + 1)..<max(i + 1, people.count) {
                    var a = people[i]
                    var b = people[j]
                    if a.x > b.x { swap(&a, &b) }   // a = 左, b = 右
                    guard a.direction > 0, b.direction < 0, b.x - a.x < 14 else { continue }
                    guard isChatReady(a), isChatReady(b) else { continue }
                    guard CGFloat.random(in: 0...1) < dt * 0.7 else { continue }
                    let li = people[i].x <= people[j].x ? i : j
                    let ri = li == i ? j : i
                    let gap: CGFloat = (people[li].hasDog || people[ri].hasDog) ? 21 : 11
                    let mid = (people[li].x + people[ri].x) * 0.5
                    let duration = CGFloat.random(in: 6.0...10.5)
                    let phase0 = CGFloat.random(in: 0...(2 * .pi))
                    people[li].chatPartnerID = people[ri].id
                    people[ri].chatPartnerID = people[li].id
                    for (idx, role, slot, face) in [(li, CGFloat(0), mid - gap * 0.5, CGFloat(1)),
                                                    (ri, CGFloat(1), mid + gap * 0.5, CGFloat(-1))] {
                        people[idx].chatTimer = duration
                        people[idx].chatPhase = phase0
                        people[idx].chatRole = role
                        people[idx].chatSlotX = slot
                        people[idx].chatOriginalDirection = people[idx].direction
                        people[idx].direction = face
                        people[idx].pauseTimer = 0
                    }
                    break outer
                }
            }
        }

        // 3.3. お花見スポット(桜の日だけ。木の下にレジャーシート)
        updatePicnics(dt: dt, weather: seasonalWeather)

        // 3.4. 落ち葉の山(掃き集め・焼き芋の煙)
        updateLeafPiles(dt: dt, weather: seasonalWeather)

        // 3.45. 屋根の上: 煙突の煙・洗濯物
        updateRooftopLife(dt: dt, settings: settings)

        // 3.48. 雨の日の水たまり＆波紋
        updatePuddles(dt: dt, settings: settings)

        // 3.5. Update snowmen melting & cooldown
        if isSnowing {
            snowmanSpawnCooldown = max(0, snowmanSpawnCooldown - dt)
        } else {
            snowmanSpawnCooldown = 3.0
            var smIdx = snowmen.count - 1
            while smIdx >= 0 {
                snowmen[smIdx].progress -= dt * (settings.weather.isRainy ? 0.28 : 0.12)
                if snowmen[smIdx].progress <= 0.02 {
                    snowmen.remove(at: smIdx)
                }
                smIdx -= 1
            }
        }

        // 4. Update cars & shop doors / cafe guests
        for i in 0..<buildings.count where buildings[i].hasShop {
            let someoneAtDoor = people.contains { ($0.isEnteringShop || $0.isExitingShop) && $0.shopBuildingIndex == i }
            if !someoneAtDoor {
                buildings[i].shopDoorOpen = max(0, buildings[i].shopDoorOpen - dt * 3.5)
            }
            buildings[i].shopCafePhase += dt
            buildings[i].shopResidentTimer -= dt
            if buildings[i].shopResidentTimer <= 0 {
                buildings[i].shopResidentTimer = CGFloat.random(in: 18...36)
                buildings[i].shopResidentGuests = [1, 1, 2, 0].randomElement() ?? 1
            }
        }

        let activeCarLimit = max(1, Int(round(CGFloat(cars.count) * profile.activeCarRatio)))
        for i in 0..<cars.count {
            if cars[i].isOffDuty {
                if i < activeCarLimit {
                    cars[i].isOffDuty = false
                    cars[i].x = cars[i].direction > 0 ? -80 : size.width + 80
                }
                continue
            }
            cars[i].x += cars[i].direction * cars[i].speed * dt
            if cars[i].direction > 0 && cars[i].x > size.width + 90 {
                if i >= activeCarLimit { cars[i].isOffDuty = true } else { cars[i].x = -90 }
            } else if cars[i].direction < 0 && cars[i].x < -90 {
                if i >= activeCarLimit { cars[i].isOffDuty = true } else { cars[i].x = size.width + 90 }
            }
        }

        // 4.5. Update cyclists (active in morning/day/evening, quiet at late night)
        let cyclistSpeedMult: CGFloat = {
            switch settings.weather {
            case .rain, .thunderstorm: return 1.18
            case .blizzard: return 0.72
            case .snow: return 0.85
            default: return 1.0
            }
        }() * profile.walkSpeedMult
        for i in 0..<cyclists.count {
            if cyclists[i].active {
                let speed = cyclists[i].baseSpeed * cyclistSpeedMult
                cyclists[i].x += cyclists[i].direction * speed * dt
                cyclists[i].pedalPhase += dt * (speed * 0.17)
                cyclists[i].wheelAngle += cyclists[i].direction * dt * (speed / 3.4)
                if (cyclists[i].direction > 0 && cyclists[i].x > size.width + 40)
                    || (cyclists[i].direction < 0 && cyclists[i].x < -40) {
                    cyclists[i].active = false
                    cyclists[i].cooldown = CGFloat.random(in: profile.cyclistCooldownRange)
                }
            } else if profile.cyclistsEnabled {
                cyclists[i].cooldown -= dt
                if cyclists[i].cooldown <= 0 {
                    cyclists[i].active = true
                    cyclists[i].direction = Bool.random() ? 1 : -1
                    cyclists[i].x = cyclists[i].direction > 0 ? -32 : size.width + 32
                    cyclists[i].baseSpeed = CGFloat.random(in: 42...56)
                }
            }
        }

        // 5. Update occasional streetcar / tram (朝・夕は高頻度、深夜は終電でお休み)
        if tram.active {
            if tram.isDwelling {
                tram.currentSpeed = 0
                tram.dwellTimer -= dt
                let busy = people.contains { $0.isBoarding || $0.isAlighting }
                if tram.dwellTimer <= 0 && !busy {
                    tram.isDwelling = false
                }
            } else {
                var target = tram.speed
                for (idx, stop) in stops.enumerated() where !tram.servedStops.contains(idx) {
                    let d = (stop.x - tram.x) * tram.direction
                    if d > -1.5 && d < 80 {
                        target = min(target, max(6, tram.speed * d / 80))
                        if d <= 1.5 {
                            beginDwell(at: idx, timeMode: settings.townTimeMode)
                            break
                        }
                    }
                }
                if !tram.isDwelling {
                    if tram.currentSpeed < target {
                        tram.currentSpeed = min(target, tram.currentSpeed + 24 * dt)
                    } else {
                        tram.currentSpeed = target
                    }
                    tram.x += tram.direction * tram.currentSpeed * dt
                }
            }
            if (tram.direction > 0 && tram.x > size.width + tram.length + 40)
                || (tram.direction < 0 && tram.x < -tram.length - 40) {
                tram.active = false
                tram.cooldown = CGFloat.random(in: profile.tramCooldownRange)
                releaseRiders()
            }
        } else if profile.tramRunning {
            tram.cooldown -= dt
            if tram.cooldown <= 0 {
                tram.active = true
                tram.direction = Bool.random() ? 1 : -1
                tram.x = tram.direction > 0 ? -tram.length - 20 : size.width + tram.length + 20
                tram.speed = CGFloat.random(in: 48...64)
                tram.currentSpeed = tram.speed
                tram.isDwelling = false
                tram.servedStops = []
            }
        }
    }

    // MARK: - 暮らしの動き(1日の流れ・煙突・洗濯物・立ち話・電停・犬・季節行事)

    private struct DayCycleProfile {
        let activePeopleRatio: CGFloat
        let walkSpeedMult: CGFloat
        let activeCarRatio: CGFloat
        let cyclistsEnabled: Bool
        let cyclistCooldownRange: ClosedRange<CGFloat>
        let tramRunning: Bool
        let tramCooldownRange: ClosedRange<CGFloat>
        let maxQueuePerStop: Int
        let queueJoinRate: CGFloat
        let cafeOpen: Bool
        let laundryAllowed: Bool
    }

    private func resolvedMode(_ mode: TownTimeMode) -> TownTimeMode {
        let hour: CGFloat
        switch mode {
        case .world:
            hour = worldHour
        case .real:
            let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
            hour = CGFloat(comps.hour ?? 12) + CGFloat(comps.minute ?? 0) / 60.0
        default:
            return mode
        }
        if hour >= 6 && hour < 9 { return .morning }
        if hour >= 9 && hour < 16 { return .day }
        if hour >= 16 && hour < 19 { return .evening }
        if hour >= 19 && hour < 23 { return .night }
        return .lateNight
    }

    private func dayCycleProfile(for mode: TownTimeMode) -> DayCycleProfile {
        switch resolvedMode(mode) {
        case .morning:
            // 通勤・通学ラッシュ: 人・車・自転車が多く、電停に乗車の列ができる
            return DayCycleProfile(
                activePeopleRatio: 1.0, walkSpeedMult: 1.16,
                activeCarRatio: 1.0,
                cyclistsEnabled: true, cyclistCooldownRange: 2.5...7.0,
                tramRunning: true, tramCooldownRange: 6.0...12.0,
                maxQueuePerStop: 5, queueJoinRate: 2.6,
                cafeOpen: true, laundryAllowed: true
            )
        case .day:
            return DayCycleProfile(
                activePeopleRatio: 0.72, walkSpeedMult: 1.0,
                activeCarRatio: 0.65,
                cyclistsEnabled: true, cyclistCooldownRange: 6.0...14.0,
                tramRunning: true, tramCooldownRange: 13.0...22.0,
                maxQueuePerStop: 2, queueJoinRate: 0.8,
                cafeOpen: true, laundryAllowed: true
            )
        case .evening:
            // 帰宅ラッシュ: 乗る人はほとんどおらず、電車から降りてくる人が多い。洗濯物は取り込まれる
            return DayCycleProfile(
                activePeopleRatio: 0.95, walkSpeedMult: 1.10,
                activeCarRatio: 0.92,
                cyclistsEnabled: true, cyclistCooldownRange: 3.5...9.0,
                tramRunning: true, tramCooldownRange: 7.5...13.0,
                maxQueuePerStop: 1, queueJoinRate: 0.22,
                cafeOpen: true, laundryAllowed: false
            )
        case .night, .world, .real:
            return DayCycleProfile(
                activePeopleRatio: 0.55, walkSpeedMult: 0.95,
                activeCarRatio: 0.50,
                cyclistsEnabled: true, cyclistCooldownRange: 9.0...18.0,
                tramRunning: true, tramCooldownRange: 16.0...26.0,
                maxQueuePerStop: 2, queueJoinRate: 0.55,
                cafeOpen: true, laundryAllowed: false
            )
        case .lateNight:
            // 深夜: カフェ閉店・終電でお休み・人通りはごくわずか
            return DayCycleProfile(
                activePeopleRatio: 0.18, walkSpeedMult: 0.86,
                activeCarRatio: 0.22,
                cyclistsEnabled: false, cyclistCooldownRange: 20.0...40.0,
                tramRunning: false, tramCooldownRange: 30.0...60.0,
                maxQueuePerStop: 0, queueJoinRate: 0,
                cafeOpen: false, laundryAllowed: false
            )
        }
    }

    private func isChatReady(_ p: TownPerson) -> Bool {
        !p.isCouple && !p.isOffDuty
            && p.chatPartnerID == nil && p.chatCooldown <= 0
            && !p.isShoveling && p.buildingSnowmanID == nil && p.pauseTimer <= 0
            && p.shelteredAmount < 0.05 && p.stopIndex == nil
            && !p.isRiding && !p.isBoarding && !p.isAlighting
            && !p.isSweeping && p.picnicID == nil && p.sitBlend < 0.05
            && p.fade >= 1 && p.x > 20 && p.x < size.width - 20
    }

    /// 犬: 飼い主の少し前をトコトコ歩く。雪ではピョンピョン、雨は飼い主の近くを早足、立ち話中は尻尾ブンブン。
    private func updateDog(_ p: inout TownPerson, dt: CGFloat, weather: WeatherType) {
        let rainy = weather.isRainy
        let snowy = weather.isSnowy
        let chatting = p.chatPartnerID != nil
        let offset: CGFloat = chatting ? 7.5 : (rainy ? 6.5 : (p.standing ? 9 : 12))
        let target = p.x + p.direction * offset
        p.dogX += (target - p.dogX) * min(1, dt * (rainy ? 7 : 5))

        let ownerMoving = !p.standing
        if ownerMoving {
            p.dogPhase += dt * (rainy ? 15 : (snowy ? 11 : 9.5))
        }
        p.dogTail += dt * (chatting ? 17 : (snowy ? 13 : 8.5))
        if chatting {
            p.dogHop += dt * 4.2
        } else if snowy && ownerMoving {
            p.dogHop += dt * 8.5
        }
    }

    private func beginDwell(at idx: Int, timeMode: TownTimeMode) {
        let resolved = resolvedMode(timeMode)
        let isEveningRush = (resolved == .evening)
        tram.isDwelling = true
        tram.currentSpeed = 0
        tram.x = stops[idx].x
        tram.dwellTimer = isEveningRush ? CGFloat.random(in: 5.0...7.0) : CGFloat.random(in: 4.5...6.5)
        tram.servedStops.insert(idx)

        // 1. 乗車中の人が降車
        var alighted = 0
        for i in 0..<people.count where people[i].isRiding {
            guard isEveningRush || CGFloat.random(in: 0...1) < 0.6 else { continue }
            people[i].isRiding = false
            people[i].isAlighting = true
            people[i].alightDelay = CGFloat(alighted) * 0.42
            people[i].fade = 0
            people[i].x = tram.x + (alighted % 2 == 0 ? -14 : 14)
            people[i].direction = Bool.random() ? 1 : -1
            people[i].stopIndex = nil
            alighted += 1
        }

        // 2. 夕方の帰宅ラッシュは、電車からさらに3〜4人が時間差でぞろぞろ降りてくる！
        if isEveningRush {
            let targetAlight = Int.random(in: 3...4)
            if alighted < targetAlight {
                let candidates = people.indices.filter { i in
                    let p = people[i]
                    if p.isOffDuty { return true }
                    return !p.hasDog && !p.isRiding && !p.isBoarding && !p.isAlighting
                        && !p.isInShop && !p.isEnteringShop && !p.isExitingShop
                        && p.chatPartnerID == nil && p.stopIndex == nil
                        && !p.isShoveling && !p.isSweeping && p.picnicID == nil
                        && (p.x < 45 || p.x > size.width - 45)
                }.shuffled()
                for i in candidates {
                    guard alighted < targetAlight else { break }
                    people[i].isOffDuty = false
                    people[i].isAlighting = true
                    people[i].alightDelay = 0.35 + CGFloat(alighted) * 0.48
                    people[i].fade = 0
                    people[i].x = tram.x + (alighted % 2 == 0 ? -14 : 14)
                    people[i].direction = (alighted % 2 == 0) ? -1 : 1
                    people[i].stopIndex = nil
                    alighted += 1
                }
            }
        }

        // 3. 乗車（朝の通勤ラッシュは並んだ列が順番に乗り込む）
        var k = 0
        for i in 0..<people.count where people[i].stopIndex == idx && !people[i].isBoarding && !people[i].isRiding {
            people[i].isBoarding = true
            people[i].boardDelay = 0.6 + CGFloat(k) * 0.65
            people[i].boardTargetX = tram.x + (k % 2 == 0 ? -14 : 14)
            k += 1
        }
    }

    /// 電車が画面外へ出たら、残りの乗客は別の場所で降りたことにして戻す。
    private func releaseRiders() {
        for i in 0..<people.count where people[i].isRiding {
            people[i].isRiding = false
            people[i].isAlighting = true
            people[i].fade = 0
            people[i].x = stops.randomElement()?.x ?? CGFloat.random(in: 40...max(41, size.width - 40))
            people[i].direction = Bool.random() ? 1 : -1
        }
    }

    private func updatePicnics(dt: CGFloat, weather: WeatherType) {
        let sakura = weather == .sakura
        picnicCooldown = max(0, picnicCooldown - dt)

        for si in stride(from: picnics.count - 1, through: 0, by: -1) {
            var spot = picnics[si]
            spot.age += dt
            let id = spot.id
            let someoneNear = people.contains { $0.picnicID == id && abs($0.x - $0.seatX) < 14 }
            let someoneSeated = people.contains { $0.picnicID == id && $0.isSitting }
            if sakura && (someoneNear || someoneSeated) {
                spot.amount = min(1, spot.amount + dt * 1.2)
            } else if !sakura {
                spot.amount = max(0, spot.amount - dt * 0.9)
            }
            let expired = (sakura && spot.age > 45 && !someoneSeated) || (!sakura && spot.amount <= 0)
            if expired {
                picnics.remove(at: si)
            } else {
                picnics[si] = spot
            }
        }

        let maxSpots = size.width > 900 ? 2 : 1
        guard sakura, picnicCooldown <= 0, picnics.count < maxSpots, !trees.isEmpty else { return }
        let candidates = trees.filter { $0.x > 60 && $0.x < size.width - 60 }
        guard let tree = candidates.randomElement() else { picnicCooldown = 8; return }
        let side: CGFloat = Bool.random() ? 1 : -1
        let cx = tree.x + side * max(13, tree.crownRadius * 0.6 + 4)
        guard !picnics.contains(where: { abs($0.x - cx) < 60 }) else { picnicCooldown = 8; return }

        let wantCount = Bool.random() ? 2 : 1
        let free = people.indices
            .filter { idx in
                let q = people[idx]
                return !q.hasDog && isChatReady(q) && q.pauseTimer <= 0
            }
            .sorted { abs(people[$0].x - cx) < abs(people[$1].x - cx) }
        guard !free.isEmpty else { picnicCooldown = 6; return }

        let spot = PicnicSpot(x: cx, hue: [0.0, 0.03, 0.58, 0.95].randomElement() ?? 0.0)
        picnics.append(spot)
        for (n, idx) in free.prefix(wantCount).enumerated() {
            people[idx].picnicID = spot.id
            people[idx].seatX = cx + (n == 0 ? -5.5 : 5.5)
            people[idx].isSitting = false
        }
        picnicCooldown = CGFloat.random(in: 10...18)
    }

    private func updateLeafPiles(dt: CGFloat, weather: WeatherType) {
        let autumn = weather == .autumn
        for i in stride(from: leafPiles.count - 1, through: 0, by: -1) {
            var pile = leafPiles[i]
            pile.glowPhase += dt * 5.0

            if !autumn {
                pile.isBurning = false
                pile.amount -= dt * 0.12
                if pile.amount <= 0.02 {
                    leafPiles.remove(at: i)
                    continue
                }
            } else if pile.isBurning {
                pile.burnTimer -= dt
                pile.amount = max(0.5, pile.amount - dt * 0.012)
                pile.smokeTimer -= dt
                if pile.smokeTimer <= 0 {
                    pile.smokeTimer = CGFloat.random(in: 0.5...0.85)
                    if smoke.count < 160 {
                        smoke.append(SmokePuff(
                            x: pile.x + CGFloat.random(in: -1.5...1.5),
                            y: 4.5 * pile.amount + 3,
                            vy: CGFloat.random(in: 7...10),
                            age: 0,
                            life: CGFloat.random(in: 3.2...4.6),
                            radius: 1.6,
                            peak: 0.26,
                            seed: CGFloat.random(in: 0...(2 * .pi))
                        ))
                    }
                }
                if pile.burnTimer <= 0 { pile.isBurning = false }
            } else if pile.amount >= 0.85
                        && !people.contains(where: { $0.sweepPileID == pile.id })   // 掃いている最中は燃やさない
                        && CGFloat.random(in: 0...1) < dt * 0.12 {
                pile.isBurning = true
                pile.burnTimer = CGFloat.random(in: 14...22)
            }
            leafPiles[i] = pile
        }
    }

    private func updateRooftopLife(dt: CGFloat, settings: WeatherSettingsSnapshot) {
        let weather = settings.weather
        let mode = resolvedMode(settings.townTimeMode)

        // 煙の量: 雪・夜・夕方で増える。昼の晴れは控えめ
        var rate: CGFloat
        switch weather {
        case .snow: rate = 3.2
        case .blizzard: rate = 4.0
        case .rain, .thunderstorm: rate = 1.5
        default: rate = 0.35
        }
        if mode == .night || mode == .lateNight { rate = max(rate, 2.4) }
        else if mode == .evening || mode == .morning { rate = max(rate, 1.8) }
        let peak: CGFloat = rate > 1.0 ? 0.34 : 0.2

        let profile = dayCycleProfile(for: settings.townTimeMode)
        let hungTarget: CGFloat = (weather.isRainy || weather.isSnowy || !profile.laundryAllowed) ? 0 : 1

        for i in 0..<buildings.count {
            if buildings[i].hasChimney {
                buildings[i].smokeTimer -= dt
                if buildings[i].smokeTimer <= 0 && smoke.count < 160 {
                    let b = buildings[i]
                    let topY = buildingRoofY(b, at: b.x + b.chimneyOffset) + 7.5
                    smoke.append(SmokePuff(
                        x: b.x + b.chimneyOffset + CGFloat.random(in: -0.6...0.6),
                        y: topY,
                        vy: CGFloat.random(in: 7...11),
                        age: 0,
                        life: CGFloat.random(in: 3.6...5.6),
                        radius: 1.7,
                        peak: peak,
                        seed: CGFloat.random(in: 0...(2 * .pi))
                    ))
                    buildings[i].smokeTimer = CGFloat.random(in: 0.75...1.25) / (rate * buildings[i].smokeFactor)
                }
            }
            if buildings[i].hasClothesline {
                let cur = buildings[i].laundryAmount
                if hungTarget < cur {
                    // 雨・雪・夕方になったら住人が出てきて慌てて取り込む
                    buildings[i].laundryIsRetrieving = true
                    buildings[i].laundryPersonFade = min(1, buildings[i].laundryPersonFade + dt * 5.0)
                    buildings[i].laundryAmount = max(0, cur - dt * 0.55)
                } else if hungTarget > cur {
                    // 朝・晴れになったら住人が出てきて丁寧に干す
                    buildings[i].laundryIsRetrieving = false
                    buildings[i].laundryPersonFade = min(1, buildings[i].laundryPersonFade + dt * 3.5)
                    buildings[i].laundryAmount = min(1, cur + dt * 0.28)
                } else {
                    // 作業完了したら部屋へ戻る
                    buildings[i].laundryPersonFade = max(0, buildings[i].laundryPersonFade - dt * 2.5)
                }
            }
        }

        // 煙の更新(風向きに合わせて横へ流れ、薄く消える)
        for k in stride(from: smoke.count - 1, through: 0, by: -1) {
            var sp = smoke[k]
            sp.age += dt
            if sp.age >= sp.life {
                smoke.remove(at: k)
                continue
            }
            let t = sp.age / sp.life
            sp.vy = max(2.5, sp.vy - dt * 1.4)
            sp.y += sp.vy * dt
            sp.x += (windNow * 20 * (0.25 + t) + sin(sp.age * 1.8 + sp.seed) * 2.6) * dt
            sp.radius = 1.7 + t * 3.6
            smoke[k] = sp
        }
    }

    private func updatePuddles(dt: CGFloat, settings: WeatherSettingsSnapshot) {
        let isRainy = settings.weather.isRainy
        if isRainy {
            puddleAmount = min(1.0, puddleAmount + dt * (0.14 + settings.intensity * 0.16))
        } else {
            puddleAmount = max(0.0, puddleAmount - dt * (settings.weather.isSnowy ? 0.22 : 0.08))
        }

        // 雨粒が水たまりに落ちて波紋を生む
        if isRainy && puddleAmount > 0.2 && !puddles.isEmpty {
            rippleTimer -= dt * (0.7 + settings.intensity * 1.4)
            if rippleTimer <= 0 {
                rippleTimer = CGFloat.random(in: 0.16...0.45)
                if let p = puddles.randomElement(), ripples.count < 28 {
                    let rx = p.x + CGFloat.random(in: -(p.width * 0.38)...(p.width * 0.38))
                    ripples.append(PuddleRipple(
                        x: rx,
                        maxRadius: CGFloat.random(in: 4.5...8.5),
                        life: 0,
                        maxLife: CGFloat.random(in: 0.55...0.95)
                    ))
                }
            }
        }

        // 歩行者が水たまりを踏んだときも小さな波紋
        if puddleAmount > 0.35 && !puddles.isEmpty && ripples.count < 28 {
            for person in people where !person.isOffDuty && !person.standing && !person.isRiding && !person.isInShop {
                if CGFloat.random(in: 0...1) < dt * 2.2 {
                    if let p = puddles.first(where: { abs($0.x - person.x) < $0.width * 0.42 }) {
                        ripples.append(PuddleRipple(
                            x: max(p.x - p.width * 0.4, min(p.x + p.width * 0.4, person.x)),
                            maxRadius: 5.5,
                            life: 0,
                            maxLife: 0.55
                        ))
                    }
                }
            }
        }

        for i in stride(from: ripples.count - 1, through: 0, by: -1) {
            ripples[i].life += dt
            if ripples[i].life >= ripples[i].maxLife {
                ripples.remove(at: i)
            }
        }
    }

    // MARK: - Procedural Town Generation

    private func generateTown(width: CGFloat) {
        staticVersion += 1
        buildings.removeAll()
        lamps.removeAll()
        trees.removeAll()
        people.removeAll()
        snowmen.removeAll()
        cars.removeAll()
        cyclists.removeAll()
        stops.removeAll()
        smoke.removeAll()
        leafPiles.removeAll()
        picnics.removeAll()
        puddles.removeAll()
        ripples.removeAll()
        tram = TownTram(x: -120, direction: 1, speed: 52, length: 68, height: 18, active: false, cooldown: 5.0)

        // Background skyline layer (softer, slightly taller silhouettes)
        var x: CGFloat = -10
        while x < width + 20 {
            let w = CGFloat.random(in: 42...88)
            let h = CGFloat.random(in: 54...108)
            let style: RoofStyle = Bool.random() ? .flat : (Bool.random() ? .slopedLeft : .slopedRight)
            let roofH: CGFloat = style == .flat ? 0 : CGFloat.random(in: 8...18)
            buildings.append(makeBuilding(
                x: x, width: w, height: h,
                roofStyle: style, roofHeight: roofH,
                shade: CGFloat.random(in: 0.14...0.20),
                depthLayer: 0
            ))
            x += w + CGFloat.random(in: 4...22)
        }

        // Foreground cozy houses, shops & apartments with gaps for trees and lamps
        x = CGFloat.random(in: 8...28)
        while x < width - 20 {
            let roll = CGFloat.random(in: 0...1)
            if roll < 0.22 {
                // Small park gap with tree & street lamp
                let treeX = x + CGFloat.random(in: 14...28)
                trees.append(TownTree(
                    x: treeX,
                    trunkHeight: CGFloat.random(in: 14...22),
                    crownRadius: CGFloat.random(in: 12...19)
                ))
                x += CGFloat.random(in: 46...68)
            } else {
                let w = CGFloat.random(in: 38...78)
                let h = CGFloat.random(in: 32...74)
                let styles: [RoofStyle] = [.gabled, .gabled, .flat, .slopedLeft, .slopedRight]
                let style = styles.randomElement() ?? .gabled
                let roofH: CGFloat = style == .flat ? 0 : (style == .gabled ? CGFloat.random(in: 14...24) : CGFloat.random(in: 8...14))
                buildings.append(makeBuilding(
                    x: x, width: w, height: h,
                    roofStyle: style, roofHeight: roofH,
                    shade: CGFloat.random(in: 0.08...0.13),
                    depthLayer: 1
                ))
                x += w + CGFloat.random(in: 6...24)
            }
        }

        // 煙突(三角屋根の一部)・屋上物干し(平屋根の一部)・ベランダ物干し(中層階の一部)
        let laundryHues: [CGFloat] = [0.02, 0.09, 0.14, 0.33, 0.56, 0.62, 0.88, 0.96]
        var balconyCount = 0
        for i in buildings.indices where buildings[i].depthLayer == 1 {
            let b = buildings[i]
            if b.roofStyle == .gabled && b.width >= 40 && CGFloat.random(in: 0...1) < 0.6 {
                let side: CGFloat = Bool.random() ? 1 : -1
                buildings[i].hasChimney = true
                buildings[i].chimneyOffset = b.width * (0.5 + side * CGFloat.random(in: 0.2...0.3))
                buildings[i].smokeFactor = CGFloat.random(in: 0.6...1.2)
                buildings[i].smokeTimer = CGFloat.random(in: 0...2)
            } else if b.roofStyle == .flat && b.width >= 44 && CGFloat.random(in: 0...1) < 0.55 {
                buildings[i].hasClothesline = true
                buildings[i].isBalconyLaundry = false
                buildings[i].laundryHues = (0..<4).map { _ in laundryHues.randomElement() ?? 0.02 }
                buildings[i].laundrySeed = CGFloat.random(in: 0...(2 * .pi))
            }

            // 屋上物干しがない中〜高層の建物にベランダ物干しを2〜3軒配置
            if !buildings[i].hasClothesline && b.height >= 44 && b.width >= 42 && balconyCount < 3 && CGFloat.random(in: 0...1) < 0.45 {
                buildings[i].hasClothesline = true
                buildings[i].isBalconyLaundry = true
                buildings[i].balconyY = max(22, min(b.height - 16, b.height * 0.52))
                buildings[i].laundryHues = (0..<4).map { _ in laundryHues.randomElement() ?? 0.56 }
                buildings[i].laundrySeed = CGFloat.random(in: 0...(2 * .pi))
                balconyCount += 1
            }
        }

        // 1階の小さなお店(カフェ1軒 + 本屋さん1軒)
        let shopCandidates = buildings.indices.filter { idx in
            let b = buildings[idx]
            return b.depthLayer == 1 && b.width >= 48 && b.height >= 36 && b.x > 40 && (b.x + b.width) < (width - 40)
        }.shuffled()
        let awningHues: [CGFloat] = [0.02, 0.38] // カフェ: レンガ赤系 / 本屋: 落ち着いた深緑系
        var placedShopXs: [CGFloat] = []
        for idx in shopCandidates {
            guard placedShopXs.count < 2 else { break }
            let cx = buildings[idx].x + buildings[idx].width * 0.5
            if placedShopXs.contains(where: { abs($0 - cx) < 170 }) { continue }
            let isBookstore = (placedShopXs.count == 1)
            buildings[idx].hasShop = true
            buildings[idx].shopKind = isBookstore ? .bookstore : .cafe
            buildings[idx].shopAwningHue = awningHues[placedShopXs.count % awningHues.count]
            buildings[idx].shopDoorOffset = buildings[idx].width - 10.5
            buildings[idx].shopResidentGuests = isBookstore ? 1 : 2
            buildings[idx].shopCafePhase = CGFloat.random(in: 0...(2 * .pi))
            buildings[idx].shopResidentTimer = CGFloat.random(in: 18...34)
            placedShopXs.append(cx)
        }

        // 路面電車の電停(1〜2か所、木やカフェのドアと重ならない位置に調整)
        if width > 520 {
            let preferred: [CGFloat] = width > 900 ? [width * 0.30, width * 0.72] : [width * 0.36]
            for baseX in preferred {
                var sx = baseX
                for _ in 0..<4 {
                    var nudged = false
                    for tree in trees where abs(tree.x - sx) < 30 {
                        sx += (sx < width * 0.5 ? 34 : -34)
                        nudged = true
                    }
                    for b in buildings where b.hasShop && abs((b.x + b.shopDoorOffset) - sx) < 34 {
                        sx += (sx < width * 0.5 ? 38 : -38)
                        nudged = true
                    }
                    if !nudged { break }
                }
                sx = max(54, min(width - 54, sx))
                if !stops.contains(where: { abs($0.x - sx) < 160 }) {
                    stops.append(TramStop(x: sx))
                }
            }
        }

        // 街角のレトロなポール時計(木・電停・カフェのドアと重ならない位置に1基)
        var clkX = width * 0.52
        for _ in 0..<5 {
            var nudged = false
            for stop in stops where abs(stop.x - clkX) < 46 { clkX += 48; nudged = true }
            for tree in trees where abs(tree.x - clkX) < 28 { clkX += 32; nudged = true }
            for b in buildings where b.hasShop && abs((b.x + b.shopDoorOffset) - clkX) < 28 { clkX += 32; nudged = true }
            if !nudged { break }
        }
        streetClockX = max(55, min(width - 55, clkX))

        // Street lamps spaced nicely along the sidewalk (avoid crowding stops/clock/trees)
        var lx: CGFloat = CGFloat.random(in: 65...110)
        while lx < width - 55 {
            let crowded = stops.contains(where: { abs($0.x - lx) < 34 })
                || abs(streetClockX - lx) < 28
                || trees.contains(where: { abs($0.x - lx) < 18 })
            if !crowded {
                lamps.append(StreetLamp(x: lx, height: CGFloat.random(in: 32...38)))
            }
            lx += CGFloat.random(in: 160...235)
        }

        // 雨の日の水たまり候補（2〜3か所、街灯やカフェの近くには温かい反射が付く）
        let puddleCount = width > 900 ? 3 : 2
        for idx in 0..<puddleCount {
            let base = width * (CGFloat(idx) + 0.5) / CGFloat(puddleCount)
            let px = max(60, min(width - 60, base + CGFloat.random(in: -70...70)))
            let nearLight = lamps.contains(where: { abs($0.x - px) < 55 })
                || buildings.contains(where: { $0.hasShop && abs(($0.x + $0.width * 0.5) - px) < 55 })
            puddles.append(TownPuddle(
                x: px,
                width: CGFloat.random(in: 28...44),
                hasWarmReflection: nearLight
            ))
        }

        // Mini pedestrians (朝・夕のラッシュも余裕を持って表現できる人数プール)
        let personCount = max(7, min(16, Int(width / 135)))
        let dogOwnerIndices = Set((0..<personCount).shuffled().prefix(personCount >= 8 ? 2 : 1))
        let coupleIndex = (0..<personCount).first(where: { !dogOwnerIndices.contains($0) })
        let umbrellaHues: [CGFloat] = [0.02, 0.09, 0.14, 0.56, 0.62, 0.88, 0.96]
        for idx in 0..<personCount {
            let dir: CGFloat = Bool.random() ? 1 : -1
            let px = CGFloat.random(in: 0...width)
            var person = TownPerson(
                x: px,
                direction: dir,
                baseSpeed: CGFloat.random(in: 18...32),
                walkPhase: CGFloat.random(in: 0...(2 * .pi)),
                height: CGFloat.random(in: 14.5...18.0),
                umbrellaHue: umbrellaHues.randomElement() ?? 0.58,
                umbrellaOpen: 0,
                umbrellaTilt: 0,
                startledTimer: 0,
                pauseTimer: 0
            )
            if dogOwnerIndices.contains(idx) {
                person.hasDog = true
                person.dogX = px + dir * 12
                person.dogCoat = Int.random(in: 0...2)
                person.dogPhase = CGFloat.random(in: 0...(2 * .pi))
            } else if idx == coupleIndex {
                person.isCouple = true
                person.baseSpeed = CGFloat.random(in: 17...23)
            }
            people.append(person)
        }

        // Miniature cars along the bottom road (朝・夕ラッシュ用に最大5台プール)
        let carCount = max(3, min(5, Int(width / 340)))
        let carHues: [CGFloat] = [0.02, 0.58, 0.12, 0.35, 0.78]
        for idx in 0..<carCount {
            let dir: CGFloat = idx % 2 == 0 ? 1 : -1
            cars.append(TownCar(
                x: CGFloat.random(in: 0...width),
                direction: dir,
                speed: CGFloat.random(in: 62...96),
                length: CGFloat.random(in: 24...30),
                height: CGFloat.random(in: 9.5...11.5),
                colorHue: carHues[idx % carHues.count]
            ))
        }

        // Cyclists gliding past on the street
        let cyclistCount = width > 900 ? 2 : 1
        let bikeHues: [CGFloat] = [0.56, 0.04, 0.38, 0.11]
        let coatHues: [CGFloat] = [0.13, 0.55, 0.04] // マスタード黄・淡ブルー・赤系レインコート
        for idx in 0..<cyclistCount {
            let dir: CGFloat = idx % 2 == 0 ? 1 : -1
            cyclists.append(TownCyclist(
                x: idx == 0 ? CGFloat.random(in: width * 0.15 ... width * 0.85) : (dir > 0 ? -36 : width + 36),
                direction: dir,
                baseSpeed: CGFloat.random(in: 42...56),
                pedalPhase: CGFloat.random(in: 0...(2 * .pi)),
                wheelAngle: 0,
                frameHue: bikeHues[idx % bikeHues.count],
                raincoatHue: coatHues[idx % coatHues.count],
                active: idx == 0,
                cooldown: idx == 0 ? 0 : CGFloat.random(in: 4.0...10.0)
            ))
        }
    }

    private func buildingRoofY(_ b: TownBuilding, at x: CGFloat) -> CGFloat {
        let clampedX = max(b.x, min(b.x + b.width, x))
        switch b.roofStyle {
        case .flat:
            return b.height
        case .gabled:
            let mid = b.x + b.width * 0.5
            let t = 1.0 - abs(clampedX - mid) / max(1, b.width * 0.5)
            return b.height + b.roofHeight * max(0, t)
        case .slopedLeft:
            let t = (clampedX - b.x) / max(1, b.width)
            return b.height + b.roofHeight * t
        case .slopedRight:
            let t = 1.0 - (clampedX - b.x) / max(1, b.width)
            return b.height + b.roofHeight * t
        }
    }

    private func makeBuilding(
        x: CGFloat, width: CGFloat, height: CGFloat,
        roofStyle: RoofStyle, roofHeight: CGFloat,
        shade: CGFloat, depthLayer: Int
    ) -> TownBuilding {
        let cols = max(2, Int((width - 12) / 13))
        let rows = max(1, Int((height - 14) / 15))
        var windows: [TownWindow] = []
        let litChance: CGFloat = depthLayer == 1 ? 0.48 : 0.30

        for r in 0..<rows {
            for c in 0..<cols {
                windows.append(TownWindow(
                    col: c,
                    row: r,
                    isLit: CGFloat.random(in: 0...1) < litChance,
                    warmth: CGFloat.random(in: 0...1)
                ))
            }
        }

        return TownBuilding(
            x: x, width: width, height: height,
            roofStyle: roofStyle, roofHeight: roofHeight,
            shade: shade, depthLayer: depthLayer,
            cols: cols, rows: rows,
            windows: windows
        )
    }

    // MARK: - Rendering

    private struct TownLighting {
        let buildingTintR: CGFloat
        let buildingTintG: CGFloat
        let buildingTintB: CGFloat
        let windowLightAlpha: CGFloat
        let litWindowFraction: CGFloat   // 深夜は夜ふかしの数部屋だけ点灯
        let lampGlowAlpha: CGFloat
        let headlightAlpha: CGFloat
    }

    /// 24時間の連続キーフレーム補間で街の明るさ・灯りを滑らかに算出
    private func sampleLighting(hour rawHour: CGFloat, weather: WeatherType) -> TownLighting {
        let h = rawHour.truncatingRemainder(dividingBy: 24.0)
        let hour = h < 0 ? h + 24.0 : h

        // (hour, r, g, b, windowAlpha, litFraction, lampGlow, headlight)
        let keys: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.0,  0.06, 0.08, 0.13, 0.78, 0.20, 0.95, 1.00), // 深夜
            (4.8,  0.08, 0.10, 0.17, 0.65, 0.25, 0.90, 0.95), // 夜明け前
            (6.5,  0.22, 0.25, 0.35, 0.30, 0.60, 0.28, 0.30), // 朝焼け
            (8.5,  0.30, 0.35, 0.44, 0.16, 0.85, 0.02, 0.05), // 朝
            (12.5, 0.33, 0.37, 0.45, 0.12, 1.00, 0.00, 0.00), // 真昼
            (15.5, 0.30, 0.32, 0.40, 0.22, 0.90, 0.10, 0.12), // 午後
            (17.4, 0.22, 0.18, 0.27, 0.68, 0.88, 0.72, 0.72), // 夕焼け
            (19.2, 0.12, 0.14, 0.21, 0.90, 1.00, 0.96, 1.00), // 宵の口
            (21.5, 0.10, 0.12, 0.18, 0.92, 1.00, 1.00, 1.00), // 夜
            (23.5, 0.06, 0.08, 0.13, 0.78, 0.20, 0.95, 1.00), // 深夜入り
            (24.0, 0.06, 0.08, 0.13, 0.78, 0.20, 0.95, 1.00)
        ]

        var k0 = keys[0]
        var k1 = keys[keys.count - 1]
        for idx in 0..<(keys.count - 1) {
            if hour >= keys[idx].0 && hour <= keys[idx + 1].0 {
                k0 = keys[idx]
                k1 = keys[idx + 1]
                break
            }
        }
        let span = max(0.001, k1.0 - k0.0)
        let u = max(0, min(1, (hour - k0.0) / span))
        // Smoothstep で境界の速度変化もなめらかに
        let t = u * u * (3 - 2 * u)
        func lerp(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * t }

        // 雨・雪・嵐の日は昼でも少し暗めにして、街灯とヘッドライトをほんのり点ける
        let isOvercast = weather.isRainy || weather.isSnowy
        let stormBoost: CGFloat = (weather == .thunderstorm || weather == .blizzard || weather == .fireflies || weather == .meteor)
            ? 0.35 : (isOvercast ? 0.16 : 0.0)
        let overcastDim: CGFloat = isOvercast ? 0.84 : 1.0

        return TownLighting(
            buildingTintR: lerp(k0.1, k1.1) * overcastDim,
            buildingTintG: lerp(k0.2, k1.2) * overcastDim,
            buildingTintB: lerp(k0.3, k1.3) * (isOvercast ? 0.90 : 1.0),
            windowLightAlpha: min(1.0, lerp(k0.4, k1.4) + stormBoost * 0.45),
            litWindowFraction: lerp(k0.5, k1.5),
            lampGlowAlpha: min(1.0, lerp(k0.6, k1.6) + stormBoost * 0.6),
            headlightAlpha: min(1.0, lerp(k0.7, k1.7) + stormBoost * 0.65)
        )
    }

    private func sampleDaylightRim(hour rawHour: CGFloat) -> CGFloat {
        let h = rawHour.truncatingRemainder(dividingBy: 24.0)
        let hour = h < 0 ? h + 24.0 : h
        if hour < 5.5 || hour > 19.2 { return 0.0 }
        if hour < 7.5 { return (hour - 5.5) / 2.0 }
        if hour <= 16.0 { return 1.0 }
        return max(0.0, 1.0 - (hour - 16.0) / 3.2)
    }

    private func sampleSkyRGBA(hour rawHour: CGFloat, weather: WeatherType) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        let h = rawHour.truncatingRemainder(dividingBy: 24.0)
        let hour = h < 0 ? h + 24.0 : h
        let isOvercast = weather.isRainy || weather.isSnowy

        let keys: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)]
        if isOvercast {
            let d: CGFloat = (weather == .thunderstorm || weather == .blizzard) ? 0.72 : 1.0
            keys = [
                (0.0,  0.06,     0.09,     0.18,     0.17),
                (5.2,  0.14 * d, 0.17 * d, 0.26 * d, 0.15),
                (7.0,  0.42 * d, 0.46 * d, 0.54 * d, 0.14),
                (12.5, 0.46 * d, 0.52 * d, 0.62 * d, 0.15),
                (16.0, 0.36 * d, 0.38 * d, 0.48 * d, 0.15),
                (17.8, 0.28 * d, 0.28 * d, 0.38 * d, 0.16),
                (19.5, 0.08,     0.11,     0.20,     0.17),
                (24.0, 0.06,     0.09,     0.18,     0.17)
            ]
        } else {
            keys = [
                (0.0,  0.06, 0.10, 0.22, 0.15), // 深夜
                (5.0,  0.14, 0.18, 0.34, 0.14), // 夜明け前
                (6.6,  1.00, 0.68, 0.44, 0.21), // 朝焼け
                (8.6,  0.60, 0.82, 1.00, 0.12), // 朝
                (12.5, 0.54, 0.78, 1.00, 0.11), // 昼
                (15.5, 0.74, 0.72, 0.80, 0.12), // 午後
                (17.4, 1.00, 0.46, 0.30, 0.24), // 夕焼け
                (19.2, 0.14, 0.16, 0.34, 0.16), // 宵の口
                (21.5, 0.08, 0.13, 0.28, 0.15), // 夜
                (24.0, 0.06, 0.10, 0.22, 0.15)
            ]
        }

        var k0 = keys[0]
        var k1 = keys[keys.count - 1]
        for idx in 0..<(keys.count - 1) {
            if hour >= keys[idx].0 && hour <= keys[idx + 1].0 {
                k0 = keys[idx]
                k1 = keys[idx + 1]
                break
            }
        }
        let span = max(0.001, k1.0 - k0.0)
        let u = max(0, min(1, (hour - k0.0) / span))
        let t = u * u * (3 - 2 * u)
        return (
            r: k0.1 + (k1.1 - k0.1) * t,
            g: k0.2 + (k1.2 - k0.2) * t,
            b: k0.3 + (k1.3 - k0.3) * t,
            a: k0.4 + (k1.4 - k0.4) * t
        )
    }

    func draw(
        in ctx: CGContext,
        globalOpacity: CGFloat,
        weather: WeatherType,
        timeMode: TownTimeMode,
        groundSnowHeight: (CGFloat) -> CGFloat
    ) {
        let alpha = min(1.0, globalOpacity)
        guard alpha > 0.01 else { return }

        let displayHour = currentDisplayHour(for: timeMode)
        let lighting = smoothedLighting ?? sampleLighting(hour: displayHour, weather: weather)
        let profile = dayCycleProfile(for: timeMode)

        ctx.saveGState()

        // 0. 時間連動の地平線グロー・太陽・月（画面下部に控えめに溶ける空）
        drawSkyAndCelestial(hour: displayHour, weather: weather, in: ctx, alpha: alpha)

        // 1〜4. 建物・煙突・木・街灯(静的レイヤー。変化があったときだけ再生成)
        var hasher = Hasher()
        hasher.combine(staticVersion)
        hasher.combine(Int(alpha * 100))
        hasher.combine(Int(size.width))
        for v in [lighting.buildingTintR, lighting.buildingTintG, lighting.buildingTintB,
                  lighting.windowLightAlpha, lighting.litWindowFraction, lighting.lampGlowAlpha] {
            hasher.combine(Int(v * 40))
        }
        for b in buildings { hasher.combine(Int(b.snowDepth * 4)) }
        for t in trees { hasher.combine(Int(t.snowDepth * 4)) }
        let key = hasher.finalize()

        if staticImage == nil || key != staticKey {
            staticKey = key
            // CGLayer は描画命令を再生してしまうので、ビットマップに焼いて貼るだけにする
            let scale = max(1, ctx.convertToDeviceSpace(CGSize(width: 1, height: 1)).width)
            let pxW = Int(size.width * scale)
            let pxH = Int(150 * scale)
            if let lctx = CGContext(
                data: nil, width: pxW, height: pxH, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
            ) {
                lctx.scaleBy(x: scale, y: scale)
                for b in buildings where b.depthLayer == 0 {
                    drawBuilding(b, in: lctx, alpha: alpha * 0.56, lighting: lighting)
                }
                // 空気遠近ヴェール（背景と前景の奥行きを柔らかく分離）
                let hazeColor = NSColor(
                    calibratedRed: lighting.buildingTintR * 0.65 + 0.16,
                    green: lighting.buildingTintG * 0.65 + 0.18,
                    blue: lighting.buildingTintB * 0.65 + 0.24,
                    alpha: 0.14 * alpha
                )
                if let hGrad = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [hazeColor.cgColor, hazeColor.withAlphaComponent(0).cgColor] as CFArray,
                    locations: [0, 1]
                ) {
                    lctx.drawLinearGradient(hGrad, start: CGPoint(x: size.width * 0.5, y: 0), end: CGPoint(x: size.width * 0.5, y: 115), options: [])
                }
                for b in buildings where b.depthLayer == 1 {
                    drawBuilding(b, in: lctx, alpha: alpha * 0.86, lighting: lighting)
                    if b.hasChimney { drawChimney(b, in: lctx, alpha: alpha * 0.86, lighting: lighting) }
                }
                for tree in trees {
                    drawTree(tree, in: lctx, alpha: alpha * 0.85)
                }
                for lamp in lamps {
                    drawStreetLamp(lamp, in: lctx, alpha: alpha, glowStrength: lighting.lampGlowAlpha)
                }
                staticImage = lctx.makeImage()
            }
        }
        if let img = staticImage {
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: size.width, height: 150))
        }

        // 2.2. 物干し・煙・カフェ店先(ドア開閉＆窓越しのお客さん)
        for idx in buildings.indices where buildings[idx].depthLayer == 1 {
            let b = buildings[idx]
            if b.hasClothesline {
                drawClothesline(b, in: ctx, alpha: alpha * 0.86)
            }
            if b.hasShop {
                let inShopCount = people.filter { $0.isInShop && $0.shopBuildingIndex == idx }.count
                drawShopfront(b, inShopCount: inShopCount, cafeOpen: profile.cafeOpen, in: ctx, alpha: alpha * 0.92, lighting: lighting)
            }
        }
        drawSmoke(in: ctx, alpha: alpha)
        ctx.setAlpha(1)

        // 3.5. お花見のレジャーシート・落ち葉の山・雨の水たまり＆波紋
        for spot in picnics {
            drawPicnicSheet(spot, in: ctx, alpha: alpha)
        }
        for pile in leafPiles {
            drawLeafPile(pile, in: ctx, alpha: alpha)
        }
        if puddleAmount > 0.03 {
            drawPuddlesAndRipples(in: ctx, alpha: alpha, lighting: lighting)
        }

        // 4.5. 路面電車の電停 & 街角のポール時計
        for stop in stops {
            drawTramStop(stop, in: ctx, alpha: alpha, lighting: lighting)
        }
        if streetClockX > 20 {
            drawStreetClock(at: streetClockX, timeMode: timeMode, in: ctx, alpha: alpha, lighting: lighting)
        }

        // 5. Occasional tram
        if tram.active {
            drawTram(tram, in: ctx, alpha: alpha, lighting: lighting)
        }

        // 6. Miniature cars & cyclists with headlights
        for car in cars where !car.isOffDuty {
            drawCar(car, in: ctx, alpha: alpha, lighting: lighting)
        }
        for cyclist in cyclists where cyclist.active {
            let cycGround = min(14, groundSnowHeight(cyclist.x) * 0.55)
            drawCyclist(cyclist, groundY: cycGround, in: ctx, alpha: alpha, lighting: lighting, weather: weather)
        }

        // 6.5. Mini snowmen built by townspeople
        for sm in snowmen {
            let groundY = min(14, groundSnowHeight(sm.x) * 0.55)
            drawSnowman(sm, groundY: groundY, in: ctx, alpha: alpha)
        }

        // 7. Walking people (bright-time subtle rim + rainy couple sharing an umbrella)
        let daylightRim = smoothedDaylightRim
        for person in people where !person.isOffDuty && !person.isRiding && !person.isInShop && person.fade > 0.01 {
            let groundY = min(14, groundSnowHeight(person.x) * 0.65)
            let personAlpha = alpha * person.fade
            if person.hasDog && dogsVisible {
                let dogGround = min(14, groundSnowHeight(person.dogX) * 0.65)
                drawDog(person, groundY: dogGround, in: ctx, alpha: personAlpha, weather: weather)
            }
            drawPerson(person, groundY: groundY, in: ctx, alpha: personAlpha, weather: weather, daylightRim: daylightRim)
            if person.hasDog && dogsVisible {
                let dogGround = min(14, groundSnowHeight(person.dogX) * 0.65)
                drawLeash(person, personGroundY: groundY, dogGroundY: dogGround, in: ctx, alpha: personAlpha, weather: weather)
            }
        }

        ctx.restoreGState()
    }

    private func drawBuilding(_ b: TownBuilding, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let bodyRect = CGRect(x: b.x, y: 0, width: b.width, height: b.height)
        let shadeFactor = 0.7 + b.shade * 2.5
        ctx.setFillColor(NSColor(
            calibratedRed: min(0.55, lighting.buildingTintR * shadeFactor),
            green: min(0.58, lighting.buildingTintG * shadeFactor),
            blue: min(0.66, lighting.buildingTintB * shadeFactor),
            alpha: alpha
        ).cgColor)
        ctx.fill(bodyRect)

        // Roof shape
        let roofPath = CGMutablePath()
        switch b.roofStyle {
        case .flat:
            break
        case .gabled:
            roofPath.move(to: CGPoint(x: b.x - 2, y: b.height))
            roofPath.addLine(to: CGPoint(x: b.x + b.width * 0.5, y: b.height + b.roofHeight))
            roofPath.addLine(to: CGPoint(x: b.x + b.width + 2, y: b.height))
            roofPath.closeSubpath()
            ctx.addPath(roofPath)
            ctx.fillPath()
        case .slopedLeft:
            roofPath.move(to: CGPoint(x: b.x, y: b.height))
            roofPath.addLine(to: CGPoint(x: b.x + b.width, y: b.height + b.roofHeight))
            roofPath.addLine(to: CGPoint(x: b.x + b.width, y: b.height))
            roofPath.closeSubpath()
            ctx.addPath(roofPath)
            ctx.fillPath()
        case .slopedRight:
            roofPath.move(to: CGPoint(x: b.x, y: b.height))
            roofPath.addLine(to: CGPoint(x: b.x, y: b.height + b.roofHeight))
            roofPath.addLine(to: CGPoint(x: b.x + b.width, y: b.height))
            roofPath.closeSubpath()
            ctx.addPath(roofPath)
            ctx.fillPath()
        }

        // Lit windows
        if b.cols > 0 && b.rows > 0 {
            let padX: CGFloat = 6
            let padY: CGFloat = 8
            let usableW = max(4, b.width - padX * 2)
            let usableH = max(4, b.height - padY * 2)
            let cellW = usableW / CGFloat(b.cols)
            let cellH = usableH / CGFloat(b.rows)
            let winW = min(6.5, max(3.0, cellW * 0.48))
            let winH = min(8.0, max(4.0, cellH * 0.52))

            for (wIdx, w) in b.windows.enumerated() where w.isLit {
                if b.hasShop && w.row == 0 { continue }
                // 深夜などはごく一部の夜ふかし部屋だけを残して消灯
                if lighting.litWindowFraction < 0.99 {
                    let hash = CGFloat((wIdx * 37 + Int(b.x) * 13) % 100) / 100.0
                    if hash >= lighting.litWindowFraction { continue }
                }
                let wx = b.x + padX + CGFloat(w.col) * cellW + (cellW - winW) * 0.5
                let wy = padY + CGFloat(w.row) * cellH + (cellH - winH) * 0.5
                let green = 0.76 + w.warmth * 0.16
                let blue = 0.38 + w.warmth * 0.25
                ctx.setFillColor(NSColor(calibratedRed: 1.0, green: green, blue: blue, alpha: alpha * 0.88 * lighting.windowLightAlpha).cgColor)
                ctx.fill(CGRect(x: wx, y: wy, width: winW, height: winH))
            }
        }

        // (Shopfronts are drawn dynamically after staticImage so doors & cafe guests animate)

        // Snow cap on roof
        if b.snowDepth > 0.3 {
            let sd = b.snowDepth
            ctx.setStrokeColor(NSColor(calibratedRed: 0.94, green: 0.97, blue: 1.0, alpha: alpha * 0.92).cgColor)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.setLineWidth(sd)
            ctx.beginPath()
            switch b.roofStyle {
            case .flat:
                ctx.move(to: CGPoint(x: b.x + 1, y: b.height + sd * 0.35))
                ctx.addLine(to: CGPoint(x: b.x + b.width - 1, y: b.height + sd * 0.35))
            case .gabled:
                ctx.move(to: CGPoint(x: b.x - 1, y: b.height + sd * 0.25))
                ctx.addLine(to: CGPoint(x: b.x + b.width * 0.5, y: b.height + b.roofHeight + sd * 0.25))
                ctx.addLine(to: CGPoint(x: b.x + b.width + 1, y: b.height + sd * 0.25))
            case .slopedLeft:
                ctx.move(to: CGPoint(x: b.x + 1, y: b.height + sd * 0.25))
                ctx.addLine(to: CGPoint(x: b.x + b.width - 1, y: b.height + b.roofHeight + sd * 0.25))
            case .slopedRight:
                ctx.move(to: CGPoint(x: b.x + 1, y: b.height + b.roofHeight + sd * 0.25))
                ctx.addLine(to: CGPoint(x: b.x + b.width - 1, y: b.height + sd * 0.25))
            }
            ctx.strokePath()
        }
    }

    private func drawTree(_ tree: TownTree, in ctx: CGContext, alpha: CGFloat) {
        // Trunk
        ctx.setFillColor(NSColor(calibratedRed: 0.14, green: 0.12, blue: 0.12, alpha: alpha).cgColor)
        ctx.fill(CGRect(x: tree.x - 2, y: 0, width: 4, height: tree.trunkHeight))

        // Foliage crown
        let cy = tree.trunkHeight + tree.crownRadius * 0.65
        let r = tree.crownRadius
        ctx.setFillColor(NSColor(calibratedRed: 0.10, green: 0.16, blue: 0.15, alpha: alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: tree.x - r, y: cy - r * 0.85, width: r * 2, height: r * 1.7))

        // Snow on upper canopy
        if tree.snowDepth > 0.3 {
            ctx.setStrokeColor(NSColor(calibratedRed: 0.94, green: 0.97, blue: 1.0, alpha: alpha * 0.85).cgColor)
            ctx.setLineCap(.round)
            ctx.setLineWidth(tree.snowDepth)
            ctx.beginPath()
            ctx.addArc(center: CGPoint(x: tree.x, y: cy), radius: r * 0.82, startAngle: .pi * 0.18, endAngle: .pi * 0.82, clockwise: false)
            ctx.strokePath()
        }
    }

    private func drawStreetLamp(_ lamp: StreetLamp, in ctx: CGContext, alpha: CGFloat, glowStrength: CGFloat) {
        // Pole
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.22, alpha: alpha * 0.9).cgColor)
        ctx.setLineWidth(1.6)
        ctx.setLineCap(.round)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: lamp.x, y: 0))
        ctx.addLine(to: CGPoint(x: lamp.x, y: lamp.height))
        ctx.strokePath()

        let bulbCenter = CGPoint(x: lamp.x, y: lamp.height + 1.5)

        // Soft warm light halo (stronger in evening/night)
        if glowStrength > 0.05 {
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let glowColors = [
                NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.58, alpha: 0.38 * alpha * glowStrength).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.82, blue: 0.45, alpha: 0.11 * alpha * glowStrength).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.80, blue: 0.40, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.45, 1.0]) {
                ctx.drawRadialGradient(
                    grad,
                    startCenter: bulbCenter,
                    startRadius: 0,
                    endCenter: bulbCenter,
                    endRadius: 30,
                    options: []
                )
            }
        }

        // Bulb dot
        ctx.setFillColor(NSColor(
            calibratedRed: 0.9 + 0.1 * glowStrength,
            green: 0.9 + 0.05 * glowStrength,
            blue: 0.86 - 0.08 * glowStrength,
            alpha: (0.45 + 0.5 * glowStrength) * alpha
        ).cgColor)
        ctx.fillEllipse(in: CGRect(x: bulbCenter.x - 2.2, y: bulbCenter.y - 2.2, width: 4.4, height: 4.4))
    }

    private func drawCar(_ car: TownCar, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let baseY: CGFloat = 2.5
        let w = car.length
        let h = car.height
        let left = car.x - w * 0.5
        let frontX = car.direction > 0 ? (car.x + w * 0.5) : (car.x - w * 0.5)
        let rearX = car.direction > 0 ? (car.x - w * 0.5) : (car.x + w * 0.5)

        ctx.saveGState()

        // Headlight cone illuminating the rain/snow ahead
        if lighting.headlightAlpha > 0.05 {
            let beamLen: CGFloat = 68 * car.direction
            let beamY = baseY + h * 0.42
            let beamPath = CGMutablePath()
            beamPath.move(to: CGPoint(x: frontX, y: beamY + 1.5))
            beamPath.addLine(to: CGPoint(x: frontX + beamLen, y: beamY + 14))
            beamPath.addLine(to: CGPoint(x: frontX + beamLen, y: max(0, beamY - 9)))
            beamPath.addLine(to: CGPoint(x: frontX, y: beamY - 1.5))
            beamPath.closeSubpath()

            ctx.saveGState()
            ctx.addPath(beamPath)
            ctx.clip()
            let cs = CGColorSpaceCreateDeviceRGB()
            let colors = [
                NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.78, alpha: 0.34 * alpha * lighting.headlightAlpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.72, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(
                    grad,
                    start: CGPoint(x: frontX, y: beamY),
                    end: CGPoint(x: frontX + beamLen, y: beamY),
                    options: []
                )
            }
            ctx.restoreGState()
        }

        // Car body
        let bodyColor = NSColor(calibratedHue: car.colorHue, saturation: 0.35, brightness: 0.28, alpha: alpha * 0.94)
        ctx.setFillColor(bodyColor.cgColor)
        let lowerRect = CGRect(x: left, y: baseY, width: w, height: h * 0.58)
        ctx.addPath(CGPath(roundedRect: lowerRect, cornerWidth: 2.2, cornerHeight: 2.2, transform: nil))
        ctx.fillPath()

        // Cabin top
        let cabinW = w * 0.54
        let cabinX = car.x - cabinW * 0.5 - car.direction * 1.2
        let cabinRect = CGRect(x: cabinX, y: baseY + h * 0.48, width: cabinW, height: h * 0.48)
        ctx.addPath(CGPath(roundedRect: cabinRect, cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
        ctx.fillPath()

        // Cabin window glow
        ctx.setFillColor(NSColor(calibratedRed: 0.85, green: 0.92, blue: 1.0, alpha: 0.35 * alpha).cgColor)
        ctx.fill(CGRect(x: cabinX + 2.0, y: baseY + h * 0.56, width: cabinW - 4.0, height: h * 0.3))

        // Wheels
        ctx.setFillColor(NSColor(calibratedWhite: 0.08, alpha: alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: left + 3.5, y: baseY - 2.0, width: 4.5, height: 4.5))
        ctx.fillEllipse(in: CGRect(x: left + w - 8.0, y: baseY - 2.0, width: 4.5, height: 4.5))

        // Headlight & tail light dots
        if lighting.headlightAlpha > 0.05 {
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.98, blue: 0.82, alpha: 0.95 * alpha * lighting.headlightAlpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: frontX - 1.5, y: baseY + h * 0.32, width: 3.0, height: 2.4))

            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.22, blue: 0.18, alpha: 0.9 * alpha * lighting.headlightAlpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: rearX - 1.3, y: baseY + h * 0.32, width: 2.6, height: 2.2))
        }

        ctx.restoreGState()
    }

    private func drawTram(_ tram: TownTram, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let baseY: CGFloat = 3.0
        let w = tram.length
        let h = tram.height
        let left = tram.x - w * 0.5
        let frontX = tram.direction > 0 ? (tram.x + w * 0.5) : (tram.x - w * 0.5)

        ctx.saveGState()

        // Tram headlight cone
        if lighting.headlightAlpha > 0.05 {
            let beamLen: CGFloat = 80 * tram.direction
            let beamY = baseY + 5.0
            let beamPath = CGMutablePath()
            beamPath.move(to: CGPoint(x: frontX, y: beamY + 2))
            beamPath.addLine(to: CGPoint(x: frontX + beamLen, y: beamY + 16))
            beamPath.addLine(to: CGPoint(x: frontX + beamLen, y: max(0, beamY - 10)))
            beamPath.addLine(to: CGPoint(x: frontX, y: beamY - 2))
            beamPath.closeSubpath()

            ctx.saveGState()
            ctx.addPath(beamPath)
            ctx.clip()
            let cs = CGColorSpaceCreateDeviceRGB()
            let colors = [
                NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.72, alpha: 0.32 * alpha * lighting.headlightAlpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.72, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(
                    grad,
                    start: CGPoint(x: frontX, y: beamY),
                    end: CGPoint(x: frontX + beamLen, y: beamY),
                    options: []
                )
            }
            ctx.restoreGState()
        }

        // Tram body (retro dark teal/green streetcar)
        ctx.setFillColor(NSColor(calibratedRed: 0.14, green: 0.24, blue: 0.22, alpha: alpha * 0.95).cgColor)
        let bodyRect = CGRect(x: left, y: baseY, width: w, height: h)
        ctx.addPath(CGPath(roundedRect: bodyRect, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil))
        ctx.fillPath()

        // Warm lit passenger windows
        let winCount = 5
        let winW: CGFloat = 8.5
        let winH: CGFloat = 6.5
        let spacing = (w - 10 - CGFloat(winCount) * winW) / CGFloat(winCount - 1)
        let winAlpha = max(0.35, lighting.windowLightAlpha) * alpha
        ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.56, alpha: winAlpha).cgColor)
        for idx in 0..<winCount {
            let wx = left + 5 + CGFloat(idx) * (winW + spacing)
            ctx.fill(CGRect(x: wx, y: baseY + h * 0.44, width: winW, height: winH))
        }

        // 乗降ドア(停車中は温かい光がもれる)
        for dx in [CGFloat(-14), 14] {
            ctx.setFillColor(NSColor(calibratedRed: 0.20, green: 0.32, blue: 0.30, alpha: alpha * 0.9).cgColor)
            ctx.fill(CGRect(x: tram.x + dx - 2.2, y: baseY, width: 4.4, height: h * 0.78))
            if tram.isDwelling {
                ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.58, alpha: alpha * 0.55).cgColor)
                ctx.fill(CGRect(x: tram.x + dx - 1.6, y: baseY + 0.4, width: 3.2, height: h * 0.74))
            }
        }

        // Small pantograph on roof
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.7, alpha: alpha * 0.75).cgColor)
        ctx.setLineWidth(1.1)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: tram.x - 4, y: baseY + h))
        ctx.addLine(to: CGPoint(x: tram.x, y: baseY + h + 5.5))
        ctx.addLine(to: CGPoint(x: tram.x + 4, y: baseY + h))
        ctx.move(to: CGPoint(x: tram.x - 5, y: baseY + h + 5.5))
        ctx.addLine(to: CGPoint(x: tram.x + 5, y: baseY + h + 5.5))
        ctx.strokePath()

        // Wheels
        ctx.setFillColor(NSColor(calibratedWhite: 0.1, alpha: alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: left + 10, y: baseY - 2.2, width: 4.5, height: 4.5))
        ctx.fillEllipse(in: CGRect(x: left + w - 14.5, y: baseY - 2.2, width: 4.5, height: 4.5))

        ctx.restoreGState()
    }

    private func drawPerson(_ p: TownPerson, groundY: CGFloat, in ctx: CGContext, alpha: CGFloat, weather: WeatherType, daylightRim: CGFloat = 0) {
        let baseX = p.x
        let baseY = groundY
        let h = p.height
        let still = p.standing || p.pauseTimer > 0 || p.isShoveling || p.buildingSnowmanID != nil
        let stride = still ? 0 : sin(p.walkPhase) * 3.2
        let bob = (p.standing || p.pauseTimer > 0 || p.isShoveling) ? 0 : abs(cos(p.walkPhase)) * 1.1
        let sit = p.sitBlend

        // 立ち話: 話し手は身振り、聞き手はうなずく。別れ際に小さくお辞儀(文字・記号は出さない)
        let chatting = p.chatPartnerID != nil
        let talkTurn = sin(p.chatPhase * 0.85 + p.chatRole * .pi)
        let speakW: CGFloat = chatting ? max(0, min(1, talkTurn * 2.0 + 0.5)) : 0
        let nod: CGFloat = chatting
            ? (1 - speakW) * max(0, sin(p.chatPhase * 4.6)) + speakW * 0.25 * max(0, sin(p.chatPhase * 3.1))
            : 0
        let bowT: CGFloat = (chatting && p.chatTimer < 0.9) ? sin(.pi * (1 - max(0, p.chatTimer) / 0.9)) : 0
        let gesture: CGFloat = chatting ? speakW * (1 - bowT) * (0.5 + 0.5 * sin(p.chatPhase * 5.4)) : 0

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Slight lean forward in snow/blizzard or when shoveling
        let shovelLean: CGFloat = p.isShoveling ? p.direction * (1.8 + cos(p.shovelPhase) * 1.4) : 0
        var leanX: CGFloat = p.isShoveling ? shovelLean : (weather.isSnowy ? p.direction * 1.6 : 0)
        if p.isSweeping { leanX = p.direction * (1.3 + sin(p.sweepPhase) * 1.0) }
        leanX += p.direction * (nod * 0.9 + bowT * 2.4)
        if still && !chatting && !p.isShoveling { leanX += sin(p.idlePhase) * 0.3 }
        leanX += sit * sin(p.idlePhase) * 0.5

        let hipY = baseY + h * 0.40 * (1 - 0.55 * sit) + bob
        let shoulderY = baseY + h * (0.76 - 0.20 * sit) + bob - bowT * 0.8
        let headY = baseY + h * (0.90 - 0.22 * sit) + bob - nod * 0.9 - bowT * 1.6

        // Legs (natural bent-knee seated pose when picnicking, crisp stride when walking)
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.12, alpha: alpha * 0.92).cgColor)
        ctx.setLineWidth(1.6)
        ctx.beginPath()
        if sit > 0.5 {
            // Seated on the picnic sheet with knees tucked forward
            let kneeX = baseX + p.direction * 3.6 * sit
            let kneeY = baseY + 2.6 * sit
            let footX = baseX + p.direction * 5.6 * sit
            ctx.move(to: CGPoint(x: baseX, y: hipY))
            ctx.addLine(to: CGPoint(x: kneeX, y: kneeY))
            ctx.addLine(to: CGPoint(x: footX, y: baseY + 0.6))
        } else {
            let spread = stride * (1 - sit)
            ctx.move(to: CGPoint(x: baseX, y: hipY))
            ctx.addLine(to: CGPoint(x: baseX - spread, y: baseY))
            ctx.move(to: CGPoint(x: baseX, y: hipY))
            ctx.addLine(to: CGPoint(x: baseX + spread, y: baseY))
        }
        ctx.strokePath()

        // Coat / Torso (small tapered silhouette)
        ctx.setFillColor(NSColor(calibratedRed: 0.14, green: 0.16, blue: 0.22, alpha: alpha * 0.94).cgColor)
        let coat = CGMutablePath()
        coat.move(to: CGPoint(x: baseX + leanX - 2.4, y: shoulderY))
        coat.addLine(to: CGPoint(x: baseX + leanX + 2.4, y: shoulderY))
        coat.addLine(to: CGPoint(x: baseX + 3.4, y: hipY - 1))
        coat.addLine(to: CGPoint(x: baseX - 3.4, y: hipY - 1))
        coat.closeSubpath()
        ctx.addPath(coat)
        ctx.fillPath()

        // Head
        let headR: CGFloat = 2.5
        let headRect = CGRect(x: baseX + leanX - headR, y: headY - headR, width: headR * 2, height: headR * 2)
        ctx.setFillColor(NSColor(calibratedWhite: 0.16, alpha: alpha * 0.95).cgColor)
        ctx.fillEllipse(in: headRect)

        // 明るい時間帯はほんの少しだけ繊細な輪郭リムを入れてくっきり見せる
        if daylightRim > 0.05 {
            let rimColor = NSColor(calibratedRed: 0.92, green: 0.94, blue: 0.98, alpha: alpha * 0.34 * daylightRim).cgColor
            ctx.setStrokeColor(rimColor)
            ctx.setLineWidth(0.65)
            ctx.addPath(coat)
            ctx.strokePath()
            ctx.strokeEllipse(in: headRect)
        }

        // 相合い傘カップル：すぐ隣にもう1人が寄り添って歩く（雨の日は1本の大きめ傘を2人でシェア！）
        let coupleGap: CGFloat = p.isCouple ? (p.umbrellaOpen > 0.2 ? 5.2 : 7.4) : 0
        if p.isCouple {
            let p2X = baseX - p.direction * coupleGap
            let p2H = h * 0.91
            let p2Stride = still ? 0 : sin(p.walkPhase + 1.1) * 2.8
            let p2Bob = still ? 0 : abs(cos(p.walkPhase + 1.1)) * 0.95
            let p2HipY = baseY + p2H * 0.40 + p2Bob
            let p2ShoulderY = baseY + p2H * 0.76 + p2Bob
            let p2HeadY = baseY + p2H * 0.90 + p2Bob

            ctx.setStrokeColor(NSColor(calibratedWhite: 0.12, alpha: alpha * 0.92).cgColor)
            ctx.setLineWidth(1.5)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: p2X, y: p2HipY))
            ctx.addLine(to: CGPoint(x: p2X - p2Stride, y: baseY))
            ctx.move(to: CGPoint(x: p2X, y: p2HipY))
            ctx.addLine(to: CGPoint(x: p2X + p2Stride, y: baseY))
            ctx.strokePath()

            let coat2 = CGMutablePath()
            coat2.move(to: CGPoint(x: p2X + leanX - 2.1, y: p2ShoulderY))
            coat2.addLine(to: CGPoint(x: p2X + leanX + 2.1, y: p2ShoulderY))
            coat2.addLine(to: CGPoint(x: p2X + 3.6, y: p2HipY - 1.2))
            coat2.addLine(to: CGPoint(x: p2X - 3.6, y: p2HipY - 1.2))
            coat2.closeSubpath()
            ctx.setFillColor(NSColor(calibratedRed: 0.20, green: 0.17, blue: 0.24, alpha: alpha * 0.94).cgColor)
            ctx.addPath(coat2)
            ctx.fillPath()

            let hr2: CGFloat = 2.3
            let headRect2 = CGRect(x: p2X + leanX - hr2, y: p2HeadY - hr2, width: hr2 * 2, height: hr2 * 2)
            ctx.setFillColor(NSColor(calibratedWhite: 0.17, alpha: alpha * 0.95).cgColor)
            ctx.fillEllipse(in: headRect2)

            if daylightRim > 0.05 {
                let rimColor = NSColor(calibratedRed: 0.92, green: 0.94, blue: 0.98, alpha: alpha * 0.34 * daylightRim).cgColor
                ctx.setStrokeColor(rimColor)
                ctx.setLineWidth(0.65)
                ctx.addPath(coat2)
                ctx.strokePath()
                ctx.strokeEllipse(in: headRect2)
            }
        }

        // 立ち話の身振り手振り(暗い背景でも視認できる繊細なコントラストの腕と手先)
        if gesture > 0.04 {
            let armStart = CGPoint(x: baseX + leanX + p.direction * 1.6, y: shoulderY - 1.0)
            let elbow = CGPoint(x: baseX + leanX + p.direction * 3.2, y: shoulderY - 2.6)
            let hand = CGPoint(x: baseX + leanX + p.direction * (4.4 + gesture * 2.2), y: shoulderY - 0.8 + gesture * 3.6)

            ctx.setStrokeColor(NSColor(calibratedRed: 0.34, green: 0.38, blue: 0.48, alpha: alpha * 0.92).cgColor)
            ctx.setLineWidth(1.3)
            ctx.beginPath()
            ctx.move(to: armStart)
            ctx.addLine(to: elbow)
            ctx.addLine(to: hand)
            ctx.strokePath()

            // Tiny hand highlight dot so the gesture reads clearly at miniature scale
            ctx.setFillColor(NSColor(calibratedRed: 0.78, green: 0.74, blue: 0.70, alpha: alpha * 0.75).cgColor)
            ctx.fillEllipse(in: CGRect(x: hand.x - 0.85, y: hand.y - 0.85, width: 1.7, height: 1.7))
        }

        // 落ち葉掃きのホウキ(竹ぼうき風の扇形穂先＋縛り紐)
        if p.isSweeping {
            let sweep = sin(p.sweepPhase)
            let tipX = baseX + p.direction * (7.2 + sweep * 3.2)
            let handleStart = CGPoint(x: baseX + leanX + p.direction * 1.8, y: shoulderY - 1.4)
            let neck = CGPoint(x: tipX - p.direction * 0.8, y: baseY + 3.4)

            ctx.setStrokeColor(NSColor(calibratedRed: 0.72, green: 0.56, blue: 0.36, alpha: alpha * 0.95).cgColor)
            ctx.setLineWidth(1.25)
            ctx.beginPath()
            ctx.move(to: handleStart)
            ctx.addLine(to: neck)
            ctx.strokePath()

            // Fan-shaped straw bristle head
            let bristle = CGMutablePath()
            bristle.move(to: CGPoint(x: neck.x - 0.9, y: neck.y))
            bristle.addLine(to: CGPoint(x: neck.x + 0.9, y: neck.y))
            bristle.addLine(to: CGPoint(x: tipX + p.direction * 2.4, y: baseY + 0.2))
            bristle.addLine(to: CGPoint(x: tipX - p.direction * 1.8, y: baseY + 0.2))
            bristle.closeSubpath()
            ctx.addPath(bristle)
            ctx.setFillColor(NSColor(calibratedRed: 0.82, green: 0.67, blue: 0.36, alpha: alpha * 0.94).cgColor)
            ctx.fillPath()

            // Dark binding band at neck
            ctx.setStrokeColor(NSColor(calibratedRed: 0.38, green: 0.24, blue: 0.16, alpha: alpha * 0.9).cgColor)
            ctx.setLineWidth(0.9)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: neck.x - 1.1, y: neck.y - 0.3))
            ctx.addLine(to: CGPoint(x: neck.x + 1.1, y: neck.y - 0.3))
            ctx.strokePath()
        }

        // Snow shovel animation when shoveling snow!
        if p.isShoveling {
            // 0 = low scoop, pi = high toss
            let lift = (1.0 - cos(p.shovelPhase)) * 0.5 // 0 ... 1
            let handX = baseX + leanX + p.direction * (2.5 + lift * 2.0)
            let handY = shoulderY - 1.5 + lift * 2.5
            let bladeX = baseX + p.direction * (8.5 + lift * 3.0)
            let bladeY = baseY + 1.0 + lift * 8.5

            // Shovel handle
            ctx.setStrokeColor(NSColor(calibratedRed: 0.72, green: 0.56, blue: 0.36, alpha: alpha * 0.95).cgColor)
            ctx.setLineWidth(1.4)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: handX - p.direction * 2.0, y: handY + 1.2))
            ctx.addLine(to: CGPoint(x: bladeX, y: bladeY))
            ctx.strokePath()

            // Red plastic snow shovel blade
            ctx.setFillColor(NSColor(calibratedRed: 0.90, green: 0.24, blue: 0.24, alpha: alpha * 0.95).cgColor)
            ctx.fill(CGRect(x: bladeX - 2.6, y: bladeY - 1.5, width: 5.2, height: 3.2))

            // Little mound of snow on the blade during the lift
            if lift > 0.12 && lift < 0.88 {
                ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.98, blue: 1.0, alpha: alpha * 0.95).cgColor)
                ctx.fillEllipse(in: CGRect(x: bladeX - 2.2, y: bladeY + 0.5, width: 4.4, height: 3.0))
            }
        }

        // Mini umbrella when raining (larger shared umbrella centered over couple!)
        if p.umbrellaOpen > 0.05 {
            let uRadius = (p.isCouple ? 12.2 : 9.5) * p.umbrellaOpen
            let handX = p.isCouple
                ? (baseX - p.direction * coupleGap * 0.5 + leanX)
                : (baseX + leanX + p.direction * 2.2)
            let handY = shoulderY - 1.0
            let domeCenter = CGPoint(x: handX, y: headY + (p.isCouple ? 7.2 : 6.5))

            ctx.saveGState()
            ctx.translateBy(x: domeCenter.x, y: domeCenter.y)
            ctx.rotate(by: p.umbrellaTilt)

            // Handle stick
            ctx.setStrokeColor(NSColor(calibratedWhite: 0.85, alpha: alpha * 0.8 * p.umbrellaOpen).cgColor)
            ctx.setLineWidth(1.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 0, y: uRadius + 1.5))
            ctx.addLine(to: CGPoint(x: 0, y: handY - domeCenter.y))
            ctx.strokePath()

            // Colorful umbrella canopy
            let canopyColor = NSColor(
                calibratedHue: p.umbrellaHue,
                saturation: 0.65,
                brightness: 0.88,
                alpha: alpha * 0.92 * p.umbrellaOpen
            )
            ctx.setFillColor(canopyColor.cgColor)
            ctx.beginPath()
            ctx.addArc(center: .zero, radius: uRadius, startAngle: 0, endAngle: .pi, clockwise: false)
            ctx.closePath()
            ctx.fillPath()

            // Subtle highlight rim
            ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.35 * alpha * p.umbrellaOpen).cgColor)
            ctx.setLineWidth(0.8)
            ctx.beginPath()
            ctx.addArc(center: .zero, radius: uRadius, startAngle: 0, endAngle: .pi, clockwise: false)
            ctx.strokePath()

            ctx.restoreGState()
        }

        // 買い物帰りの小さな茶色い紙袋
        if p.bagTimer > 0 && !p.isShoveling && !p.isSweeping && p.buildingSnowmanID == nil {
            let bagSide: CGFloat = -p.direction
            let swingX = still ? 0 : -stride * 0.35
            let bx = baseX + bagSide * 3.6 + swingX
            let by = hipY - 3.0
            ctx.setFillColor(NSColor(calibratedRed: 0.74, green: 0.56, blue: 0.36, alpha: alpha * 0.94).cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: bx - 1.8, y: by, width: 3.6, height: 4.2), cornerWidth: 0.5, cornerHeight: 0.5, transform: nil))
            ctx.fillPath()
            // 紙袋の取っ手
            ctx.setStrokeColor(NSColor(calibratedRed: 0.86, green: 0.72, blue: 0.52, alpha: alpha * 0.85).cgColor)
            ctx.setLineWidth(0.7)
            ctx.beginPath()
            ctx.addArc(center: CGPoint(x: bx, y: by + 4.2), radius: 1.1, startAngle: 0, endAngle: .pi, clockwise: false)
            ctx.strokePath()
        }

        // Cute floating heart when sharing the user's mouse umbrella!
        if p.shelteredAmount > 0.12 {
            let floatY = headY + 15.0 + sin(p.heartPhase) * 3.0
            let heartAlpha = p.shelteredAmount * min(1.0, alpha + 0.15)
            drawMiniHeart(at: CGPoint(x: baseX, y: floatY), size: 7.5, in: ctx, alpha: heartAlpha)
        }

        ctx.restoreGState()
    }

    private func drawMiniHeart(at center: CGPoint, size s: CGFloat, in ctx: CGContext, alpha: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: -s * 0.65))
        path.addCurve(to: CGPoint(x: -s, y: s * 0.25), control1: CGPoint(x: -s * 0.65, y: -s * 0.2), control2: CGPoint(x: -s, y: -s * 0.1))
        path.addArc(center: CGPoint(x: -s * 0.5, y: s * 0.25), radius: s * 0.5, startAngle: .pi, endAngle: 0, clockwise: true)
        path.addArc(center: CGPoint(x: s * 0.5, y: s * 0.25), radius: s * 0.5, startAngle: .pi, endAngle: 0, clockwise: true)
        path.addCurve(to: CGPoint(x: 0, y: -s * 0.65), control1: CGPoint(x: s, y: -s * 0.1), control2: CGPoint(x: s * 0.65, y: -s * 0.2))
        path.closeSubpath()

        ctx.addPath(path)
        ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.36, blue: 0.54, alpha: alpha).cgColor)
        ctx.fillPath()

        ctx.addPath(path)
        ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: alpha * 0.85).cgColor)
        ctx.setLineWidth(1.1)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawSnowman(_ sm: TownSnowman, groundY: CGFloat, in ctx: CGContext, alpha: CGFloat) {
        let p = max(0, min(1, sm.progress))
        guard p > 0.02 else { return }

        let s = sm.scale
        let snowColor = NSColor(calibratedRed: 0.96, green: 0.98, blue: 1.0, alpha: alpha * 0.96).cgColor
        let outlineColor = NSColor(calibratedRed: 0.72, green: 0.82, blue: 0.94, alpha: alpha * 0.65).cgColor

        ctx.saveGState()

        // 1. Bottom snowball (builds 0.0 -> 0.45)
        let bProg = min(1.0, p / 0.45)
        let r1 = 6.2 * s * bProg
        let c1Y = groundY + r1 * 0.85
        let r1Rect = CGRect(x: sm.x - r1, y: c1Y - r1, width: r1 * 2, height: r1 * 2)
        ctx.setFillColor(snowColor)
        ctx.fillEllipse(in: r1Rect)
        ctx.setStrokeColor(outlineColor)
        ctx.setLineWidth(0.7)
        ctx.strokeEllipse(in: r1Rect)

        // 2. Top head snowball (builds 0.45 -> 0.85)
        if p > 0.45 {
            let hProg = min(1.0, (p - 0.45) / 0.40)
            let r2 = 4.3 * s * hProg
            let c2Y = c1Y + r1 + r2 * 0.62
            let r2Rect = CGRect(x: sm.x - r2, y: c2Y - r2, width: r2 * 2, height: r2 * 2)
            ctx.setFillColor(snowColor)
            ctx.fillEllipse(in: r2Rect)
            ctx.setStrokeColor(outlineColor)
            ctx.strokeEllipse(in: r2Rect)

            // 3. Scarf, eyes, carrot nose, and tiny bucket hat (0.85 -> 1.0)
            if p > 0.82 {
                let dAlpha = min(1.0, (p - 0.82) / 0.18) * alpha

                // Cozy scarf around neck
                let neckY = c2Y - r2 + 0.6
                let scarfColor = NSColor(calibratedHue: sm.scarfHue, saturation: 0.78, brightness: 0.88, alpha: dAlpha).cgColor
                ctx.setStrokeColor(scarfColor)
                ctx.setLineCap(.round)
                ctx.setLineWidth(2.2 * s)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: sm.x - r2 * 0.85, y: neckY))
                ctx.addLine(to: CGPoint(x: sm.x + r2 * 0.85, y: neckY))
                ctx.move(to: CGPoint(x: sm.x + r2 * 0.45, y: neckY))
                ctx.addLine(to: CGPoint(x: sm.x + r2 * 0.75, y: neckY - 3.8 * s))
                ctx.strokePath()

                // Coal eyes
                ctx.setFillColor(NSColor(calibratedWhite: 0.12, alpha: dAlpha).cgColor)
                ctx.fillEllipse(in: CGRect(x: sm.x - 1.8 * s, y: c2Y + 0.6 * s, width: 1.2 * s, height: 1.2 * s))
                ctx.fillEllipse(in: CGRect(x: sm.x + 0.6 * s, y: c2Y + 0.6 * s, width: 1.2 * s, height: 1.2 * s))

                // Carrot nose
                ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.50, blue: 0.12, alpha: dAlpha).cgColor)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: sm.x, y: c2Y - 0.4 * s))
                ctx.addLine(to: CGPoint(x: sm.x + 3.2 * s, y: c2Y - 1.0 * s))
                ctx.addLine(to: CGPoint(x: sm.x, y: c2Y - 1.5 * s))
                ctx.closePath()
                ctx.fillPath()

                // Tiny bucket hat
                ctx.setFillColor(NSColor(calibratedRed: 0.76, green: 0.22, blue: 0.24, alpha: dAlpha).cgColor)
                let hatY = c2Y + r2 - 0.8 * s
                let hat = CGMutablePath()
                hat.move(to: CGPoint(x: sm.x - 3.0 * s, y: hatY))
                hat.addLine(to: CGPoint(x: sm.x - 2.3 * s, y: hatY + 3.8 * s))
                hat.addLine(to: CGPoint(x: sm.x + 2.3 * s, y: hatY + 3.8 * s))
                hat.addLine(to: CGPoint(x: sm.x + 3.0 * s, y: hatY))
                hat.closeSubpath()
                ctx.addPath(hat)
                ctx.fillPath()
            }
        }

        ctx.restoreGState()
    }

    // MARK: - 暮らしの描画

    /// 煙の丸い粒。グラデーションを毎回 GPU に描かせず、焼いた画像を貼る
    private static let smokeSprite: CGImage? = {
        let px = 64
        guard let c = CGContext(
            data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else { return nil }
        let col = { (a: CGFloat) in CGColor(red: 0.86, green: 0.87, blue: 0.92, alpha: a) }
        guard let g = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [col(0.9), col(0.45), col(0.0)] as CFArray,
            locations: [0.0, 0.5, 1.0]
        ) else { return nil }
        let ctr = CGPoint(x: px / 2, y: px / 2)
        c.drawRadialGradient(g, startCenter: ctr, startRadius: 0, endCenter: ctr, endRadius: CGFloat(px) / 2, options: [])
        return c.makeImage()
    }()

    private func drawChimney(_ b: TownBuilding, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let cx = b.x + b.chimneyOffset
        let rY = buildingRoofY(b, at: cx)
        let shadeFactor = 0.7 + b.shade * 2.5
        ctx.setFillColor(NSColor(
            calibratedRed: min(0.5, lighting.buildingTintR * shadeFactor * 0.85),
            green: min(0.52, lighting.buildingTintG * shadeFactor * 0.85),
            blue: min(0.6, lighting.buildingTintB * shadeFactor * 0.85),
            alpha: alpha
        ).cgColor)
        ctx.fill(CGRect(x: cx - 2.5, y: rY - 1, width: 5, height: 8.5))
        ctx.fill(CGRect(x: cx - 3.1, y: rY + 6.4, width: 6.2, height: 1.4))

        // 暖炉の温もり: 夕方・夜はほのかな明かりが漏れる
        let warm = lighting.windowLightAlpha * 0.16
        if warm > 0.03, let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.45, alpha: warm * alpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.74, blue: 0.40, alpha: 0).cgColor
            ] as CFArray,
            locations: [0, 1]
        ) {
            let c = CGPoint(x: cx, y: rY + 7.5)
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: 8, options: [])
        }

        if b.snowDepth > 0.3 {
            ctx.setFillColor(NSColor(calibratedRed: 0.94, green: 0.97, blue: 1.0, alpha: alpha * 0.92).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - 3.2, y: rY + 7.4, width: 6.4, height: min(2.6, b.snowDepth * 0.5)))
        }
    }

    private func drawSmoke(in ctx: CGContext, alpha: CGFloat) {
        guard !smoke.isEmpty, let sprite = MiniTownEngine.smokeSprite else { return }
        for sp in smoke {
            let t = sp.age / sp.life
            let fadeIn = min(1, sp.age / 0.6)
            let a = sp.peak * alpha * fadeIn * pow(1 - t, 1.4)
            guard a > 0.004 else { continue }
            ctx.setAlpha(a)
            ctx.draw(sprite, in: CGRect(x: sp.x - sp.radius, y: sp.y - sp.radius, width: sp.radius * 2, height: sp.radius * 2))
        }
    }

    private func drawClothesline(_ b: TownBuilding, in ctx: CGContext, alpha: CGFloat) {
        let isBalcony = b.isBalconyLaundry
        let floorY = isBalcony ? b.balconyY : b.height
        let x0 = isBalcony ? (b.x + 5) : (b.x + 6)
        let x1 = isBalcony ? (b.x + b.width - 5) : (b.x + b.width - 6)
        let poleH: CGFloat = isBalcony ? 7.8 : 6.4
        let lineY = floorY + poleH

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // ベランダの場合：奥の掃き出し窓＋張り出した床板を描画
        if isBalcony {
            let doorW: CGFloat = 8.0
            let doorH: CGFloat = 9.5
            let doorX = b.x + b.width * 0.5 - doorW * 0.5
            let doorGlow = b.laundryPersonFade > 0.05 ? 0.52 : 0.20
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.62, alpha: alpha * doorGlow).cgColor)
            ctx.fill(CGRect(x: doorX, y: floorY, width: doorW, height: doorH))

            // ベランダ床板
            ctx.setFillColor(NSColor(calibratedRed: 0.14, green: 0.16, blue: 0.22, alpha: alpha * 0.96).cgColor)
            ctx.fill(CGRect(x: x0 - 2.0, y: floorY - 1.4, width: (x1 - x0) + 4.0, height: 1.6))
        }

        // 物干し竿(支柱 + 竿)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.16, green: 0.17, blue: 0.23, alpha: alpha * 0.85).cgColor)
        ctx.setLineWidth(1.0)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x0, y: floorY))
        ctx.addLine(to: CGPoint(x: x0, y: lineY + 0.6))
        ctx.move(to: CGPoint(x: x1, y: floorY))
        ctx.addLine(to: CGPoint(x: x1, y: lineY + 0.6))
        ctx.strokePath()
        ctx.setStrokeColor(NSColor(calibratedRed: 0.42, green: 0.45, blue: 0.54, alpha: alpha * 0.65).cgColor)
        ctx.setLineWidth(0.8)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x0, y: lineY + 0.6))
        ctx.addLine(to: CGPoint(x: x1, y: lineY + 0.6))
        ctx.strokePath()

        // 干す・取り込む作業中の小さな住人シルエット
        if b.laundryPersonFade > 0.02 {
            let pAlpha = alpha * b.laundryPersonFade * 0.94
            let progress = max(0, min(1, b.laundryAmount))
            let workerX = x0 + 4.0 + (x1 - x0 - 8.0) * (1.0 - progress)
            let reachFreq: CGFloat = b.laundryIsRetrieving ? 15.0 : 7.5
            let reach = (sin(clock * reachFreq + b.laundrySeed) + 1.0) * 0.5

            // 体
            ctx.setFillColor(NSColor(calibratedRed: 0.14, green: 0.16, blue: 0.22, alpha: pAlpha).cgColor)
            let body = CGMutablePath()
            body.move(to: CGPoint(x: workerX - 1.8, y: floorY + 7.2))
            body.addLine(to: CGPoint(x: workerX + 1.8, y: floorY + 7.2))
            body.addLine(to: CGPoint(x: workerX + 2.3, y: floorY))
            body.addLine(to: CGPoint(x: workerX - 2.3, y: floorY))
            body.closeSubpath()
            ctx.addPath(body)
            ctx.fillPath()

            // 頭
            ctx.fillEllipse(in: CGRect(x: workerX - 1.8, y: floorY + 7.2, width: 3.6, height: 3.6))

            // 竿へ向かって伸ばす両腕（干す／取り込む動作）
            ctx.setStrokeColor(NSColor(calibratedRed: 0.34, green: 0.38, blue: 0.48, alpha: pAlpha).cgColor)
            ctx.setLineWidth(1.1)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: workerX - 1.3, y: floorY + 6.4))
            ctx.addLine(to: CGPoint(x: workerX - 2.4, y: floorY + 6.8 + reach * 2.2))
            ctx.move(to: CGPoint(x: workerX + 1.3, y: floorY + 6.4))
            ctx.addLine(to: CGPoint(x: workerX + 2.4, y: floorY + 6.8 + (1 - reach) * 2.2))
            ctx.strokePath()
        }

        // 洗濯物(Tシャツ・ズボン・タオル・スカートのシルエットを描き分け)
        let n = min(b.laundryHues.count, max(3, Int((x1 - x0) / 10)))
        let mid = b.x + b.width * 0.5
        let span = (x1 - x0) / CGFloat(max(1, n))
        let sats: [CGFloat] = [0.58, 0.45, 0.52, 0.64]
        let bris: [CGFloat] = [0.90, 0.84, 0.93, 0.88]
        for i in 0..<n {
            let c = 0.5 * CGFloat(n - 1 - i) / CGFloat(max(1, n - 1))
            let v = max(0, min(1, (b.laundryAmount - c) / 0.5))
            guard v > 0.02 else { continue }

            let cx = x0 + (CGFloat(i) + 0.5) * span
            let scale = 0.4 + 0.6 * v
            let slide = (1 - v) * (cx < mid ? -5.0 : 5.0)
            let lift = (1 - v) * 2.0
            let rushing = v < 0.98
            let jitter = rushing ? sin(clock * 32 + CGFloat(i) * 2.0) * 0.6 * (1 - v) : 0
            let gust = sin(clock * 6.5 + b.laundrySeed + CGFloat(i)) * abs(windNow) * 0.8
            let sway = sin(clock * 2.3 + b.laundrySeed + CGFloat(i) * 1.3) * 0.85 + windNow * 2.8 + gust + jitter
            let topY = lineY + 0.4 + lift
            let px = cx + slide

            // Rotate slightly around the clothespin point so the garment swings naturally in the wind
            let swingAngle = max(-0.55, min(0.55, sway * 0.14))
            ctx.saveGState()
            ctx.translateBy(x: px, y: topY)
            ctx.rotate(by: swingAngle)
            ctx.scaleBy(x: scale, y: scale)

            let path = CGMutablePath()
            switch i % 4 {
            case 0:
                // T-shirt with tiny sleeves
                path.move(to: CGPoint(x: -1.6, y: 0))
                path.addLine(to: CGPoint(x: 1.6, y: 0))
                path.addLine(to: CGPoint(x: 3.1, y: -1.4))
                path.addLine(to: CGPoint(x: 2.3, y: -2.4))
                path.addLine(to: CGPoint(x: 1.7, y: -1.8))
                path.addLine(to: CGPoint(x: 1.7, y: -5.2))
                path.addLine(to: CGPoint(x: -1.7, y: -5.2))
                path.addLine(to: CGPoint(x: -1.7, y: -1.8))
                path.addLine(to: CGPoint(x: -2.3, y: -2.4))
                path.addLine(to: CGPoint(x: -3.1, y: -1.4))
                path.closeSubpath()
            case 1:
                // Trousers / pants with two legs
                path.move(to: CGPoint(x: -1.8, y: 0))
                path.addLine(to: CGPoint(x: 1.8, y: 0))
                path.addLine(to: CGPoint(x: 2.0, y: -5.8))
                path.addLine(to: CGPoint(x: 0.4, y: -5.8))
                path.addLine(to: CGPoint(x: 0.0, y: -2.3))
                path.addLine(to: CGPoint(x: -0.4, y: -5.8))
                path.addLine(to: CGPoint(x: -2.0, y: -5.8))
                path.closeSubpath()
            case 2:
                // Bath towel (soft rounded rectangle)
                path.addRoundedRect(in: CGRect(x: -2.0, y: -5.4, width: 4.0, height: 5.4), cornerWidth: 0.6, cornerHeight: 0.6)
            default:
                // Flared skirt / dress
                path.move(to: CGPoint(x: -1.4, y: 0))
                path.addLine(to: CGPoint(x: 1.4, y: 0))
                path.addLine(to: CGPoint(x: 2.7, y: -5.4))
                path.addLine(to: CGPoint(x: -2.7, y: -5.4))
                path.closeSubpath()
            }

            ctx.addPath(path)
            ctx.setFillColor(NSColor(
                calibratedHue: b.laundryHues[i],
                saturation: sats[i % 4],
                brightness: bris[i % 4],
                alpha: alpha * 0.92 * min(1, v * 2)
            ).cgColor)
            ctx.fillPath()

            // Tiny clothespin dot at the line
            ctx.setFillColor(NSColor(calibratedWhite: 0.95, alpha: alpha * 0.75 * min(1, v * 2)).cgColor)
            ctx.fillEllipse(in: CGRect(x: -0.5, y: -0.4, width: 1.0, height: 1.0))
            ctx.restoreGState()
        }

        // ベランダ手すり（一番手前に描いて住人と洗濯物がベランダの「中」にいる立体感を出す）
        if isBalcony {
            let railTopY = floorY + 4.4
            let railLeft = x0 - 1.8
            let railRight = x1 + 1.8
            ctx.setStrokeColor(NSColor(calibratedRed: 0.26, green: 0.30, blue: 0.38, alpha: alpha * 0.88).cgColor)
            ctx.setLineWidth(1.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: railLeft, y: railTopY))
            ctx.addLine(to: CGPoint(x: railRight, y: railTopY))
            ctx.strokePath()

            ctx.setLineWidth(0.65)
            ctx.beginPath()
            var rx = railLeft
            while rx <= railRight + 0.5 {
                ctx.move(to: CGPoint(x: rx, y: floorY))
                ctx.addLine(to: CGPoint(x: rx, y: railTopY))
                rx += 4.2
            }
            ctx.strokePath()
        }

        ctx.restoreGState()
    }

    private func drawTramStop(_ stop: TramStop, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let x = stop.x
        let ink = NSColor(calibratedRed: 0.14, green: 0.17, blue: 0.24, alpha: alpha * 0.92)
        let trim = NSColor(calibratedRed: 0.34, green: 0.40, blue: 0.50, alpha: alpha * 0.72)
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 屋根の下の温かい待合照明
        if lighting.windowLightAlpha > 0.25, let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                NSColor(calibratedRed: 1.0, green: 0.87, blue: 0.58, alpha: 0.28 * alpha * lighting.windowLightAlpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.50, alpha: 0).cgColor
            ] as CFArray,
            locations: [0, 1]
        ) {
            let c = CGPoint(x: x, y: 18)
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: 20, options: [])
        }

        // 半透明の背面ガラスパネル(電停シェルター感)
        let glassRect = CGRect(x: x - 11.5, y: 2.5, width: 23, height: 17.5)
        ctx.setFillColor(NSColor(calibratedRed: 0.62, green: 0.76, blue: 0.90, alpha: alpha * 0.16).cgColor)
        ctx.fill(glassRect)
        ctx.setStrokeColor(trim.cgColor)
        ctx.setLineWidth(0.75)
        ctx.stroke(glassRect)

        // 支柱 + 緩やかな傾斜屋根
        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineWidth(1.4)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x - 11.5, y: 0))
        ctx.addLine(to: CGPoint(x: x - 11.5, y: 20.5))
        ctx.move(to: CGPoint(x: x + 11.5, y: 0))
        ctx.addLine(to: CGPoint(x: x + 11.5, y: 20.5))
        ctx.strokePath()

        let roof = CGMutablePath()
        roof.move(to: CGPoint(x: x - 14.5, y: 20.0))
        roof.addLine(to: CGPoint(x: x + 14.5, y: 21.4))
        roof.addLine(to: CGPoint(x: x + 14.5, y: 23.0))
        roof.addLine(to: CGPoint(x: x - 14.5, y: 21.8))
        roof.closeSubpath()
        ctx.addPath(roof)
        ctx.setFillColor(ink.cgColor)
        ctx.fillPath()

        // 屋根裏の小さな蛍光灯バー
        if lighting.windowLightAlpha > 0.25 {
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.93, blue: 0.74, alpha: 0.85 * alpha * lighting.windowLightAlpha).cgColor)
            ctx.fill(CGRect(x: x - 5.5, y: 19.8, width: 11, height: 1.0))
        }

        // 木製ベンチ(座面 + 背もたれ)
        ctx.setFillColor(NSColor(calibratedRed: 0.44, green: 0.32, blue: 0.22, alpha: alpha * 0.92).cgColor)
        ctx.fill(CGRect(x: x - 7.5, y: 5.0, width: 15, height: 1.4))
        ctx.fill(CGRect(x: x - 7.5, y: 7.4, width: 15, height: 1.2))
        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineWidth(0.9)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x - 6.2, y: 8.6))
        ctx.addLine(to: CGPoint(x: x - 6.2, y: 0))
        ctx.move(to: CGPoint(x: x + 6.2, y: 8.6))
        ctx.addLine(to: CGPoint(x: x + 6.2, y: 0))
        ctx.strokePath()

        // レトロ電停標識ポール
        let poleX = x + 17.5
        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineWidth(1.2)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: poleX, y: 0))
        ctx.addLine(to: CGPoint(x: poleX, y: 16.5))
        ctx.strokePath()

        let signRect = CGRect(x: poleX - 3.0, y: 15.6, width: 6.0, height: 6.0)
        ctx.setFillColor(NSColor(calibratedRed: 0.18, green: 0.42, blue: 0.36, alpha: alpha * 0.95).cgColor)
        ctx.fillEllipse(in: signRect)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.94, green: 0.92, blue: 0.86, alpha: alpha * 0.85).cgColor)
        ctx.setLineWidth(0.8)
        ctx.strokeEllipse(in: signRect)
        ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.94, blue: 0.88, alpha: alpha * 0.9).cgColor)
        ctx.fill(CGRect(x: poleX - 1.6, y: 18.1, width: 3.2, height: 1.1))

        ctx.restoreGState()
    }

    private func dogHopOffset(for p: TownPerson, weather: WeatherType) -> CGFloat {
        if p.chatPartnerID != nil {
            return pow(max(0, sin(p.dogHop)), 4) * 3.0
        } else if weather.isSnowy && !p.standing {
            return abs(sin(p.dogHop)) * 3.0
        }
        return 0
    }

    private func drawDog(_ p: TownPerson, groundY: CGFloat, in ctx: CGContext, alpha: CGFloat, weather: WeatherType) {
        let coats: [NSColor] = [
            NSColor(calibratedRed: 0.24, green: 0.18, blue: 0.14, alpha: alpha * 0.96),
            NSColor(calibratedRed: 0.78, green: 0.62, blue: 0.42, alpha: alpha * 0.96),
            NSColor(calibratedRed: 0.88, green: 0.86, blue: 0.84, alpha: alpha * 0.96)
        ]
        let collarColors: [NSColor] = [
            NSColor(calibratedRed: 0.90, green: 0.28, blue: 0.28, alpha: alpha * 0.95),
            NSColor(calibratedRed: 0.24, green: 0.56, blue: 0.88, alpha: alpha * 0.95),
            NSColor(calibratedRed: 0.92, green: 0.56, blue: 0.20, alpha: alpha * 0.95)
        ]
        let coat = coats[p.dogCoat % coats.count]
        let collarColor = collarColors[p.dogCoat % collarColors.count]
        let chatting = p.chatPartnerID != nil
        let hop = dogHopOffset(for: p, weather: weather)

        ctx.saveGState()
        ctx.translateBy(x: p.dogX, y: groundY + hop)
        ctx.scaleBy(x: p.direction, y: 1)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setFillColor(coat.cgColor)
        ctx.setStrokeColor(coat.cgColor)

        // 4本脚(前後を逆位相でトコトコ)
        let swing = p.standing ? 0 : sin(p.dogPhase) * 1.8
        ctx.setLineWidth(1.15)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 1.9, y: 2.8))
        ctx.addLine(to: CGPoint(x: 1.9 + swing, y: 0))
        ctx.move(to: CGPoint(x: 0.6, y: 2.8))
        ctx.addLine(to: CGPoint(x: 0.6 - swing, y: 0))
        ctx.move(to: CGPoint(x: -2.4, y: 2.8))
        ctx.addLine(to: CGPoint(x: -2.4 - swing, y: 0))
        ctx.move(to: CGPoint(x: -3.4, y: 2.8))
        ctx.addLine(to: CGPoint(x: -3.4 + swing, y: 0))
        ctx.strokePath()

        // くるんと上がったしっぽ(ブンブン振る)
        let wag = sin(p.dogTail) * (chatting ? 2.8 : 1.5)
        ctx.setLineWidth(1.25)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: -3.6, y: 4.5))
        ctx.addQuadCurve(to: CGPoint(x: -5.6 + wag * 0.35, y: 7.4 + wag * 0.3), control: CGPoint(x: -5.8, y: 5.2))
        ctx.strokePath()

        // 胴体
        ctx.fillEllipse(in: CGRect(x: -4.0, y: 2.1, width: 6.8, height: 3.7))

        // 首輪(アクセントカラーで犬らしさアップ)
        ctx.setStrokeColor(collarColor.cgColor)
        ctx.setLineWidth(1.2)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 1.4, y: 4.9))
        ctx.addLine(to: CGPoint(x: 2.8, y: 3.7))
        ctx.strokePath()

        // 頭 + マズル(鼻先)
        ctx.setFillColor(coat.cgColor)
        ctx.fillEllipse(in: CGRect(x: 1.7, y: 3.8, width: 3.7, height: 3.3))
        ctx.fillEllipse(in: CGRect(x: 4.2, y: 4.1, width: 2.4, height: 1.8))

        // ちょこんとした黒い鼻と目
        ctx.setFillColor(NSColor(calibratedWhite: 0.08, alpha: alpha * 0.95).cgColor)
        ctx.fillEllipse(in: CGRect(x: 5.9, y: 4.9, width: 1.0, height: 0.9))
        let eyeColor = p.dogCoat == 0
            ? NSColor(calibratedRed: 0.95, green: 0.90, blue: 0.78, alpha: alpha * 0.85)
            : NSColor(calibratedWhite: 0.10, alpha: alpha * 0.95)
        ctx.setFillColor(eyeColor.cgColor)
        ctx.fillEllipse(in: CGRect(x: 4.0, y: 5.5, width: 0.9, height: 0.9))

        // 耳(犬種っぽく少し大きめの立ち耳/垂れ耳)
        ctx.setFillColor(coat.cgColor)
        let ear = CGMutablePath()
        if p.dogCoat == 1 {
            // 柴犬風のピンとした三角耳
            ear.move(to: CGPoint(x: 2.2, y: 6.5))
            ear.addLine(to: CGPoint(x: 2.4, y: 8.6))
            ear.addLine(to: CGPoint(x: 3.8, y: 6.8))
            ear.closeSubpath()
        } else {
            // 少し丸みのある垂れ耳
            ear.addEllipse(in: CGRect(x: 1.6, y: 4.4, width: 1.6, height: 2.8))
        }
        ctx.addPath(ear)
        ctx.fillPath()

        ctx.restoreGState()
    }

    private func drawLeash(_ p: TownPerson, personGroundY: CGFloat, dogGroundY: CGFloat, in ctx: CGContext, alpha: CGFloat, weather: WeatherType) {
        let hop = dogHopOffset(for: p, weather: weather)
        let hand = CGPoint(x: p.x + p.direction * 2.6, y: personGroundY + p.height * 0.50)
        let collar = CGPoint(x: p.dogX + p.direction * 2.0, y: dogGroundY + hop + 4.4)
        let mid = CGPoint(x: (hand.x + collar.x) * 0.5, y: min(hand.y, collar.y) - 1.6)
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.80, green: 0.64, blue: 0.42, alpha: alpha * 0.78).cgColor)
        ctx.setLineWidth(0.75)
        ctx.beginPath()
        ctx.move(to: hand)
        ctx.addQuadCurve(to: collar, control: mid)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawPicnicSheet(_ spot: PicnicSpot, in ctx: CGContext, alpha: CGFloat) {
        let a = spot.amount
        guard a > 0.02 else { return }
        let w = 22 * a
        ctx.saveGState()
        ctx.setFillColor(NSColor(calibratedHue: spot.hue, saturation: 0.5, brightness: 0.9, alpha: alpha * 0.88 * min(1, a * 1.6)).cgColor)
        ctx.addPath(CGPath(roundedRect: CGRect(x: spot.x - w * 0.5, y: 0, width: w, height: 1.9), cornerWidth: 0.9, cornerHeight: 0.9, transform: nil))
        ctx.fillPath()
        ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: alpha * 0.35 * a).cgColor)
        ctx.setLineWidth(0.5)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: spot.x - w * 0.5 + 1, y: 1.0))
        ctx.addLine(to: CGPoint(x: spot.x + w * 0.5 - 1, y: 1.0))
        ctx.strokePath()

        // ちいさなお弁当かご
        if a > 0.85 {
            ctx.setFillColor(NSColor(calibratedRed: 0.62, green: 0.46, blue: 0.30, alpha: alpha * 0.9).cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: spot.x - 1.8, y: 1.7, width: 3.6, height: 2.2), cornerWidth: 0.8, cornerHeight: 0.8, transform: nil))
            ctx.fillPath()
        }
        ctx.restoreGState()
    }

    private func drawLeafPile(_ pile: LeafPile, in ctx: CGContext, alpha: CGFloat) {
        let a = max(0, min(1, pile.amount))
        guard a > 0.02 else { return }

        ctx.saveGState()

        // 焼き芋のほのかな熾火
        if pile.isBurning, let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                NSColor(calibratedRed: 1.0, green: 0.62, blue: 0.28, alpha: (0.24 + 0.05 * sin(pile.glowPhase)) * alpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.55, blue: 0.22, alpha: 0).cgColor
            ] as CFArray,
            locations: [0, 1]
        ) {
            let c = CGPoint(x: pile.x, y: 3.0)
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: 13, options: [])
        }

        let spots: [(CGFloat, CGFloat)] = [
            (-4.5, 0.6), (-3.0, 1.6), (-1.2, 2.4), (0.8, 2.9), (2.6, 2.1), (4.2, 1.0),
            (-2.2, 0.4), (0.2, 1.1), (2.0, 0.5), (-0.6, 3.7), (1.4, 3.9), (3.4, 0.3)
        ]
        let hues: [CGFloat] = [0.03, 0.06, 0.09, 0.12, 0.05]
        let visible = Int(ceil(a * CGFloat(spots.count)))
        for (idx, pt) in spots.prefix(visible).enumerated() {
            let c = CGPoint(x: pile.x + pt.0 * (0.55 + 0.45 * a), y: pt.1 * a + 0.8)
            ctx.saveGState()
            ctx.translateBy(x: c.x, y: c.y)
            ctx.rotate(by: CGFloat(idx) * 0.9)
            ctx.setFillColor(NSColor(
                calibratedHue: hues[idx % hues.count],
                saturation: 0.62 + 0.1 * CGFloat(idx % 3) / 2,
                brightness: 0.82 + 0.08 * CGFloat((idx + 1) % 3) / 2,
                alpha: alpha * 0.9
            ).cgColor)
            let lw = 2.6 * (0.7 + 0.3 * a)
            ctx.fillEllipse(in: CGRect(x: -lw * 0.5, y: -0.8, width: lw, height: 1.6))
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    private func drawShopfront(_ b: TownBuilding, inShopCount: Int, cafeOpen: Bool, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let shopLeft = b.x + 4
        let shopRight = b.x + b.width - 4
        let shopW = shopRight - shopLeft
        guard shopW >= 32 else { return }

        let doorCenterX = b.x + b.shopDoorOffset
        let doorW: CGFloat = 6.8
        let doorH: CGFloat = 13.5
        let winLeft = shopLeft + 0.8
        let winW = max(16, (doorCenterX - doorW * 0.5) - winLeft - 2.6)
        let winH: CGFloat = 12.2
        let winY: CGFloat = 2.0

        ctx.saveGState()

        let winRect = CGRect(x: winLeft, y: winY, width: winW, height: winH)

        if cafeOpen {
            // 夕方〜夜はカフェの前がふんわり明るく照らされる
            let warmGlow = max(0.36, lighting.windowLightAlpha)
            if let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.50, alpha: 0.26 * warmGlow * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.80, blue: 0.45, alpha: 0).cgColor
                ] as CFArray,
                locations: [0, 1]
            ) {
                let glowC = CGPoint(x: winLeft + winW * 0.5, y: winY + winH * 0.5)
                ctx.drawRadialGradient(grad, startCenter: glowC, startRadius: 2, endCenter: glowC, endRadius: winW * 0.95, options: [])
            }

            // 温かいカフェのショーウィンドウ
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.86, blue: 0.56, alpha: (0.50 + 0.44 * warmGlow) * alpha).cgColor)
            ctx.fill(winRect)

            // 窓の中をクリップしてカフェ客 or 本屋の立ち読み客を描画
            ctx.saveGState()
            ctx.clip(to: winRect)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            let totalGuests = min(2, b.shopResidentGuests + inShopCount)
            let silColor = NSColor(calibratedRed: 0.24, green: 0.15, blue: 0.11, alpha: alpha * 0.88).cgColor
            let phase = b.shopCafePhase

            if b.shopKind == .bookstore {
                // 2段の木製本棚＋色とりどりの背表紙の本
                let shelfColor = NSColor(calibratedRed: 0.40, green: 0.25, blue: 0.14, alpha: alpha * 0.78).cgColor
                let bookHues: [CGFloat] = [0.02, 0.09, 0.15, 0.34, 0.56, 0.62, 0.85]
                for row in 0..<2 {
                    let sy = winY + 2.8 + CGFloat(row) * 4.8
                    ctx.setFillColor(shelfColor)
                    ctx.fill(CGRect(x: winLeft + 1.0, y: sy, width: winW - 2.0, height: 0.9))

                    var bx = winLeft + 1.6
                    var bi = row * 5
                    while bx < winLeft + winW - 2.6 {
                        let bw: CGFloat = (bi % 3 == 0) ? 1.8 : 1.3
                        let bh: CGFloat = (bi % 2 == 0) ? 3.4 : 2.9
                        ctx.setFillColor(NSColor(
                            calibratedHue: bookHues[bi % bookHues.count],
                            saturation: 0.52,
                            brightness: 0.72,
                            alpha: alpha * 0.72
                        ).cgColor)
                        ctx.fill(CGRect(x: bx, y: sy + 0.9, width: bw, height: bh))
                        bx += bw + 0.45
                        bi += 1
                    }
                }

                // 窓越しに立ち読みしているシルエット（1〜2人）
                if totalGuests >= 1 {
                    let rx = winLeft + winW * (totalGuests >= 2 ? 0.34 : 0.48)
                    drawBookstoreBrowser(
                        x: rx, winBottomY: winY, facing: 1,
                        phase: phase, silColor: silColor, alpha: alpha, in: ctx
                    )
                }
                if totalGuests >= 2 && winW >= 20 {
                    let rx = winLeft + winW * 0.72
                    drawBookstoreBrowser(
                        x: rx, winBottomY: winY, facing: -1,
                        phase: phase + 2.1, silColor: silColor, alpha: alpha, in: ctx
                    )
                }
            } else {
                let tableX = winLeft + winW * 0.5
                let tableTopY = winY + 4.4
                let cupColor = NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.92, alpha: alpha * 0.94).cgColor

                // カフェテーブル
                ctx.setFillColor(NSColor(calibratedRed: 0.36, green: 0.22, blue: 0.14, alpha: alpha * 0.88).cgColor)
                ctx.fill(CGRect(x: tableX - 5.2, y: tableTopY - 1.1, width: 10.4, height: 1.2))
                ctx.fill(CGRect(x: tableX - 0.6, y: winY, width: 1.2, height: tableTopY - winY - 1.0))

                if totalGuests >= 1 {
                    let gx = tableX - 5.6
                    let sipping = max(0, sin(phase * 0.72) - 0.55) / 0.45
                    let nodding = totalGuests >= 2 ? max(0, sin(phase * 3.4)) * 0.65 : 0
                    drawCafeGuest(
                        seatX: gx, tableTopY: tableTopY, winBottomY: winY,
                        facing: 1, sip: sipping, nod: nodding,
                        phase: phase, silColor: silColor, cupColor: cupColor, alpha: alpha, in: ctx
                    )
                }
                if totalGuests >= 2 && winW >= 20 {
                    let gx = tableX + 5.6
                    let sipping = max(0, sin(phase * 0.68 + 2.6) - 0.58) / 0.42
                    let nodding = max(0, sin(phase * 3.4 + .pi)) * 0.65
                    drawCafeGuest(
                        seatX: gx, tableTopY: tableTopY, winBottomY: winY,
                        facing: -1, sip: sipping, nod: nodding,
                        phase: phase + 1.4, silColor: silColor, cupColor: cupColor, alpha: alpha, in: ctx
                    )
                }
            }

            // ガラス窓の淡い斜め反射ライン
            ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.22 * alpha).cgColor)
            ctx.setLineWidth(1.2)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: winLeft + 2.5, y: winY + winH - 1.0))
            ctx.addLine(to: CGPoint(x: winLeft + 6.5, y: winY + winH - 5.0))
            ctx.strokePath()
            ctx.restoreGState()
        } else {
            // 深夜は閉店: 暗いガラス＋下りたブラインド
            ctx.setFillColor(NSColor(calibratedRed: 0.08, green: 0.10, blue: 0.16, alpha: alpha * 0.92).cgColor)
            ctx.fill(winRect)
            ctx.setStrokeColor(NSColor(calibratedRed: 0.18, green: 0.21, blue: 0.28, alpha: alpha * 0.55).cgColor)
            ctx.setLineWidth(0.6)
            for row in 1...4 {
                let ly = winY + winH - CGFloat(row) * 2.4
                ctx.beginPath()
                ctx.move(to: CGPoint(x: winLeft + 1, y: ly))
                ctx.addLine(to: CGPoint(x: winLeft + winW - 1, y: ly))
                ctx.strokePath()
            }
        }

        // 窓枠
        ctx.setStrokeColor(NSColor(calibratedRed: 0.30, green: 0.20, blue: 0.14, alpha: alpha * 0.92).cgColor)
        ctx.setLineWidth(0.95)
        ctx.stroke(winRect)

        // 木のドア(営業中の出入り時に温かい光が漏れる、深夜は消灯)
        let doorRect = CGRect(x: doorCenterX - doorW * 0.5, y: 0.5, width: doorW, height: doorH)
        ctx.setFillColor(NSColor(calibratedRed: 0.26, green: 0.18, blue: 0.12, alpha: alpha * 0.95).cgColor)
        ctx.fill(doorRect)
        if cafeOpen && b.shopDoorOpen > 0.04 {
            let openW = (doorW - 1.4) * b.shopDoorOpen
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.58, alpha: (0.65 + 0.3 * b.shopDoorOpen) * alpha).cgColor)
            ctx.fill(CGRect(x: doorRect.minX + 0.7, y: 1.0, width: openW, height: doorH - 1.2))
        } else {
            let warmGlow = max(0.36, lighting.windowLightAlpha)
            let winCol = cafeOpen
                ? NSColor(calibratedRed: 1.0, green: 0.86, blue: 0.56, alpha: 0.58 * warmGlow * alpha)
                : NSColor(calibratedRed: 0.10, green: 0.13, blue: 0.20, alpha: 0.8 * alpha)
            ctx.setFillColor(winCol.cgColor)
            ctx.fill(CGRect(x: doorCenterX - 1.7, y: 7.8, width: 3.4, height: 4.0))
        }

        // ストライプのオーニング(日よけテント)
        let awningY: CGFloat = 14.6
        let awningH: CGFloat = 3.8
        let stripeCount = max(4, Int(shopW / 5.5))
        let stripeW = shopW / CGFloat(stripeCount)
        let dimFactor: CGFloat = cafeOpen ? 1.0 : 0.62
        let mainColor = NSColor(calibratedHue: b.shopAwningHue, saturation: 0.62, brightness: 0.78 * dimFactor, alpha: alpha * 0.94).cgColor
        let creamColor = NSColor(calibratedRed: 0.96 * dimFactor, green: 0.93 * dimFactor, blue: 0.86 * dimFactor, alpha: alpha * 0.92).cgColor
        for s in 0..<stripeCount {
            let sx = shopLeft + CGFloat(s) * stripeW
            ctx.setFillColor(s % 2 == 0 ? mainColor : creamColor)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: sx, y: awningY + awningH))
            p.addLine(to: CGPoint(x: sx + stripeW + 0.3, y: awningY + awningH))
            p.addLine(to: CGPoint(x: sx + stripeW + 0.3, y: awningY + 0.9))
            p.addQuadCurve(to: CGPoint(x: sx, y: awningY + 0.9), control: CGPoint(x: sx + stripeW * 0.5, y: awningY - 0.5))
            p.closeSubpath()
            ctx.addPath(p)
            ctx.fillPath()
        }

        ctx.restoreGState()
    }

    private func drawCafeGuest(
        seatX: CGFloat,
        tableTopY: CGFloat,
        winBottomY: CGFloat,
        facing dir: CGFloat,
        sip: CGFloat,
        nod: CGFloat,
        phase: CGFloat,
        silColor: CGColor,
        cupColor: CGColor,
        alpha: CGFloat,
        in ctx: CGContext
    ) {
        let shoulderY = tableTopY + 2.8
        let headX = seatX + dir * (0.4 + nod * 0.5 - sip * 0.3)
        let headY = shoulderY + 2.4 - nod * 0.45

        // 椅子の背もたれ
        ctx.setStrokeColor(silColor)
        ctx.setLineWidth(1.0)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: seatX - dir * 2.2, y: winBottomY))
        ctx.addLine(to: CGPoint(x: seatX - dir * 2.2, y: shoulderY + 0.8))
        ctx.strokePath()

        // 座った上半身シルエット
        ctx.setFillColor(silColor)
        let body = CGMutablePath()
        body.move(to: CGPoint(x: seatX - 1.8, y: shoulderY))
        body.addLine(to: CGPoint(x: seatX + 1.8, y: shoulderY))
        body.addLine(to: CGPoint(x: seatX + 2.2, y: winBottomY))
        body.addLine(to: CGPoint(x: seatX - 2.2, y: winBottomY))
        body.closeSubpath()
        ctx.addPath(body)
        ctx.fillPath()

        // 頭
        let hr: CGFloat = 1.85
        ctx.fillEllipse(in: CGRect(x: headX - hr, y: headY - hr, width: hr * 2, height: hr * 2))

        // マグカップの位置（テーブルの上 ⇔ 口元へ持ち上げ）
        let restCupX = seatX + dir * 3.4
        let restCupY = tableTopY + 0.9
        let mouthCupX = headX + dir * 1.9
        let mouthCupY = headY - 0.5
        let cupX = restCupX + (mouthCupX - restCupX) * sip
        let cupY = restCupY + (mouthCupY - restCupY) * sip

        // 腕（カップに伸ばす）
        ctx.setStrokeColor(silColor)
        ctx.setLineWidth(1.0)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: seatX + dir * 1.0, y: shoulderY - 0.8))
        ctx.addLine(to: CGPoint(x: cupX - dir * 0.6, y: cupY))
        ctx.strokePath()

        // 小さな白いマグカップ
        ctx.setFillColor(cupColor)
        ctx.fill(CGRect(x: cupX - 0.9, y: cupY - 0.7, width: 1.8, height: 1.7))

        // カップがテーブルにあるとき、ほんのり白い湯気がゆらゆら
        if sip < 0.25 {
            let sway = sin(phase * 2.8) * 0.6
            ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.45 * alpha * (1 - sip * 4)).cgColor)
            ctx.setLineWidth(0.55)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cupX, y: cupY + 1.2))
            ctx.addQuadCurve(to: CGPoint(x: cupX + sway, y: cupY + 3.4), control: CGPoint(x: cupX - sway, y: cupY + 2.3))
            ctx.strokePath()
        }
    }

    /// 本屋の窓越しに開いた本を持って立ち読みするシルエット（ときどきページをめくる）
    private func drawBookstoreBrowser(
        x: CGFloat,
        winBottomY: CGFloat,
        facing dir: CGFloat,
        phase: CGFloat,
        silColor: CGColor,
        alpha: CGFloat,
        in ctx: CGContext
    ) {
        let shoulderY = winBottomY + 7.6
        let pageTurn = max(0, sin(phase * 0.85) - 0.72) / 0.28 // ときどきページをめくる (0...1)
        let headX = x + dir * 0.55
        let headY = shoulderY + 2.2 - sin(phase * 0.45) * 0.25

        // 立っている体
        ctx.setFillColor(silColor)
        let body = CGMutablePath()
        body.move(to: CGPoint(x: x - 1.7, y: shoulderY))
        body.addLine(to: CGPoint(x: x + 1.7, y: shoulderY))
        body.addLine(to: CGPoint(x: x + 2.1, y: winBottomY))
        body.addLine(to: CGPoint(x: x - 2.1, y: winBottomY))
        body.closeSubpath()
        ctx.addPath(body)
        ctx.fillPath()

        // 少しうつむいた頭
        let hr: CGFloat = 1.8
        ctx.fillEllipse(in: CGRect(x: headX - hr, y: headY - hr, width: hr * 2, height: hr * 2))

        // 本を持つ腕
        let bookX = x + dir * 2.8
        let bookY = shoulderY - 1.6
        ctx.setStrokeColor(silColor)
        ctx.setLineWidth(1.0)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x + dir * 0.8, y: shoulderY - 0.8))
        ctx.addLine(to: CGPoint(x: bookX - dir * 0.4, y: bookY - 0.3 + pageTurn * 0.9))
        ctx.strokePath()

        // 開いた白い本（小さなV字シルエット＋ページめくり）
        ctx.setStrokeColor(NSColor(calibratedRed: 0.98, green: 0.97, blue: 0.92, alpha: alpha * 0.95).cgColor)
        ctx.setLineWidth(1.15)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: bookX - 1.6, y: bookY + 0.8))
        ctx.addLine(to: CGPoint(x: bookX, y: bookY))
        ctx.addLine(to: CGPoint(x: bookX + 1.6, y: bookY + 0.8))
        ctx.strokePath()

        // ページをめくる一瞬の白いページ弧
        if pageTurn > 0.1 {
            ctx.setLineWidth(0.75)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: bookX, y: bookY + 0.1))
            ctx.addLine(to: CGPoint(x: bookX - dir * (1.2 - pageTurn * 2.2), y: bookY + 1.5))
            ctx.strokePath()
        }
    }

    private func drawCyclist(
        _ c: TownCyclist,
        groundY: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting,
        weather: WeatherType
    ) {
        let baseY = groundY + 0.4
        let r: CGFloat = 3.4
        let frontX: CGFloat = 5.4
        let rearX: CGFloat = -5.4
        let wheelY: CGFloat = r

        ctx.saveGState()
        ctx.translateBy(x: c.x, y: baseY)
        ctx.scaleBy(x: c.direction, y: 1.0)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 夕方〜夜・悪天候時は小さな前照灯の光芒
        if lighting.headlightAlpha > 0.05 {
            let lampOrigin = CGPoint(x: frontX + 1.2, y: wheelY + 5.2)
            let beamPath = CGMutablePath()
            beamPath.move(to: CGPoint(x: lampOrigin.x, y: lampOrigin.y + 0.8))
            beamPath.addLine(to: CGPoint(x: lampOrigin.x + 36, y: lampOrigin.y + 6.5))
            beamPath.addLine(to: CGPoint(x: lampOrigin.x + 36, y: max(0, lampOrigin.y - 6.5)))
            beamPath.addLine(to: CGPoint(x: lampOrigin.x, y: lampOrigin.y - 0.8))
            beamPath.closeSubpath()

            ctx.saveGState()
            ctx.addPath(beamPath)
            ctx.clip()
            let cs = CGColorSpaceCreateDeviceRGB()
            let colors = [
                NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.80, alpha: 0.30 * alpha * lighting.headlightAlpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.75, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
                ctx.drawLinearGradient(grad, start: lampOrigin, end: CGPoint(x: lampOrigin.x + 36, y: lampOrigin.y), options: [])
            }
            ctx.restoreGState()
        }

        // 前後の車輪 + 回転スポーク
        let tireColor = NSColor(calibratedWhite: 0.12, alpha: alpha * 0.95).cgColor
        let spokeColor = NSColor(calibratedWhite: 0.72, alpha: alpha * 0.48).cgColor
        for wx in [rearX, frontX] {
            ctx.setStrokeColor(tireColor)
            ctx.setLineWidth(1.1)
            ctx.strokeEllipse(in: CGRect(x: wx - r, y: wheelY - r, width: r * 2, height: r * 2))

            ctx.setStrokeColor(spokeColor)
            ctx.setLineWidth(0.55)
            let a = c.wheelAngle * c.direction
            for k in 0..<2 {
                let ang = a + CGFloat(k) * (.pi * 0.5)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: wx - cos(ang) * (r - 0.6), y: wheelY - sin(ang) * (r - 0.6)))
                ctx.addLine(to: CGPoint(x: wx + cos(ang) * (r - 0.6), y: wheelY + sin(ang) * (r - 0.6)))
                ctx.strokePath()
            }
        }

        // フレーム + ハンドル
        let bb = CGPoint(x: -0.4, y: wheelY + 0.2)
        let seatPost = CGPoint(x: -2.2, y: wheelY + 5.0)
        let headTube = CGPoint(x: 3.6, y: wheelY + 5.6)
        let handleBar = CGPoint(x: 2.6, y: wheelY + 7.2)

        ctx.setStrokeColor(NSColor(calibratedHue: c.frameHue, saturation: 0.45, brightness: 0.55, alpha: alpha * 0.95).cgColor)
        ctx.setLineWidth(1.15)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: rearX, y: wheelY))
        ctx.addLine(to: bb)
        ctx.addLine(to: headTube)
        ctx.addLine(to: CGPoint(x: frontX, y: wheelY))
        ctx.move(to: CGPoint(x: rearX, y: wheelY))
        ctx.addLine(to: seatPost)
        ctx.addLine(to: headTube)
        ctx.move(to: bb)
        ctx.addLine(to: seatPost)
        ctx.move(to: headTube)
        ctx.addLine(to: handleBar)
        ctx.strokePath()

        // 小さな茶色の前カゴ
        ctx.setFillColor(NSColor(calibratedRed: 0.56, green: 0.40, blue: 0.24, alpha: alpha * 0.92).cgColor)
        ctx.fill(CGRect(x: frontX - 0.6, y: wheelY + 5.0, width: 3.2, height: 2.4))

        // ペダルを漕ぐ脚
        let pedalX = bb.x + cos(c.pedalPhase) * 2.0
        let pedalY = bb.y + sin(c.pedalPhase) * 2.0
        let hip = CGPoint(x: seatPost.x - 0.2, y: seatPost.y + 1.2)
        let knee = CGPoint(x: (hip.x + pedalX) * 0.5 + 1.4, y: (hip.y + pedalY) * 0.5 + 1.0)
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.14, alpha: alpha * 0.94).cgColor)
        ctx.setLineWidth(1.4)
        ctx.beginPath()
        ctx.move(to: hip)
        ctx.addLine(to: knee)
        ctx.addLine(to: CGPoint(x: pedalX, y: pedalY))
        ctx.strokePath()

        // 乗っている人の胴体・腕・頭（雨天時はフード付きレインコート！）
        let shoulder = CGPoint(x: hip.x + 2.4, y: hip.y + 4.8)
        let headCenter = CGPoint(x: shoulder.x + 1.0, y: shoulder.y + 2.4)
        let isRainy = weather.isRainy
        let riderColor = isRainy
            ? NSColor(calibratedHue: c.raincoatHue, saturation: 0.65, brightness: 0.86, alpha: alpha * 0.96).cgColor
            : NSColor(calibratedRed: 0.15, green: 0.17, blue: 0.23, alpha: alpha * 0.95).cgColor

        // 胴体（前傾）
        ctx.setStrokeColor(riderColor)
        ctx.setLineWidth(3.4)
        ctx.beginPath()
        ctx.move(to: hip)
        ctx.addLine(to: shoulder)
        ctx.strokePath()

        // ハンドルを握る腕
        ctx.setLineWidth(1.3)
        ctx.beginPath()
        ctx.move(to: shoulder)
        ctx.addLine(to: handleBar)
        ctx.strokePath()

        // 頭（雨の日はレインコートのフードシルエット）
        let headR: CGFloat = isRainy ? 2.4 : 2.1
        ctx.setFillColor(isRainy ? riderColor : NSColor(calibratedWhite: 0.16, alpha: alpha * 0.96).cgColor)
        ctx.fillEllipse(in: CGRect(x: headCenter.x - headR, y: headCenter.y - headR, width: headR * 2, height: headR * 2))

        // 前照灯・後尾灯ドット
        if lighting.headlightAlpha > 0.05 {
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.98, blue: 0.84, alpha: 0.95 * alpha * lighting.headlightAlpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: frontX + 0.4, y: wheelY + 4.5, width: 1.8, height: 1.6))

            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.24, blue: 0.20, alpha: 0.9 * alpha * lighting.headlightAlpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: rearX - 1.2, y: wheelY + 3.2, width: 1.5, height: 1.5))
        }

        ctx.restoreGState()
    }

    /// 街角のレトロなポール時計（時刻連動なら実時刻、手動選択時はその時間帯らしい時刻を指す）
    private func drawStreetClock(at x: CGFloat, timeMode: TownTimeMode, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let poleH: CGFloat = 31.0
        let faceR: CGFloat = 5.4
        let center = CGPoint(x: x, y: poleH + faceR)
        let poleColor = NSColor(calibratedRed: 0.16, green: 0.19, blue: 0.25, alpha: alpha * 0.94).cgColor

        ctx.saveGState()
        ctx.setLineCap(.round)

        // 鉄柱と小さな台座
        ctx.setFillColor(poleColor)
        ctx.fill(CGRect(x: x - 2.4, y: 0, width: 4.8, height: 2.2))
        ctx.setStrokeColor(poleColor)
        ctx.setLineWidth(1.6)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x, y: 2.0))
        ctx.addLine(to: CGPoint(x: x, y: poleH))
        ctx.strokePath()

        // 夕方〜深夜は文字盤のまわりに淡い光暈
        if lighting.lampGlowAlpha > 0.2, let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                NSColor(calibratedRed: 1.0, green: 0.91, blue: 0.68, alpha: 0.26 * lighting.lampGlowAlpha * alpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.60, alpha: 0).cgColor
            ] as CFArray,
            locations: [0, 1]
        ) {
            ctx.drawRadialGradient(grad, startCenter: center, startRadius: 2, endCenter: center, endRadius: 15, options: [])
        }

        // 外枠と文字盤
        let faceRect = CGRect(x: center.x - faceR, y: center.y - faceR, width: faceR * 2, height: faceR * 2)
        let warm = max(0.3, lighting.lampGlowAlpha)
        ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.95 - 0.04 * warm, blue: 0.88 - 0.14 * warm, alpha: alpha * 0.95).cgColor)
        ctx.fillEllipse(in: faceRect)
        ctx.setStrokeColor(poleColor)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: faceRect)

        // 表示する時刻を決定（太陽・月と完全同期）
        let h = currentDisplayHour(for: timeMode)
        let hourVal = floor(h).truncatingRemainder(dividingBy: 12)
        let minVal = (h - floor(h)) * 60.0

        let minAngle = (.pi * 0.5) - (minVal / 60.0) * (2 * .pi)
        let hourAngle = (.pi * 0.5) - ((hourVal + minVal / 60.0) / 12.0) * (2 * .pi)

        ctx.setStrokeColor(NSColor(calibratedWhite: 0.12, alpha: alpha * 0.95).cgColor)
        ctx.setLineWidth(1.0)
        ctx.beginPath()
        ctx.move(to: center)
        ctx.addLine(to: CGPoint(x: center.x + cos(hourAngle) * (faceR * 0.50), y: center.y + sin(hourAngle) * (faceR * 0.50)))
        ctx.strokePath()

        ctx.setLineWidth(0.75)
        ctx.beginPath()
        ctx.move(to: center)
        ctx.addLine(to: CGPoint(x: center.x + cos(minAngle) * (faceR * 0.76), y: center.y + sin(minAngle) * (faceR * 0.76)))
        ctx.strokePath()

        ctx.restoreGState()
    }

    private func currentDisplayHour(for mode: TownTimeMode) -> CGFloat {
        switch mode {
        case .world:
            return worldHour
        case .real:
            let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
            return CGFloat(comps.hour ?? 12) + CGFloat(comps.minute ?? 0) / 60.0
        case .morning: return 7.45
        case .day: return 13.25
        case .evening: return 17.65
        case .night: return 21.2
        case .lateNight: return 1.5
        }
    }

    /// 街の背後に広がる控えめな地平線グローと、時刻に合わせて弧を描く太陽・月
    private func drawSkyAndCelestial(hour: CGFloat, weather: WeatherType, in ctx: CGContext, alpha: CGFloat) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let isOvercast = weather.isRainy || weather.isSnowy

        // 1. 地平線の淡い空グラデーション（滑らかに補間された RGBA を使用）
        let s = smoothedSkyRGBA ?? sampleSkyRGBA(hour: hour, weather: weather)
        let skyColor = NSColor(calibratedRed: s.r, green: s.g, blue: s.b, alpha: s.a * alpha)

        let horizonH: CGFloat = 165
        let skyColors = [
            skyColor.cgColor,
            skyColor.withAlphaComponent(skyColor.alphaComponent * 0.35).cgColor,
            skyColor.withAlphaComponent(0.0).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: skyColors, locations: [0.0, 0.45, 1.0]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: size.width * 0.5, y: 0),
                end: CGPoint(x: size.width * 0.5, y: horizonH),
                options: []
            )
        }

        // 雨・雷雨・雪・吹雪、またはトグルオフのときは太陽・月を非表示
        guard !isOvercast && celestialVisible else { return }

        // 2. 太陽（5:30 〜 18:45）
        if hour >= 5.5 && hour <= 18.75 {
            let p = (hour - 5.5) / (18.75 - 5.5) // 0.0 (東) ... 0.5 (正午) ... 1.0 (西)
            let sunX = size.width * (0.08 + 0.84 * p)
            let elevation = sin(p * .pi)         // 0 ... 1 ... 0
            let sunY = 48.0 + elevation * 135.0
            let sunCenter = CGPoint(x: sunX, y: sunY)

            // 朝・夕は大きく温かなオレンジ、昼は少し白っぽい明るい太陽
            let lowSun = 1.0 - elevation
            let sunR: CGFloat = 11.5 + lowSun * 3.5
            let glowR: CGFloat = 52.0 + lowSun * 22.0
            let sunVis = min(1.0, elevation * 3.5 + 0.15) * alpha

            let coreColor = NSColor(
                calibratedRed: 1.0,
                green: 0.94 - lowSun * 0.24,
                blue: 0.78 - lowSun * 0.42,
                alpha: 0.88 * sunVis
            )
            let haloColor = NSColor(
                calibratedRed: 1.0,
                green: 0.84 - lowSun * 0.28,
                blue: 0.52 - lowSun * 0.28,
                alpha: 0.32 * sunVis
            )

            // 柔らかい太陽の光暈
            let sunGlow = [
                haloColor.cgColor,
                haloColor.withAlphaComponent(haloColor.alphaComponent * 0.35).cgColor,
                haloColor.withAlphaComponent(0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: sunGlow, locations: [0.0, 0.45, 1.0]) {
                ctx.drawRadialGradient(grad, startCenter: sunCenter, startRadius: sunR * 0.5, endCenter: sunCenter, endRadius: glowR, options: [])
            }

            // 太陽本体
            ctx.setFillColor(coreColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: sunX - sunR, y: sunY - sunR, width: sunR * 2, height: sunR * 2))
        }

        // 3. 月（19:00 〜 翌 5:15）
        let isNightSky = hour >= 19.0 || hour <= 5.25
        if isNightSky {
            let nightHours = hour >= 19.0 ? (hour - 19.0) : (hour + 5.0)
            let p = max(0, min(1, nightHours / 10.25))
            let moonX = size.width * (0.12 + 0.76 * p)
            let elevation = sin(p * .pi)
            let moonY = 58.0 + elevation * 120.0
            let moonCenter = CGPoint(x: moonX, y: moonY)
            let moonR: CGFloat = 9.5
            let moonVis = min(1.0, elevation * 3.2 + 0.15) * alpha

            // 淡い月明かりのハロー
            let moonGlow = [
                NSColor(calibratedRed: 0.86, green: 0.92, blue: 1.0, alpha: 0.26 * moonVis).cgColor,
                NSColor(calibratedRed: 0.80, green: 0.88, blue: 1.0, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: moonGlow, locations: [0.0, 1.0]) {
                ctx.drawRadialGradient(grad, startCenter: moonCenter, startRadius: moonR * 0.6, endCenter: moonCenter, endRadius: 36, options: [])
            }

            // 優しいクリーム色の月
            ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.86, alpha: 0.88 * moonVis).cgColor)
            ctx.fillEllipse(in: CGRect(x: moonX - moonR, y: moonY - moonR, width: moonR * 2, height: moonR * 2))
        }
    }

    /// 雨の日に歩道に現れる水たまり（街灯やカフェの淡い反射＋同心円の波紋）
    private func drawPuddlesAndRipples(in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let a = puddleAmount * alpha
        guard a > 0.02 else { return }

        ctx.saveGState()
        for p in puddles {
            let w = p.width * (0.45 + 0.55 * puddleAmount)
            let h: CGFloat = 3.2
            let rect = CGRect(x: p.x - w * 0.5, y: 0.2, width: w, height: h)

            // 水面ベース（少し青みのある半透明の鏡面）
            ctx.setFillColor(NSColor(calibratedRed: 0.48, green: 0.64, blue: 0.84, alpha: 0.26 * a).cgColor)
            ctx.fillEllipse(in: rect)

            // 街灯やカフェの温かい光が水面にうっすら映る
            if p.hasWarmReflection && lighting.lampGlowAlpha > 0.2 {
                let refW = w * 0.45
                ctx.setFillColor(NSColor(
                    calibratedRed: 1.0,
                    green: 0.86,
                    blue: 0.54,
                    alpha: 0.28 * lighting.lampGlowAlpha * a
                ).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x - refW * 0.5, y: 0.8, width: refW, height: 1.8))
            }

            // 繊細な水面の縁ハイライト
            ctx.setStrokeColor(NSColor(calibratedRed: 0.82, green: 0.92, blue: 1.0, alpha: 0.22 * a).cgColor)
            ctx.setLineWidth(0.55)
            ctx.strokeEllipse(in: rect)
        }

        // 極細の同心円波紋
        for r in ripples {
            let t = r.life / r.maxLife
            let fade = (1.0 - t) * a
            guard fade > 0.02 else { continue }
            let rx = 1.2 + r.maxRadius * t
            let ry = max(0.7, rx * 0.24)
            ctx.setStrokeColor(NSColor(calibratedRed: 0.86, green: 0.95, blue: 1.0, alpha: 0.65 * fade).cgColor)
            ctx.setLineWidth(0.65)
            ctx.strokeEllipse(in: CGRect(x: r.x - rx, y: 1.7 - ry, width: rx * 2, height: ry * 2))
        }
        ctx.restoreGState()
    }
}
