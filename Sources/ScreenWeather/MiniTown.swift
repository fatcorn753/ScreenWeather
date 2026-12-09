import AppKit
import CoreGraphics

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
    private(set) var neonSigns: [TownNeonSign] = []
    private(set) var touts: [TownTout] = []
    private(set) var distantLandmarks: [DistantLandmark] = []
    private(set) var trafficLights: [TownTrafficLight] = []
    private(set) var ramenStalls: [TownRamenStall] = []
    private(set) var vendingMachines: [TownVendingMachine] = []
    private(set) var benches: [TownBench] = []
    private(set) var trashSpots: [TownTrashSpot] = []
    private(set) var railCrossings: [TownRailCrossing] = []
    private(set) var utilityPoles: [TownUtilityPole] = []
    private(set) var curveMirrors: [TownCurveMirror] = []
    private(set) var wireBirds: [TownWireBird] = []
    private(set) var strayCats: [TownStrayCat] = []
    private(set) var pigeons: [TownPigeon] = []
    private(set) var mailboxes: [TownMailbox] = []
    private(set) var roadwork = TownRoadworkEvent()
    private(set) var airplane = TownAirplane()
    private(set) var deliveryCourier = TownDeliveryCourier()
    private(set) var rainbowAlpha: CGFloat = 0
    private var recentRainMemory: CGFloat = 0
    private(set) var currentTheme: TownTheme = .residential
    private(set) var stalker = TownStalkerEvent()
    private(set) var chase = TownChaseEvent()
    var puddleAmount: CGFloat = 0
    private var rippleTimer: CGFloat = 0.25
    var clock: CGFloat = 0
    var windNow: CGFloat = 0
    private var picnicCooldown: CGFloat = 3.0
    var celestialVisible = true
    // 建物・木・街灯は変化が少ないのでモニターごとのビューポート単位でキャッシュし、変わったときだけ描き直す
    var staticVersion = 0
    var staticCache: [Int: (key: Int, image: CGImage)] = [:]

    private var windowToggleTimer: CGFloat = 0
    private var snowmanSpawnCooldown: CGFloat = 4.0
    var streetClockX: CGFloat = 0
    /// この世界独自の時刻 (0.0 ..< 24.0)。約10分で1日が1周する（初期値 7:15 朝の通勤時間から開始）
    var worldHour: CGFloat = 7.25
    var smoothedLighting: TownLighting?
    var smoothedSkyRGBA: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat)?
    var smoothedDaylightRim: CGFloat = 1.0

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

    /// 流れ星が落ちた瞬間、街を歩く人のうち1〜2人がふっと立ち止まって夜空を見上げる
    func notifyMeteor() {
        let candidates = people.indices.filter { idx in
            let p = people[idx]
            return p.groupSize == 1 && !p.isOffDuty && !p.isMergedIntoCouple
                && !p.isRiding && !p.isInShop && !p.isEnteringShop && !p.isExitingShop
                && p.chatPartnerID == nil && p.stopIndex == nil && p.flirtTargetID == nil
                && !p.isShelteringRain && !p.isHailingTaxi && p.fade > 0.9
        }.shuffled()
        for idx in candidates.prefix(2) {
            people[idx].stargazeTimer = CGFloat.random(in: 2.0...3.4)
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

    /// プロモ映像用: ネオン街のホテルにカップル1組を入室させ、ちょうど乾杯→カーテン越し寄り添いが映る位相にセット
    func stageHotelDemoCheckIn() -> CGFloat? {
        guard let hIdx = buildings.indices.first(where: { buildings[$0].hasShop && buildings[$0].shopKind == .hotel }),
              let cIdx = people.indices.first(where: { people[$0].isCouple && !people[$0].isInShop }) else {
            return nil
        }
        people[cIdx].isOffDuty = false
        people[cIdx].shopBuildingIndex = hIdx
        people[cIdx].isEnteringShop = false
        people[cIdx].isInShop = true
        people[cIdx].fade = 0
        people[cIdx].shopTimer = 14.0
        people[cIdx].x = buildings[hIdx].x + buildings[hIdx].shopDoorOffset
        buildings[hIdx].shopCafePhase = 3.5
        buildings[hIdx].hotelSceneVariant = 0
        return buildings[hIdx].x + buildings[hIdx].width * 0.5
    }

    /// プロモ映像用: キャッチが実際に通行人へペコペコ並走して声かけする瞬間をステージング
    func stageToutDemoPitch() -> CGFloat? {
        guard !touts.isEmpty,
              let pIdx = people.indices.first(where: {
                  let p = people[$0]
                  return p.groupSize == 1 && !p.isCouple && !p.canFlirt && !p.isMergedIntoCouple && !p.isInShop
              }) else { return nil }
        touts[0].fade = 1.0
        touts[0].x = touts[0].homeX
        touts[0].state = .pitching
        touts[0].targetID = people[pIdx].id
        touts[0].stateTimer = 3.4
        touts[0].cooldown = 0

        people[pIdx].isOffDuty = false
        people[pIdx].fade = 1.0
        people[pIdx].direction = 1
        people[pIdx].x = touts[0].homeX + 8.0
        people[pIdx].baseSpeed = 20.0
        people[pIdx].pauseTimer = 0
        people[pIdx].startledTimer = 0
        people[pIdx].phoneTimer = 0
        people[pIdx].chatPartnerID = nil
        return touts[0].homeX + 24.0
    }

    /// プロモ映像用: 金髪サングラスのナンパ師が実際に通行人へ並走してナンパする瞬間をステージング
    func stageFlirterDemoPickup() -> UUID? {
        guard let fIdx = people.indices.first(where: { people[$0].canFlirt }),
              let tIdx = people.indices.first(where: {
                  let p = people[$0]
                  return $0 != fIdx && p.groupSize == 1 && !p.isCouple && !p.isMergedIntoCouple && !p.isInShop
                      && !touts.contains(where: { $0.targetID == p.id })
              }) else { return nil }

        let startX = max(420, min(size.width - 420, people[fIdx].x))
        people[fIdx].isOffDuty = false
        people[fIdx].isCouple = false
        people[fIdx].isTemporaryCouple = false
        people[fIdx].fade = 1.0
        people[fIdx].x = startX
        people[fIdx].direction = 1
        people[fIdx].pauseTimer = 0
        people[fIdx].startledTimer = 0
        people[fIdx].phoneTimer = 0
        people[fIdx].chatPartnerID = nil
        people[fIdx].flirtTargetID = people[tIdx].id
        people[fIdx].flirtTimer = 3.2
        people[fIdx].flirtCooldown = 0

        people[tIdx].isOffDuty = false
        people[tIdx].fade = 1.0
        people[tIdx].x = startX + 7.5
        people[tIdx].direction = 1
        people[tIdx].baseSpeed = 20.0
        people[tIdx].pauseTimer = 0
        people[tIdx].startledTimer = 0
        people[tIdx].phoneTimer = 0
        people[tIdx].chatPartnerID = nil
        return people[fIdx].id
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
        mouseWorldPos: CGPoint? = nil,
        groundSnowHeight: (CGFloat) -> CGFloat,
        onScoopSnow: (CGFloat, CGFloat) -> Void
    ) {
        guard size.width > 0 else { return }
        if settings.townTheme != currentTheme {
            currentTheme = settings.townTheme
            generateTown(width: size.width)
        }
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
        celestialVisible = settings.celestialEnabled
        let seasonalWeather: WeatherType = settings.weather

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
            windowToggleTimer = CGFloat.random(in: 7.5...14.0)
            if let bIdx = buildings.indices.randomElement(), !buildings[bIdx].windows.isEmpty {
                if let wIdx = buildings[bIdx].windows.indices.randomElement() {
                    buildings[bIdx].windows[wIdx].isLit.toggle()
                    staticVersion += 1
                }
            }
        }

        // 3. Update walking pedestrians (24h rhythm + morning/evening rush + rain shelter + taxi hailing + stargazing)
        let profile = dayCycleProfile(for: settings.townTimeMode)
        let activePeopleLimit = max(2, Int(round(CGFloat(people.count) * profile.activePeopleRatio)))
        let wantsUmbrella = settings.weather.isRainy
        let resolvedTime = resolvedMode(settings.townTimeMode)
        // 雨宿りできる屋根スポット（お店オーニング・電停）
        let shelterXs: [CGFloat] = buildings.compactMap { $0.hasShop ? ($0.x + $0.width * 0.5) : nil } + stops.map { $0.x }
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

            if p.isMergedIntoCouple {
                people[i] = p
                continue
            }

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
            p.isWaitingAtSignal = false
            p.idlePhase += dt * 1.3
            p.chatCooldown = max(0, p.chatCooldown - dt)
            p.shopCooldown = max(0, p.shopCooldown - dt)
            p.phoneCooldown = max(0, p.phoneCooldown - dt)
            p.flirtCooldown = max(0, p.flirtCooldown - dt)
            p.hailCooldown = max(0, p.hailCooldown - dt)
            p.vendingCooldown = max(0, p.vendingCooldown - dt)
            p.benchCooldown = max(0, p.benchCooldown - dt)
            p.dogSniffCooldown = max(0, p.dogSniffCooldown - dt)
            p.dogGreetCooldown = max(0, p.dogGreetCooldown - dt)
            if p.holdingDrinkTimer > 0 { p.holdingDrinkTimer = max(0, p.holdingDrinkTimer - dt) }
            if p.stargazeTimer > 0 { p.stargazeTimer = max(0, p.stargazeTimer - dt) }
            if p.phoneTimer > 0 {
                p.phoneTimer = max(0, p.phoneTimer - dt)
                if wantsUmbrella || p.isInShop || p.isEnteringShop || p.isRiding || p.isBoarding || p.chatPartnerID != nil || p.isShoveling || p.isSweeping {
                    p.phoneTimer = 0
                }
            }
            if p.bagTimer > 0 { p.bagTimer = max(0, p.bagTimer - dt) }
            if p.tipsyTimer > 0 { p.tipsyTimer = max(0, p.tipsyTimer - dt) }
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

            // Close own umbrella when sharing the mouse umbrella, when no own umbrella, or when not raining
            let targetUmbrellaOpen: CGFloat = (wantsUmbrella && p.hasOwnUmbrella && !underMouseUmbrella) ? 1.0 : 0.0
            p.umbrellaOpen += (targetUmbrellaOpen - p.umbrellaOpen) * min(1, dt * 4.5)

            // 雨宿り解除（雨が止んだ、またはユーザーがマウス傘を差し出してくれた！）
            if !wantsUmbrella || underMouseUmbrella {
                p.isShelteringRain = false
                p.shelterTargetX = nil
            }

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
                    if let bIdx = p.shopBuildingIndex, buildings.indices.contains(bIdx) {
                        if buildings[bIdx].isFamilyHouse {
                            // 家族の家から出かけるときはそのまま普通に歩き出す
                        } else {
                            switch buildings[bIdx].shopKind {
                            case .izakaya:
                                // 居酒屋帰りは紙袋ではなくほんのり千鳥足
                                p.tipsyTimer = CGFloat.random(in: 20...34)
                            case .hotel:
                                // ホテル帰りはそのまま静かに歩き出す
                                break
                            case .cafe, .bookstore, .laundromat:
                                p.bagTimer = CGFloat.random(in: 24...42)
                                p.bagIsWhiteKonbini = false
                            case .convenience:
                                // コンビニ帰りは白いレジ袋を提げて出てくる
                                p.bagTimer = CGFloat.random(in: 22...36)
                                p.bagIsWhiteKonbini = true
                            }
                        }
                    }
                    p.direction = Bool.random() ? 1 : -1
                    p.shopCooldown = CGFloat.random(in: 35...60)
                }
            } else if p.isEnteringShop {
                p.standing = true
                p.fade = max(0, p.fade - dt * 2.4)
                if let bIdx = p.shopBuildingIndex, buildings.indices.contains(bIdx) {
                    if buildings[bIdx].isFamilyHouse {
                        buildings[bIdx].familyDoorOpen = min(1, buildings[bIdx].familyDoorOpen + dt * 6.0)
                    } else {
                        buildings[bIdx].shopDoorOpen = min(1, buildings[bIdx].shopDoorOpen + dt * 6.0)
                    }
                }
                if p.fade <= 0 {
                    p.isEnteringShop = false
                    p.isInShop = true
                    if let bIdx = p.shopBuildingIndex, buildings.indices.contains(bIdx), buildings[bIdx].isFamilyHouse {
                        p.shopTimer = CGFloat.random(in: 10.0...18.0)
                    } else if let bIdx = p.shopBuildingIndex, buildings.indices.contains(bIdx), buildings[bIdx].shopKind == .hotel {
                        p.shopTimer = CGFloat.random(in: 12.5...17.5)
                        buildings[bIdx].shopCafePhase = 0
                        buildings[bIdx].hotelSceneVariant = Int.random(in: 0...2)
                    } else {
                        p.shopTimer = CGFloat.random(in: 6.5...14.0)
                    }
                }
            } else if p.isExitingShop {
                p.standing = true
                p.fade = min(1, p.fade + dt * 2.4)
                if let bIdx = p.shopBuildingIndex, buildings.indices.contains(bIdx) {
                    if buildings[bIdx].isFamilyHouse {
                        buildings[bIdx].familyDoorOpen = min(1, buildings[bIdx].familyDoorOpen + dt * 6.0)
                    } else {
                        buildings[bIdx].shopDoorOpen = min(1, buildings[bIdx].shopDoorOpen + dt * 6.0)
                    }
                }
                if p.fade >= 1 {
                    p.isExitingShop = false
                    p.shopBuildingIndex = nil
                    p.familyHouseIndex = nil
                }
            } else if p.isBoardingTaxi {
                p.standing = true
                p.fade = max(0, p.fade - dt * 2.5)
                if p.fade <= 0 {
                    p.isBoardingTaxi = false
                    p.isHailingTaxi = false
                    p.isOffDuty = true
                    p.hailCooldown = CGFloat.random(in: 35...60)
                }
            } else if p.isHailingTaxi {
                p.standing = true
                let taxiIncoming = cars.contains { $0.pickupPassengerID == p.id && !$0.isOffDuty }
                if !taxiIncoming {
                    p.hailTimer -= dt
                }
                if p.hailTimer <= 0 || currentTheme != .neon {
                    p.isHailingTaxi = false
                    p.hailCooldown = CGFloat.random(in: 24...42)
                }
            } else if p.stargazeTimer > 0 {
                // 流れ星を見上げて一瞬足を止める
                p.standing = true
            } else if p.isShelteringRain {
                // 雨宿り中（オーニングや電停の屋根の下で雨を見上げる）
                p.standing = true
            } else if let vIdx = p.vendingIndex, vendingMachines.indices.contains(vIdx) {
                // 自販機の前で立ち止まって飲み物を選び、ボタンを押して取り出す → そのまま近くのベンチへ一服しに行く！
                p.standing = true
                p.vendingTimer -= dt
                if p.vendingTimer <= 0 || wantsUmbrella {
                    let boughtCleanly = (p.vendingTimer <= 0 && !wantsUmbrella)
                    p.vendingIndex = nil
                    p.vendingCooldown = CGFloat.random(in: 35...58)
                    if boughtCleanly {
                        p.holdingDrinkTimer = CGFloat.random(in: 16...28)
                        if !isSnowing,
                           let bIdx = benches.indices.filter({ idx in
                               abs(benches[idx].x - p.x) < 210
                                   && people.filter({ $0.benchIndex == idx || $0.targetBenchIndex == idx }).count < 2
                           }).min(by: { abs(benches[$0].x - p.x) < abs(benches[$1].x - p.x) }) {
                            p.targetBenchIndex = bIdx
                        }
                    }
                }
            } else if let bIdx = p.benchIndex, benches.indices.contains(bIdx) {
                // ベンチに腰掛けて一休み（自販機の缶コーヒーを飲む／スマホを見る）
                p.standing = true
                p.isSitting = true
                p.benchTimer -= dt
                if p.benchTimer <= 0 || wantsUmbrella || isSnowing {
                    p.benchIndex = nil
                    p.isSitting = false
                    p.benchCooldown = CGFloat.random(in: 40...68)
                }
            } else if let tIdx = p.trashDropSpotIndex, trashSpots.indices.contains(tIdx) {
                // 朝のゴミ出し：白いゴミ袋を下げてゴミ出しスポットへ運び、ネットの下に置いていく
                let targetX = trashSpots[tIdx].x
                if p.trashDropPause > 0 {
                    p.standing = true
                    p.trashDropPause -= dt
                    if p.trashDropPause <= 0 {
                        trashSpots[tIdx].amount = min(1.0, max(trashSpots[tIdx].amount, 0.72) + 0.28)
                        trashSpots[tIdx].collectedToday = false
                        p.trashDropSpotIndex = nil
                    }
                } else if abs(p.x - targetX) > 4.0 {
                    p.direction = targetX > p.x ? 1 : -1
                    let spd = p.baseSpeed * weatherSpeedMult * 0.92
                    p.x += p.direction * spd * dt
                    p.walkPhase += dt * (spd * 0.28)
                } else {
                    p.standing = true
                    p.trashDropPause = 1.1
                }
            } else if p.dogGreetPartnerID != nil {
                // 犬同士の挨拶（飼い主は軽く会釈、犬たちは鼻を近づけて尻尾を振る）
                p.standing = true
                p.dogGreetTimer -= dt
                if p.dogGreetTimer <= 0 {
                    p.dogGreetPartnerID = nil
                    p.dogGreetCooldown = CGFloat.random(in: 26...44)
                }
            } else if p.hasDog && p.dogSniffTimer > 0 {
                // 犬が電柱や木でクンクンしている間、飼い主も立ち止まって待つ
                p.standing = true
                p.dogSniffTimer = max(0, p.dogSniffTimer - dt)
            } else if p.isRiding {
                p.standing = true
            } else if p.isBoarding {
                if !tram.isDwelling {
                    p.isBoarding = false
                    p.isSprintingForTram = false
                    p.stopIndex = nil
                    p.fade = 1
                } else if p.boardDelay > 0 {
                    p.boardDelay -= dt
                    p.standing = true
                } else if abs(p.boardTargetX - p.x) > 1.5 {
                    p.direction = p.boardTargetX > p.x ? 1 : -1
                    let boardSpd: CGFloat = p.isSprintingForTram ? 52.0 : 22.0
                    p.x += p.direction * boardSpd * dt
                    p.walkPhase += dt * (p.isSprintingForTram ? 13.0 : 6.2)
                } else {
                    // ドア付近でフェードアウトして乗車
                    p.standing = true
                    p.fade = max(0, p.fade - dt * 2.4)
                    if p.fade <= 0 {
                        p.isBoarding = false
                        p.isSprintingForTram = false
                        p.isRiding = true
                        p.stopIndex = nil
                    }
                }
            } else if let ftID = p.flirtTargetID {
                // ナンパ中：相手の少し横を並走しながら声をかける
                p.flirtTimer -= dt
                if let tIdx = people.firstIndex(where: { $0.id == ftID }),
                   !people[tIdx].isOffDuty, !people[tIdx].isMergedIntoCouple,
                   !people[tIdx].isInShop, !people[tIdx].isEnteringShop,
                   !people[tIdx].isRiding, people[tIdx].chatPartnerID == nil,
                   abs(people[tIdx].x - p.x) < 42 {
                    let target = people[tIdx]
                    let desiredX = target.x - target.direction * 7.2
                    let dx = desiredX - p.x
                    if abs(dx) > 1.0 {
                        let stepDir: CGFloat = dx >= 0 ? 1 : -1
                        let spd = min(44, max(18, abs(dx) * 3.2))
                        p.x += stepDir * spd * dt
                        p.walkPhase += dt * (spd * 0.28)
                    }
                    p.direction = target.direction

                    if p.flirtTimer <= 0 {
                        p.flirtTargetID = nil
                        if CGFloat.random(in: 0...1) < 0.38 {
                            // ナンパ成功！2人はペア（カップル）として一緒に行動する
                            p.isCouple = true
                            p.isTemporaryCouple = true
                            p.mergedPartnerID = ftID
                            p.baseSpeed = CGFloat.random(in: 17...22)
                            p.shopCooldown = 2.0
                            p.flirtCooldown = CGFloat.random(in: 35...55)

                            // 行き先をランダム決定（ホテル・居酒屋・カフェ・そのまま散歩してどっか行く）
                            if currentTheme == .neon {
                                let roll = CGFloat.random(in: 0...1)
                                if roll < 0.42 {
                                    p.coupleDestination = .hotel
                                } else if roll < 0.76 && profile.izakayaOpen {
                                    p.coupleDestination = .izakaya
                                } else {
                                    p.coupleDestination = nil
                                }
                            } else {
                                let roll = CGFloat.random(in: 0...1)
                                if roll < 0.38 && profile.izakayaOpen {
                                    p.coupleDestination = .izakaya
                                } else if roll < 0.68 && profile.cafeOpen {
                                    p.coupleDestination = .cafe
                                } else {
                                    p.coupleDestination = nil
                                }
                            }

                            people[tIdx].isMergedIntoCouple = true
                            people[tIdx].flirtCooldown = CGFloat.random(in: 35...55)
                        } else {
                            // スルーされた！相手はちょっと早足で去り、こちらは一瞬立ち止まる
                            people[tIdx].startledTimer = CGFloat.random(in: 1.4...2.0)
                            people[tIdx].flirtCooldown = CGFloat.random(in: 20...35)
                            p.pauseTimer = CGFloat.random(in: 1.2...1.8)
                            p.flirtCooldown = CGFloat.random(in: 22...38)
                        }
                    }
                } else {
                    p.flirtTargetID = nil
                    p.flirtCooldown = 14.0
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
                if p.groupSize == 1 && !settings.weather.isRainy && snowAhead >= 8.0 && activeShovelers < maxShovelers && CGFloat.random(in: 0...1) < dt * 1.2 {
                    p.isShoveling = true
                    p.shovelPhase = 0
                    p.shovelDuration = CGFloat.random(in: 5.0...10.0)
                    p.didScoopThisCycle = false
                } else if p.groupSize == 1 && isSnowing && snowmen.count < 4 && snowmanSpawnCooldown <= 0 && p.x > 60 && p.x < size.width - 60 {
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

                // カップルの施設入店（ネオン街のホテル、またはナンパ成功ペアの行き先：居酒屋・カフェ・ホテル）
                if p.isCouple && p.shopCooldown <= 0 && p.buildingSnowmanID == nil && !p.isShoveling {
                    if let bIdx = buildings.indices.first(where: { idx in
                        let b = buildings[idx]
                        guard b.hasShop && abs((b.x + b.shopDoorOffset) - p.x) < 4.5 else { return false }
                        if let dest = p.coupleDestination {
                            guard b.shopKind == dest else { return false }
                            switch dest {
                            case .hotel, .convenience: return true
                            case .izakaya: return profile.izakayaOpen
                            case .cafe: return profile.cafeOpen
                            case .bookstore, .laundromat: return false
                            }
                        } else {
                            return b.shopKind == .hotel
                        }
                    }),
                       people.filter({ $0.shopBuildingIndex == bIdx }).count < 2,
                       CGFloat.random(in: 0...1) < dt * (p.coupleDestination != nil ? 2.8 : 1.1) {
                        p.shopBuildingIndex = bIdx
                        p.isEnteringShop = true
                        p.x = buildings[bIdx].x + buildings[bIdx].shopDoorOffset
                        // 目的地に入店したら、退店後は普通に散歩して帰る
                        p.coupleDestination = nil
                    }
                }

                // 電停で待つ(朝・夕は列を作って並ぶ) / 落ち葉掃き / カフェ・居酒屋入店（グループは居酒屋・カフェのみ入店）
                if !p.isCouple && p.buildingSnowmanID == nil && !p.isShoveling && p.sitBlend < 0.2 {
                    if p.groupSize == 1, profile.tramRunning, !p.hasDog, !stops.isEmpty, !tram.isDwelling,
                       tram.active || tram.cooldown < 18,
                       let sIdx = stops.firstIndex(where: { abs($0.x - p.x) < 22 }),
                       people.filter({ $0.stopIndex == sIdx }).count < profile.maxQueuePerStop,
                       !(tram.active && (tram.servedStops.contains(sIdx) || (stops[sIdx].x - tram.x) * tram.direction < 0)),
                       CGFloat.random(in: 0...1) < dt * profile.queueJoinRate {
                        p.stopIndex = sIdx
                        p.waitTimer = CGFloat.random(in: 18...32)
                    } else if p.groupSize == 1, seasonalWeather == .autumn, !p.hasDog,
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
                    } else if !p.hasDog, p.bagTimer <= 0, p.tipsyTimer <= 0, p.shopCooldown <= 0,
                              let bIdx = buildings.indices.first(where: { idx in
                                  let b = buildings[idx]
                                  guard b.hasShop && abs((b.x + b.shopDoorOffset) - p.x) < 3.5 else { return false }
                                  switch b.shopKind {
                                  case .izakaya: return profile.izakayaOpen
                                  case .laundromat: return p.groupSize == 1
                                  case .convenience: return true // 24時間営業コンビニ
                                  case .cafe: return profile.cafeOpen
                                  case .bookstore: return p.groupSize == 1 && profile.cafeOpen
                                  case .hotel: return false
                                  }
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
                    // 傘を持たない人が雨に降られたら、最寄りの屋根（お店オーニング・電停）へ駆け込んで雨宿り！（1スポット最大2人まで＆重ならない位置に整列）
                    if wantsUmbrella && !p.hasOwnUmbrella && !underMouseUmbrella && p.groupSize == 1 && !p.isCouple {
                        if p.shelterTargetX == nil {
                            let availableShelters = shelterXs.filter { sx in
                                people.filter { $0.id != p.id && $0.shelterTargetX != nil && abs($0.shelterTargetX! - sx) < 16 }.count < 2
                            }
                            if let nearest = availableShelters.min(by: { abs($0 - p.x) < abs($1 - p.x) }), abs(nearest - p.x) < 240 {
                                let existing = people.filter { $0.id != p.id && $0.shelterTargetX != nil && abs($0.shelterTargetX! - nearest) < 16 }.count
                                let slotOffset: CGFloat = existing == 0 ? -7.0 : 7.0
                                p.shelterTargetX = nearest + slotOffset
                            }
                        }
                        if let sx = p.shelterTargetX {
                            let dx = sx - p.x
                            if abs(dx) <= 2.5 {
                                p.isShelteringRain = true
                                p.standing = true
                            } else {
                                p.direction = dx >= 0 ? 1 : -1
                                let runSpd = p.baseSpeed * 1.48 * weatherSpeedMult
                                p.x += p.direction * runSpd * dt
                                p.walkPhase += dt * (runSpd * 0.30)
                            }
                            people[i] = p
                            continue
                        }
                    }

                    // 家族の家の玄関からの出入り（夕方・夜は帰宅、朝は玄関から出勤！）
                    if p.groupSize == 1 && !p.isCouple && !p.hasDog && p.shopCooldown <= 0 && !wantsUmbrella,
                       (resolvedTime == .evening || resolvedTime == .night || resolvedTime == .morning),
                       let fIdx = buildings.indices.first(where: { idx in
                           let b = buildings[idx]
                           return b.isFamilyHouse && b.familyDoorCooldown <= 0
                               && abs((b.x + b.familyDoorOffset) - p.x) < 4.5
                       }),
                       people.filter({ $0.shopBuildingIndex == fIdx }).count < 1,
                       CGFloat.random(in: 0...1) < dt * 1.2 {
                        p.shopBuildingIndex = fIdx
                        p.familyHouseIndex = fIdx
                        p.isEnteringShop = true
                        p.x = buildings[fIdx].x + buildings[fIdx].familyDoorOffset
                        buildings[fIdx].familyDoorCooldown = CGFloat.random(in: 22...36)
                        p.standing = true
                        people[i] = p
                        continue
                    }

                    // ネオン街の夕方〜深夜：道端で手を挙げてタクシーを止める（各エリア付近で1人まで、信号の邪魔にならない位置で）
                    if currentTheme == .neon && (resolvedTime == .evening || resolvedTime == .night || resolvedTime == .lateNight)
                        && p.groupSize == 1 && !p.isCouple && !p.canFlirt && !p.hasDog && p.hailCooldown <= 0 && p.phoneTimer <= 0
                        && !people.contains(where: { ($0.isHailingTaxi || $0.isBoardingTaxi) && abs($0.x - p.x) < 750 })
                        && !trafficLights.contains(where: { abs($0.x - p.x) < 60 })
                        && cars.contains(where: { $0.isTaxi && !$0.isOffDuty && $0.pickupPassengerID == nil && ($0.x - p.x) * $0.direction < -55 && ($0.x - p.x) * $0.direction > -240 })
                        && CGFloat.random(in: 0...1) < dt * 0.55 {
                        p.isHailingTaxi = true
                        p.hailTimer = 14.0
                        p.standing = true
                        people[i] = p
                        continue
                    }

                    // 発車直前の路面電車への駆け込みダッシュ！
                    if tram.active && tram.isDwelling && tram.dwellTimer < 3.4 && tram.dwellTimer > 0.7
                        && p.groupSize == 1 && !p.isCouple && !p.hasDog && p.stopIndex == nil
                        && abs(p.x - tram.x) > 32 && abs(p.x - tram.x) < 115
                        && people.filter({ $0.isSprintingForTram }).count < 1
                        && CGFloat.random(in: 0...1) < dt * 0.85 {
                        p.isSprintingForTram = true
                        p.isBoarding = true
                        p.boardDelay = 0
                        p.boardTargetX = tram.x + (p.x < tram.x ? -14 : 14)
                        people[i] = p
                        continue
                    }

                    // 犬が街灯や木の根元でクンクン立ち止まる
                    if p.hasDog && !wantsUmbrella && p.dogSniffCooldown <= 0
                        && (lamps.contains(where: { abs($0.x - p.dogX) < 5.0 }) || trees.contains(where: { abs($0.x - p.dogX) < 6.0 }))
                        && CGFloat.random(in: 0...1) < dt * 0.65 {
                        p.dogSniffTimer = CGFloat.random(in: 2.6...4.2)
                        p.dogSniffCooldown = CGFloat.random(in: 24...42)
                        p.standing = true
                        people[i] = p
                        continue
                    }

                    // 街角の自販機で缶を買う（同時に1人まで）
                    if p.groupSize == 1 && !p.isCouple && !p.hasDog && !wantsUmbrella && p.vendingCooldown <= 0 && p.phoneTimer <= 0,
                       let vIdx = vendingMachines.indices.first(where: { abs(vendingMachines[$0].x - p.x) < 5.5 }),
                       !people.contains(where: { $0.vendingIndex == vIdx }),
                       CGFloat.random(in: 0...1) < dt * 0.65 {
                        p.vendingIndex = vIdx
                        p.vendingTimer = CGFloat.random(in: 3.4...4.8)
                        p.x = vendingMachines[vIdx].x + (p.x < vendingMachines[vIdx].x ? -3.0 : 3.0)
                        p.direction = vendingMachines[vIdx].x >= p.x ? 1 : -1
                        p.standing = true
                        people[i] = p
                        continue
                    }

                    // 街角の木製ベンチで一休み（晴れ/曇りのとき、1ベンチ最大2人、夜は座ってスマホも）
                    if p.groupSize == 1 && !p.isCouple && !p.hasDog && !wantsUmbrella && !isSnowing && p.benchCooldown <= 0,
                       let bIdx = benches.indices.first(where: { abs(benches[$0].x - p.x) < 6.0 }),
                       people.filter({ $0.benchIndex == bIdx }).count < 2,
                       CGFloat.random(in: 0...1) < dt * (p.tipsyTimer > 0 ? 1.2 : 0.45) {
                        let seated = people.filter { $0.benchIndex == bIdx }.count
                        p.benchIndex = bIdx
                        p.benchTimer = CGFloat.random(in: 7.5...14.0)
                        p.x = benches[bIdx].x + (seated == 0 ? -4.2 : 4.2)
                        p.isSitting = true
                        if CGFloat.random(in: 0...1) < 0.55 {
                            p.phoneTimer = p.benchTimer
                        }
                        p.standing = true
                        people[i] = p
                        continue
                    }

                    // ときどき歩きスマホを始める（同時に最大2人まで）
                    if p.groupSize == 1 && !p.isCouple && !p.hasDog && !wantsUmbrella && p.phoneTimer <= 0 && p.phoneCooldown <= 0
                        && p.bagTimer <= 0 && p.tipsyTimer <= 0 && p.startledTimer <= 0
                        && people.filter({ $0.phoneTimer > 0 }).count < 2
                        && CGFloat.random(in: 0...1) < dt * 0.09 {
                        p.phoneTimer = CGFloat.random(in: 10.0...18.0)
                        p.phoneCooldown = CGFloat.random(in: 24.0...44.0)
                    }

                    // 自販機で飲み物を買ったあと、近くのベンチへ向かって座って一服する
                    if let targetB = p.targetBenchIndex, benches.indices.contains(targetB) {
                        if wantsUmbrella || isSnowing {
                            p.targetBenchIndex = nil
                        } else {
                            let bx = benches[targetB].x
                            if abs(p.x - bx) < 6.0 {
                                let seated = people.filter { $0.benchIndex == targetB }.count
                                if seated < 2 {
                                    p.benchIndex = targetB
                                    p.benchTimer = max(8.5, p.holdingDrinkTimer * 0.72)
                                    p.x = bx + (seated == 0 ? -4.2 : 4.2)
                                    p.isSitting = true
                                    p.standing = true
                                }
                                p.targetBenchIndex = nil
                                people[i] = p
                                continue
                            } else {
                                p.direction = bx > p.x ? 1 : -1
                            }
                        }
                    }

                    // 朝のゴミ出し開始（いつもの街の朝、未回収のゴミ出しスポットへ近くの住民がゴミ袋を運ぶ）
                    if currentTheme != .neon && resolvedTime == .morning && !wantsUmbrella
                        && p.groupSize == 1 && !p.isCouple && !p.hasDog && p.bagTimer <= 0 && p.holdingDrinkTimer <= 0
                        && p.archetype != .parentStroller && p.archetype != .elderly && p.targetBenchIndex == nil
                        && !people.contains(where: { $0.trashDropSpotIndex != nil }),
                       let tIdx = trashSpots.indices.first(where: { !trashSpots[$0].collectedToday && trashSpots[$0].amount < 0.92 && abs(trashSpots[$0].x - p.x) < 160 }),
                       CGFloat.random(in: 0...1) < dt * 0.25 {
                        p.trashDropSpotIndex = tIdx
                        p.direction = trashSpots[tIdx].x >= p.x ? 1 : -1
                        people[i] = p
                        continue
                    }

                    // 信号機（赤・黄）および遮断機が下りた踏切の手前で立ち止まって待つ
                    var blockedBySignal = false
                    for light in trafficLights where light.phase == .red || light.phase == .yellow {
                        let d = (light.x - p.x) * p.direction
                        if d > p.signalStopOffset && d < p.signalStopOffset + 12.0 {
                            blockedBySignal = true
                            break
                        }
                    }
                    if !blockedBySignal {
                        for cr in railCrossings where cr.isActive || cr.gateProgress > 0.25 {
                            let d = (cr.x - p.x) * p.direction
                            if d > (p.signalStopOffset + 5.0) && d < (p.signalStopOffset + 18.0) {
                                blockedBySignal = true
                                break
                            }
                        }
                    }

                    // 歩きスマホ中に街灯にぶつかりそうになると、一瞬ハッとして立ち止まってしまう
                    if blockedBySignal {
                        p.isWaitingAtSignal = true
                        p.standing = true
                    } else if p.phoneTimer > 0 && lamps.contains(where: { abs($0.x - (p.x + p.direction * 4.2)) < 2.2 }) {
                        p.phoneTimer = 0
                        p.pauseTimer = 0.65
                    } else if !settings.weather.isRainy && p.phoneTimer <= 0 && CGFloat.random(in: 0...1) < dt * 0.06 {
                        p.pauseTimer = CGFloat.random(in: 1.5...3.5)
                    } else {
                        let archMult: CGFloat = {
                            if p.archetype == .parentStroller { return 0.78 }
                            if p.archetype == .elderly { return 0.72 }
                            if resolvedTime == .morning && (p.archetype == .salaryman || p.archetype == .student) { return 1.12 }
                            if resolvedTime == .day && p.archetype == .casual { return 0.92 }
                            return 1.0
                        }()
                        let rushMult: CGFloat = p.startledTimer > 0 ? 1.55 : (p.phoneTimer > 0 ? 0.72 : (p.tipsyTimer > 0 ? 0.78 : 1.0))
                        let speed = p.baseSpeed * weatherSpeedMult * rushMult * archMult
                        p.x += p.direction * speed * dt
                        p.walkPhase += dt * (speed * 0.28)
                    }
                }
            }

            // 寒い季節（雪・吹雪）や深夜の澄んだ空気で、口元からふわっと白い息が出る
            let coldBreathAir = settings.weather.isSnowy || (resolvedTime == .lateNight && !settings.weather.isRainy)
            if coldBreathAir && !p.isInShop && !p.isRiding && p.fade > 0.85 {
                p.breathCooldown -= dt
                if p.breathCooldown <= 0 && smoke.count < 190 {
                    p.breathCooldown = CGFloat.random(in: 2.6...4.4)
                    smoke.append(SmokePuff(
                        x: p.x + p.direction * 3.0,
                        y: p.height * 0.86,
                        vy: CGFloat.random(in: 3.6...5.4),
                        age: 0,
                        life: 0.85,
                        radius: 0.75,
                        peak: 0.30,
                        seed: CGFloat.random(in: 0...(2 * .pi))
                    ))
                }
            }

            // Wrap around screen edges smoothly (or rest off-screen when fewer people are out)
            let xBeforeWrap = p.x
            if p.x > size.width + 24 || p.x < -24 {
                let wentRight = p.x > size.width + 24
                // ナンパ成功で合流したカップルが画面外へ去ったら、元の2人に自然解除して街へ戻す
                if p.isTemporaryCouple {
                    p.isCouple = false
                    p.isTemporaryCouple = false
                    p.coupleDestination = nil
                    p.baseSpeed = CGFloat.random(in: 18...30)
                    if let partnerID = p.mergedPartnerID,
                       let pIdx = people.firstIndex(where: { $0.id == partnerID }) {
                        people[pIdx].isMergedIntoCouple = false
                        people[pIdx].direction = wentRight ? -1 : 1
                        people[pIdx].x = wentRight ? size.width + 18 : -18
                    }
                    p.mergedPartnerID = nil
                }
                if i >= activePeopleLimit && !p.isRiding && !p.isInShop {
                    p.isOffDuty = true
                } else {
                    p.x = wentRight ? -24 : size.width + 24
                }
            }
            p.dogX += p.x - xBeforeWrap

            if p.hasDog {
                updateDog(&p, dt: dt, weather: settings.weather)
            }

            people[i] = p
        }

        // 3.2. 立ち話の開始(すれ違う2人が低確率で向かい合う)
        if people.filter({ $0.chatPartnerID != nil }).count < 4 {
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

        // 3.22. 犬の散歩同士の挨拶（犬連れがすれ違うと犬たちが鼻を近づけて尻尾を振り、飼い主も軽く会釈）
        if currentTheme != .neon && !wantsUmbrella {
            dogGreetOuter: for i in 0..<people.count {
                let a = people[i]
                guard a.hasDog && !a.isOffDuty && !a.standing && a.dogGreetPartnerID == nil && a.dogGreetCooldown <= 0
                    && a.chatPartnerID == nil && a.dogSniffTimer <= 0 && a.pauseTimer <= 0 else { continue }
                for j in (i + 1)..<max(i + 1, people.count) {
                    let b = people[j]
                    guard b.hasDog && !b.isOffDuty && !b.standing && b.dogGreetPartnerID == nil && b.dogGreetCooldown <= 0
                        && b.chatPartnerID == nil && b.dogSniffTimer <= 0 && b.pauseTimer <= 0 else { continue }
                    guard abs(a.x - b.x) < 28 && a.direction != b.direction else { continue }
                    let li = a.x <= b.x ? i : j
                    let ri = li == i ? j : i
                    let mid = (people[li].x + people[ri].x) * 0.5
                    let dur: CGFloat = CGFloat.random(in: 4.0...5.4)
                    people[li].dogGreetPartnerID = people[ri].id
                    people[ri].dogGreetPartnerID = people[li].id
                    people[li].dogGreetTimer = dur
                    people[ri].dogGreetTimer = dur
                    people[li].x = mid - 12.0
                    people[ri].x = mid + 12.0
                    people[li].direction = 1
                    people[ri].direction = -1
                    break dogGreetOuter
                }
            }
        }

        // 3.25. ナンパの開始（ネオン街の夕方〜深夜のみ、専任の1人だけ・一時カップルも最大1組まで）
        let resolvedNow = resolvedMode(settings.townTimeMode)
        let flirtActiveHours = (resolvedNow == .evening || resolvedNow == .night || resolvedNow == .lateNight)
        let activeFlirts = people.filter { $0.flirtTargetID != nil }.count
        let activeTempCouples = people.filter { $0.isTemporaryCouple }.count
        if currentTheme == .neon && flirtActiveHours && activeFlirts < 1 && activeTempCouples < 1 {
            let flirtRate: CGFloat = 1.15
            flirtOuter: for i in 0..<people.count {
                let a = people[i]
                guard a.canFlirt, isFlirtReady(a) else { continue }
                for j in 0..<people.count where i != j {
                    let b = people[j]
                    guard isFlirtReady(b) else { continue }
                    guard abs(a.x - b.x) < 20 else { continue }
                    guard CGFloat.random(in: 0...1) < dt * flirtRate else { continue }
                    people[i].flirtTargetID = b.id
                    people[i].flirtTimer = CGFloat.random(in: 2.4...3.6)
                    people[i].pauseTimer = 0
                    break flirtOuter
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

        // 3.49. レア事件イベント（尾行者 & 怪盗vsおまわりさん）
        updateMysteryEvents(dt: dt, settings: settings)

        // 3.50. ネオン街のキャッチ（呼び込み）
        updateTouts(dt: dt, settings: settings)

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

        // 4. Update traffic lights, ramen stalls, cars (braking + taxi pickup), shop doors & family houses
        for i in 0..<trafficLights.count {
            trafficLights[i].timer -= dt
            if trafficLights[i].timer <= 0 {
                switch trafficLights[i].phase {
                case .green:
                    trafficLights[i].phase = .yellow
                    trafficLights[i].timer = 2.2
                case .yellow:
                    trafficLights[i].phase = .red
                    trafficLights[i].timer = 7.2
                case .red:
                    trafficLights[i].phase = .green
                    trafficLights[i].timer = 11.5
                }
            }
        }

        // 路面電車の踏切（電車接近で赤ランプ交互点滅＆遮断機降下）
        for i in 0..<railCrossings.count {
            let approaching: Bool
            if tram.active {
                let d = (railCrossings[i].x - tram.x) * tram.direction
                approaching = (d > -52 && d < 135)
            } else {
                approaching = false
            }
            railCrossings[i].isActive = approaching
            let targetGate: CGFloat = approaching ? 1.0 : 0.0
            if railCrossings[i].gateProgress < targetGate {
                railCrossings[i].gateProgress = min(1, railCrossings[i].gateProgress + dt * 2.2)
            } else if railCrossings[i].gateProgress > targetGate {
                railCrossings[i].gateProgress = max(0, railCrossings[i].gateProgress - dt * 1.9)
            }
            if approaching || railCrossings[i].gateProgress > 0.05 {
                railCrossings[i].flashPhase += dt * 7.5
            }
        }

        // 電線のスズメ・カラス（カーソルを近づけるとパッと飛び立つ）
        updateWireBirds(dt: dt, resolvedTime: resolvedTime, weather: settings.weather, mouseWorldPos: mouseWorldPos)

        // 野良猫・歩道のハト・小規模道路工事・高空の飛行機・雨上がりの虹
        updateStrayCats(dt: dt, weather: settings.weather, mouseWorldPos: mouseWorldPos)
        updatePigeons(dt: dt, resolvedTime: resolvedTime, weather: settings.weather, mouseWorldPos: mouseWorldPos)
        updateRoadwork(dt: dt, weather: settings.weather)
        updateAirplaneAndRainbow(dt: dt, settings: settings, resolvedTime: resolvedTime)

        // 朝のゴミ出しスポット（5:30〜9:10 に出現、ゴミ収集車が回収するとその場で消える）
        let isTrashMorning = (resolvedTime == .morning) || (displayH >= 5.5 && displayH < 9.15)
        for i in 0..<trashSpots.count {
            if isTrashMorning && !trashSpots[i].collectedToday {
                trashSpots[i].amount = min(1, trashSpots[i].amount + dt * 0.5)
            } else {
                trashSpots[i].amount = max(0, trashSpots[i].amount - dt * 1.35)
                if !isTrashMorning && trashSpots[i].amount <= 0.01 {
                    trashSpots[i].collectedToday = false
                }
            }
        }

        // 深夜のラーメン屋台（ネオン街の夜〜深夜にふわっと現れ、湯気が立ち昇る）
        let ramenActive = (currentTheme == .neon && (resolvedTime == .night || resolvedTime == .lateNight))
        for i in 0..<ramenStalls.count {
            ramenStalls[i].phase += dt
            if ramenActive {
                ramenStalls[i].fade = min(1, ramenStalls[i].fade + dt * 0.6)
                ramenStalls[i].steamTimer -= dt
                if ramenStalls[i].steamTimer <= 0 && smoke.count < 180 {
                    ramenStalls[i].steamTimer = CGFloat.random(in: 0.45...0.85)
                    smoke.append(SmokePuff(
                        x: ramenStalls[i].x + CGFloat.random(in: -3.5...3.5),
                        y: 15.5,
                        vy: CGFloat.random(in: 7.5...11.5),
                        age: 0,
                        life: CGFloat.random(in: 2.2...3.4),
                        radius: 1.4,
                        peak: 0.28,
                        seed: CGFloat.random(in: 0...(2 * .pi))
                    ))
                }
            } else {
                ramenStalls[i].fade = max(0, ramenStalls[i].fade - dt * 0.8)
            }
        }

        for i in 0..<buildings.count {
            if buildings[i].isFamilyHouse {
                buildings[i].familyPhase += dt
                buildings[i].familyDoorCooldown = max(0, buildings[i].familyDoorCooldown - dt)
                let someoneAtFamilyDoor = people.contains { ($0.isEnteringShop || $0.isExitingShop) && $0.shopBuildingIndex == i }
                if !someoneAtFamilyDoor {
                    buildings[i].familyDoorOpen = max(0, buildings[i].familyDoorOpen - dt * 3.5)
                }
            }
            if buildings[i].isApartmentHouse {
                buildings[i].apartmentPhase += dt
            }
            if buildings[i].isNeonLoungeBuilding {
                buildings[i].loungePhase += dt
            }
            guard buildings[i].hasShop else { continue }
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

        // タクシーの手挙げ乗客マッチング
        for pIdx in people.indices where people[pIdx].isHailingTaxi && !people[pIdx].isBoardingTaxi {
            let pid = people[pIdx].id
            let alreadyClaimed = cars.contains { $0.pickupPassengerID == pid }
            if !alreadyClaimed {
                if let cIdx = cars.indices.first(where: { idx in
                    let c = cars[idx]
                    guard c.isTaxi && !c.isOffDuty && c.pickupPassengerID == nil && c.dwellTimer <= 0 else { return false }
                    let dist = (people[pIdx].x - c.x) * c.direction
                    return dist > 28 && dist < 210
                }) {
                    cars[cIdx].pickupPassengerID = pid
                }
            }
        }

        // 宅配バンの配達員アニメーション更新（玄関へ段ボールを運んで戻ってくる）
        updateDeliveryCourier(dt: dt)

        let activeCarLimit = max(1, Int(round(CGFloat(cars.count) * profile.activeCarRatio)))
        let deliveryVanHours = (resolvedTime == .day || resolvedTime == .evening || resolvedTime == .night)
        let garbageTruckHours = (currentTheme != .neon) && isTrashMorning && trashSpots.contains(where: { !$0.collectedToday && $0.amount > 0.2 })
        let activeAmbulanceX: CGFloat? = cars.first(where: { $0.isAmbulance && !$0.isOffDuty })?.x
        for i in 0..<cars.count {
            if cars[i].isAmbulance {
                if cars[i].isOffDuty {
                    cars[i].ambulanceCooldown -= dt
                    if cars[i].ambulanceCooldown <= 0 {
                        cars[i].isOffDuty = false
                        cars[i].direction = Bool.random() ? 1 : -1
                        cars[i].x = cars[i].direction > 0 ? -90 : size.width + 90
                        cars[i].currentSpeed = cars[i].speed
                    }
                    continue
                }
            }
            let isNightPatrol = cars[i].isPatrolCar && (resolvedTime == .night || resolvedTime == .lateNight)
            let isSpecialActive: Bool = {
                if cars[i].isAmbulance { return true }
                if cars[i].isPatrolCar { return isNightPatrol }
                if cars[i].isGarbageTruck { return garbageTruckHours }
                if cars[i].isDeliveryVan { return deliveryVanHours }
                return i < activeCarLimit
            }()
            if cars[i].isOffDuty {
                if isSpecialActive {
                    cars[i].isOffDuty = false
                    cars[i].x = cars[i].direction > 0 ? -80 : size.width + 80
                    cars[i].currentSpeed = cars[i].speed
                    cars[i].pickupPassengerID = nil
                    cars[i].collectingTrashIndex = nil
                    cars[i].dwellTimer = 0
                    cars[i].hazardTimer = 0
                }
                continue
            }

            cars[i].deliveryCooldown = max(0, cars[i].deliveryCooldown - dt)
            if cars[i].hazardTimer > 0 { cars[i].hazardTimer = max(0, cars[i].hazardTimer - dt) }

            // タクシー乗降・ゴミ収集・宅配ハザード停車中
            if cars[i].dwellTimer > 0 {
                cars[i].dwellTimer -= dt
                cars[i].currentSpeed = 0
                cars[i].isBraking = true
                if let tIdx = cars[i].collectingTrashIndex, trashSpots.indices.contains(tIdx), cars[i].dwellTimer <= 1.0 {
                    trashSpots[tIdx].collectedToday = true
                    cars[i].collectingTrashIndex = nil
                }
                if cars[i].dwellTimer <= 0 {
                    cars[i].pickupPassengerID = nil
                    cars[i].collectingTrashIndex = nil
                    cars[i].hazardTimer = 0
                }
                continue
            }

            var targetSpeed = cars[i].speed
            var shouldBrake = false

            // 0. 救急車が接近中は周囲の一般車が一斉に減速停車して道を譲る！
            if !cars[i].isAmbulance && !cars[i].isPatrolCar, let ambX = activeAmbulanceX {
                if abs(ambX - cars[i].x) < 165 {
                    targetSpeed = 0
                    shouldBrake = true
                }
            }

            // 1. 信号機の赤・黄で減速停車！（救急車は交差点で少し減速しつつ慎重通過）
            for light in trafficLights where light.phase == .red || light.phase == .yellow {
                let d = (light.x - cars[i].x) * cars[i].direction
                if d > 14 && d < 78 {
                    if cars[i].isAmbulance {
                        targetSpeed = min(targetSpeed, 62.0)
                    } else {
                        let frac = max(0, (d - 16) / 62.0)
                        targetSpeed = min(targetSpeed, cars[i].speed * frac * frac)
                        if d < 22 { targetSpeed = 0 }
                        shouldBrake = true
                    }
                }
            }

            // 1.5. 踏切の遮断機が下りているときは手前で停車
            for cr in railCrossings where cr.isActive || cr.gateProgress > 0.2 {
                let d = (cr.x - cars[i].x) * cars[i].direction
                if d > 16 && d < 88 {
                    let frac = max(0, (d - 22) / 66.0)
                    targetSpeed = min(targetSpeed, cars[i].speed * frac * frac)
                    if d < 26 { targetSpeed = 0 }
                    shouldBrake = true
                }
            }

            // 1.8. 道路工事のカラーコーン付近では少し減速して安全通過
            if roadwork.active && roadwork.fade > 0.4 {
                let d = (roadwork.x - cars[i].x) * cars[i].direction
                if d > -18 && d < 62 {
                    targetSpeed = min(targetSpeed, cars[i].speed * 0.52)
                    if d > 8 { shouldBrake = true }
                }
            }

            // 2. 前方の停車中車両の後ろで自然に減速停車
            for j in 0..<cars.count where j != i && !cars[j].isOffDuty && cars[j].direction == cars[i].direction {
                let d = (cars[j].x - cars[i].x) * cars[i].direction
                if d > 0 && d < 56 && cars[j].currentSpeed < cars[i].currentSpeed {
                    targetSpeed = min(targetSpeed, d < 36 ? 0 : cars[j].currentSpeed)
                    shouldBrake = true
                }
            }

            // 3. 手を挙げたお客さんのところへ減速停車して乗せる
            if let pid = cars[i].pickupPassengerID {
                if let pIdx = people.firstIndex(where: { $0.id == pid }), people[pIdx].isHailingTaxi {
                    let d = (people[pIdx].x - cars[i].x) * cars[i].direction
                    if d > -10 && d < 120 {
                        if d <= 9.0 {
                            targetSpeed = 0
                            cars[i].currentSpeed = 0
                            cars[i].dwellTimer = 1.65
                            cars[i].isBraking = true
                            people[pIdx].isBoardingTaxi = true
                            continue
                        } else {
                            let frac = max(0.10, (d - 6) / 114.0)
                            targetSpeed = min(targetSpeed, cars[i].speed * frac)
                            shouldBrake = true
                        }
                    } else if d <= -10 {
                        cars[i].pickupPassengerID = nil
                    }
                } else {
                    cars[i].pickupPassengerID = nil
                }
            }

            // 3.5. 朝のゴミ収集車：未回収のゴミ出しスポット前で一時停止して回収する！
            if cars[i].isGarbageTruck {
                if let tIdx = trashSpots.indices.first(where: { idx in
                    let spot = trashSpots[idx]
                    guard !spot.collectedToday && spot.amount > 0.35 else { return false }
                    let d = (spot.x - cars[i].x) * cars[i].direction
                    return d > -4 && d < 110
                }) {
                    let d = (trashSpots[tIdx].x - cars[i].x) * cars[i].direction
                    if d <= 10 {
                        cars[i].currentSpeed = 0
                        cars[i].dwellTimer = 3.2
                        cars[i].hazardTimer = 3.2
                        cars[i].collectingTrashIndex = tIdx
                        cars[i].isBraking = true
                        continue
                    } else {
                        let frac = max(0.12, (d - 6) / 104.0)
                        targetSpeed = min(targetSpeed, cars[i].speed * frac)
                        shouldBrake = true
                    }
                }
            }

            // 3.6. 宅配・納品バン：コンビニや住宅の前でハザード点滅させて一時停車
            if cars[i].isDeliveryVan && cars[i].deliveryCooldown <= 0 {
                if let bIdx = buildings.indices.first(where: { idx in
                    let b = buildings[idx]
                    let isTarget = (b.hasShop && b.shopKind == .convenience) || b.isFamilyHouse || b.isApartmentHouse
                    guard isTarget else { return false }
                    let stopX = b.x + b.width * 0.5
                    let d = (stopX - cars[i].x) * cars[i].direction
                    return d > -4 && d < 96
                }) {
                    let stopX = buildings[bIdx].x + buildings[bIdx].width * 0.5
                    let d = (stopX - cars[i].x) * cars[i].direction
                    if d <= 10 {
                        let wait: CGFloat = 7.4
                        cars[i].currentSpeed = 0
                        cars[i].dwellTimer = wait
                        cars[i].hazardTimer = wait
                        cars[i].deliveryCooldown = CGFloat.random(in: 28...46)
                        cars[i].isBraking = true
                        // 配達員がバンから降りて段ボールを玄関へ運ぶ！
                        let b = buildings[bIdx]
                        let doorX = b.hasShop ? (b.x + b.shopDoorOffset) : (b.x + b.width * 0.5)
                        deliveryCourier = TownDeliveryCourier(
                            active: true,
                            carIndex: i,
                            buildingIndex: bIdx,
                            x: cars[i].x,
                            vanX: cars[i].x,
                            doorX: doorX,
                            direction: doorX >= cars[i].x ? 1 : -1,
                            walkPhase: 0,
                            carryingBox: true,
                            returning: false,
                            pauseAtDoor: 0,
                            fade: 0
                        )
                        continue
                    } else {
                        let frac = max(0.14, (d - 6) / 90.0)
                        targetSpeed = min(targetSpeed, cars[i].speed * frac)
                        shouldBrake = true
                    }
                }
            }

            // 滑らかな加減速
            let accelRate: CGFloat = targetSpeed < cars[i].currentSpeed ? 115.0 : 58.0
            if cars[i].currentSpeed < targetSpeed {
                cars[i].currentSpeed = min(targetSpeed, cars[i].currentSpeed + accelRate * dt)
            } else {
                cars[i].currentSpeed = max(targetSpeed, cars[i].currentSpeed - accelRate * dt)
            }
            cars[i].isBraking = shouldBrake || (cars[i].currentSpeed < 4.0)
            cars[i].x += cars[i].direction * cars[i].currentSpeed * dt

            if cars[i].direction > 0 && cars[i].x > size.width + 90 {
                if cars[i].isAmbulance {
                    cars[i].isOffDuty = true
                    cars[i].ambulanceCooldown = CGFloat.random(in: 55...95)
                } else if !isSpecialActive {
                    cars[i].isOffDuty = true
                } else {
                    cars[i].x = -90
                }
            } else if cars[i].direction < 0 && cars[i].x < -90 {
                if cars[i].isAmbulance {
                    cars[i].isOffDuty = true
                    cars[i].ambulanceCooldown = CGFloat.random(in: 55...95)
                } else if !isSpecialActive {
                    cars[i].isOffDuty = true
                } else {
                    cars[i].x = size.width + 90
                }
            }
        }

        // 4.5. Update cyclists & food delivery riders (配達員はネオン街の夕方〜夜も走る！)
        let cyclistSpeedMult: CGFloat = {
            switch settings.weather {
            case .rain, .thunderstorm: return 1.18
            case .blizzard: return 0.72
            case .snow: return 0.85
            default: return 1.0
            }
        }() * profile.walkSpeedMult
        let deliveryAllowed = (resolvedTime == .day || resolvedTime == .evening || resolvedTime == .night)
        let postalAllowed = (currentTheme != .neon) && (resolvedTime == .morning || resolvedTime == .day)
        for i in 0..<cyclists.count {
            let canSpawn: Bool = {
                if cyclists[i].isPostalScooter { return postalAllowed }
                if cyclists[i].isDelivery { return deliveryAllowed }
                return profile.cyclistsEnabled
            }()
            if cyclists[i].active {
                cyclists[i].stopCooldown = max(0, cyclists[i].stopCooldown - dt)
                if cyclists[i].stopTimer > 0 {
                    cyclists[i].stopTimer -= dt
                    cyclists[i].isWaitingAtSignal = true
                    continue
                }
                // 赤い郵便カブは郵便ポストや住宅の前で一時停止して集配！
                if cyclists[i].isPostalScooter && cyclists[i].stopCooldown <= 0 {
                    let nearPost = mailboxes.contains(where: { abs($0.x - cyclists[i].x) < 6.0 })
                        || buildings.contains(where: { ($0.isFamilyHouse || $0.isApartmentHouse) && abs(($0.x + $0.width * 0.5) - cyclists[i].x) < 7.0 })
                    if nearPost {
                        cyclists[i].stopTimer = CGFloat.random(in: 2.2...3.4)
                        cyclists[i].stopCooldown = CGFloat.random(in: 14.0...24.0)
                        cyclists[i].isWaitingAtSignal = true
                        continue
                    }
                }
                var stopped = false
                for light in trafficLights where light.phase == .red || light.phase == .yellow {
                    let d = (light.x - cyclists[i].x) * cyclists[i].direction
                    if d > 12 && d < 28 { stopped = true; break }
                }
                if !stopped {
                    for cr in railCrossings where cr.isActive || cr.gateProgress > 0.25 {
                        let d = (cr.x - cyclists[i].x) * cyclists[i].direction
                        if d > 16 && d < 34 { stopped = true; break }
                    }
                }
                cyclists[i].isWaitingAtSignal = stopped
                if !stopped {
                    let speed = cyclists[i].baseSpeed * cyclistSpeedMult
                    cyclists[i].x += cyclists[i].direction * speed * dt
                    cyclists[i].pedalPhase += dt * (speed * 0.17)
                    cyclists[i].wheelAngle += cyclists[i].direction * dt * (speed / 3.4)
                }
                if (cyclists[i].direction > 0 && cyclists[i].x > size.width + 40)
                    || (cyclists[i].direction < 0 && cyclists[i].x < -40) {
                    cyclists[i].active = false
                    cyclists[i].isWaitingAtSignal = false
                    cyclists[i].cooldown = CGFloat.random(in: cyclists[i].isPostalScooter ? 14.0...28.0 : (cyclists[i].isDelivery ? 10.0...22.0 : profile.cyclistCooldownRange))
                }
            } else if canSpawn {
                cyclists[i].cooldown -= dt
                if cyclists[i].cooldown <= 0 {
                    cyclists[i].active = true
                    cyclists[i].direction = Bool.random() ? 1 : -1
                    cyclists[i].x = cyclists[i].direction > 0 ? -32 : size.width + 32
                    cyclists[i].baseSpeed = CGFloat.random(in: cyclists[i].isPostalScooter ? 58...68 : (cyclists[i].isDelivery ? 48...60 : 42...56))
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

    struct DayCycleProfile {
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
        let izakayaOpen: Bool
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

    func dayCycleProfile(for mode: TownTimeMode) -> DayCycleProfile {
        if currentTheme == .neon {
            // ネオン街は昼夜逆転: 朝〜昼は静かに眠り、夕方から灯り始め、夜〜深夜に賑わう
            switch resolvedMode(mode) {
            case .morning:
                return DayCycleProfile(
                    activePeopleRatio: 0.24, walkSpeedMult: 0.90,
                    activeCarRatio: 0.32,
                    cyclistsEnabled: false, cyclistCooldownRange: 20.0...40.0,
                    tramRunning: false, tramCooldownRange: 30.0...60.0,
                    maxQueuePerStop: 0, queueJoinRate: 0,
                    cafeOpen: false, izakayaOpen: false, laundryAllowed: false
                )
            case .day:
                return DayCycleProfile(
                    activePeopleRatio: 0.32, walkSpeedMult: 0.92,
                    activeCarRatio: 0.40,
                    cyclistsEnabled: false, cyclistCooldownRange: 20.0...40.0,
                    tramRunning: false, tramCooldownRange: 30.0...60.0,
                    maxQueuePerStop: 0, queueJoinRate: 0,
                    cafeOpen: false, izakayaOpen: false, laundryAllowed: false
                )
            case .evening:
                return DayCycleProfile(
                    activePeopleRatio: 0.72, walkSpeedMult: 1.00,
                    activeCarRatio: 0.78,
                    cyclistsEnabled: false, cyclistCooldownRange: 20.0...40.0,
                    tramRunning: false, tramCooldownRange: 30.0...60.0,
                    maxQueuePerStop: 0, queueJoinRate: 0,
                    cafeOpen: false, izakayaOpen: true, laundryAllowed: false
                )
            case .night, .world, .real:
                return DayCycleProfile(
                    activePeopleRatio: 0.98, walkSpeedMult: 1.04,
                    activeCarRatio: 0.96,
                    cyclistsEnabled: false, cyclistCooldownRange: 20.0...40.0,
                    tramRunning: false, tramCooldownRange: 30.0...60.0,
                    maxQueuePerStop: 0, queueJoinRate: 0,
                    cafeOpen: false, izakayaOpen: true, laundryAllowed: false
                )
            case .lateNight:
                return DayCycleProfile(
                    activePeopleRatio: 0.85, walkSpeedMult: 0.96,
                    activeCarRatio: 0.92,
                    cyclistsEnabled: false, cyclistCooldownRange: 20.0...40.0,
                    tramRunning: false, tramCooldownRange: 30.0...60.0,
                    maxQueuePerStop: 0, queueJoinRate: 0,
                    cafeOpen: false, izakayaOpen: true, laundryAllowed: false
                )
            }
        }

        switch resolvedMode(mode) {
        case .morning:
            // 通勤・通学ラッシュ: 人・車・自転車が多く、電停に乗車の列ができる
            return DayCycleProfile(
                activePeopleRatio: 1.0, walkSpeedMult: 1.16,
                activeCarRatio: 1.0,
                cyclistsEnabled: true, cyclistCooldownRange: 2.5...7.0,
                tramRunning: true, tramCooldownRange: 6.0...12.0,
                maxQueuePerStop: 5, queueJoinRate: 2.6,
                cafeOpen: true, izakayaOpen: false, laundryAllowed: true
            )
        case .day:
            return DayCycleProfile(
                activePeopleRatio: 0.72, walkSpeedMult: 1.0,
                activeCarRatio: 0.65,
                cyclistsEnabled: true, cyclistCooldownRange: 6.0...14.0,
                tramRunning: true, tramCooldownRange: 13.0...22.0,
                maxQueuePerStop: 2, queueJoinRate: 0.8,
                cafeOpen: true, izakayaOpen: false, laundryAllowed: true
            )
        case .evening:
            // 帰宅ラッシュ: 乗る人はほとんどおらず、電車から降りてくる人が多い。居酒屋が開店し、洗濯物は取り込まれる
            return DayCycleProfile(
                activePeopleRatio: 0.95, walkSpeedMult: 1.10,
                activeCarRatio: 0.92,
                cyclistsEnabled: true, cyclistCooldownRange: 3.5...9.0,
                tramRunning: true, tramCooldownRange: 7.5...13.0,
                maxQueuePerStop: 1, queueJoinRate: 0.22,
                cafeOpen: true, izakayaOpen: true, laundryAllowed: false
            )
        case .night, .world, .real:
            return DayCycleProfile(
                activePeopleRatio: 0.55, walkSpeedMult: 0.95,
                activeCarRatio: 0.50,
                cyclistsEnabled: true, cyclistCooldownRange: 9.0...18.0,
                tramRunning: true, tramCooldownRange: 16.0...26.0,
                maxQueuePerStop: 2, queueJoinRate: 0.55,
                cafeOpen: true, izakayaOpen: true, laundryAllowed: false
            )
        case .lateNight:
            // 深夜: カフェ・本屋は閉店＆終電でお休み。居酒屋だけぽつんと赤ちょうちんが灯る
            return DayCycleProfile(
                activePeopleRatio: 0.18, walkSpeedMult: 0.86,
                activeCarRatio: 0.22,
                cyclistsEnabled: false, cyclistCooldownRange: 20.0...40.0,
                tramRunning: false, tramCooldownRange: 30.0...60.0,
                maxQueuePerStop: 0, queueJoinRate: 0,
                cafeOpen: false, izakayaOpen: true, laundryAllowed: false
            )
        }
    }

    /// 電柱と電柱を結ぶゆるく垂れた電線上の座標を返す（描画と鳥の着地で共通利用）
    func wirePoint(spanIndex: Int, t: CGFloat, wireIndex: Int = 0) -> CGPoint {
        guard spanIndex >= 0 && spanIndex + 1 < utilityPoles.count else { return .zero }
        let p0 = utilityPoles[spanIndex]
        let p1 = utilityPoles[spanIndex + 1]
        let x = p0.x + (p1.x - p0.x) * t
        let y0 = p0.height - 2.4 - CGFloat(wireIndex) * 3.0
        let y1 = p1.height - 2.4 - CGFloat(wireIndex) * 3.0
        let spanW = abs(p1.x - p0.x)
        let sag = min(10.5, spanW * 0.048) * 4.0 * t * (1.0 - t)
        let y = y0 + (y1 - y0) * t - sag
        return CGPoint(x: x, y: y)
    }

    private func updateWireBirds(dt: CGFloat, resolvedTime: TownTimeMode, weather: WeatherType, mouseWorldPos: CGPoint?) {
        guard utilityPoles.count >= 2 else { return }
        let badWeather = (weather == .thunderstorm || weather == .blizzard)
        for i in 0..<wireBirds.count {
            var b = wireBirds[i]
            let spanCount = utilityPoles.count - 1
            if b.spanIndex >= spanCount { b.spanIndex = max(0, spanCount - 1) }

            let activeNow: Bool = {
                if badWeather { return false }
                return resolvedTime == .morning || resolvedTime == .day || resolvedTime == .evening
            }()

            if b.isFlying {
                b.wingPhase += dt * (b.isCrow ? 11.5 : 18.0)
                b.x += b.vx * dt
                b.y += b.vy * dt
                b.vy += 8.0 * dt
                b.stateTimer -= dt
                let target = wirePoint(spanIndex: b.spanIndex, t: b.wireT, wireIndex: 0)
                if activeNow && b.stateTimer < 1.8 {
                    let dx = target.x - b.x
                    let dy = target.y - b.y
                    b.vx += dx * dt * 2.8
                    b.vy += (dy - 4.0) * dt * 2.8
                    b.vx *= pow(0.35, dt)
                    b.vy *= pow(0.35, dt)
                    if hypot(dx, dy) < 3.5 {
                        b.isFlying = false
                        b.x = target.x
                        b.y = target.y
                        b.stateTimer = CGFloat.random(in: 9.0...24.0)
                        b.facing = Bool.random() ? 1 : -1
                    }
                } else if b.stateTimer <= 0 && activeNow {
                    // 飛び去ったあとに別の電線スパンへ舞い戻る準備
                    b.spanIndex = Int.random(in: 0..<spanCount)
                    b.wireT = CGFloat.random(in: 0.16...0.84)
                    let nextTarget = wirePoint(spanIndex: b.spanIndex, t: b.wireT, wireIndex: 0)
                    b.x = nextTarget.x + (Bool.random() ? -90 : 90)
                    b.y = nextTarget.y + CGFloat.random(in: 36...60)
                    b.vx = (nextTarget.x - b.x) * 0.65
                    b.vy = -12
                    b.stateTimer = 2.6
                }
            } else {
                let pt = wirePoint(spanIndex: b.spanIndex, t: b.wireT, wireIndex: 0)
                b.x = pt.x
                b.y = pt.y
                b.hopPhase += dt * 2.6
                b.stateTimer -= dt
                // マウスカーソルを電線の鳥に近づけるとパッと飛び立つ！
                let cursorSpooked: Bool = {
                    guard let m = mouseWorldPos else { return false }
                    return hypot(m.x - b.x, m.y - b.y) < 28.0
                }()
                if !activeNow || b.stateTimer <= 0 || cursorSpooked {
                    b.isFlying = true
                    if let m = mouseWorldPos, cursorSpooked {
                        b.facing = (b.x >= m.x) ? 1 : -1
                    } else {
                        b.facing = Bool.random() ? 1 : -1
                    }
                    b.vx = b.facing * CGFloat.random(in: 36...58)
                    b.vy = CGFloat.random(in: 20...34)
                    b.stateTimer = CGFloat.random(in: 4.5...9.0)
                    if spanCount > 1 {
                        b.spanIndex = Int.random(in: 0..<spanCount)
                        b.wireT = CGFloat.random(in: 0.16...0.84)
                    }
                }
            }
            wireBirds[i] = b
        }
    }

    private func updateStrayCats(dt: CGFloat, weather: WeatherType, mouseWorldPos: CGPoint?) {
        let isRainy = weather.isRainy || weather == .blizzard
        for i in 0..<strayCats.count {
            var c = strayCats[i]
            c.tailPhase += dt * (c.state == .petted ? 5.2 : 2.4)
            c.stateTimer -= dt

            // カーソルをそっと近づけると足を止めて尻尾を振る（雨天や高所は除く）
            let cursorNear: Bool = {
                guard !isRainy, let m = mouseWorldPos else { return false }
                return abs(m.x - c.x) < 22 && m.y < 32
            }()
            if cursorNear && c.state != .perched {
                c.state = .petted
                c.y += (0 - c.y) * min(1, dt * 8)
                strayCats[i] = c
                continue
            } else if c.state == .petted && !cursorNear {
                c.state = .walking
                c.stateTimer = CGFloat.random(in: 6...14)
            }

            if isRainy {
                // 雨の日は最寄りのお店のオーニング下へ小走りで雨宿り
                if let shelterX = buildings.filter({ $0.hasShop }).map({ $0.x + $0.width * 0.5 }).min(by: { abs($0 - c.x) < abs($1 - c.x) }) {
                    let dx = shelterX - c.x
                    if abs(dx) > 4.0 {
                        c.state = .walking
                        c.direction = dx > 0 ? 1 : -1
                        c.x += c.direction * 22.0 * dt
                        c.walkPhase += dt * 7.0
                        c.y += (0 - c.y) * min(1, dt * 8)
                    } else {
                        c.state = .sheltering
                        c.y += (0 - c.y) * min(1, dt * 8)
                    }
                }
                strayCats[i] = c
                continue
            } else if c.state == .sheltering {
                c.state = .walking
                c.stateTimer = CGFloat.random(in: 6...12)
            }

            switch c.state {
            case .walking:
                c.x += c.direction * 13.5 * dt
                c.walkPhase += dt * 4.8
                c.y += (0 - c.y) * min(1, dt * 8)
                if c.x < 30 { c.direction = 1 } else if c.x > size.width - 30 { c.direction = -1 }
                // ベンチや自販機のそばでピョンと上に飛び乗る／横で丸まって昼寝する
                if c.stateTimer <= 0 {
                    if let vm = vendingMachines.first(where: { abs($0.x - c.x) < 12 }) {
                        c.state = .perched
                        c.x = vm.x
                        c.perchY = 14.4
                        c.stateTimer = CGFloat.random(in: 9...18)
                    } else if let bn = benches.first(where: { abs($0.x - c.x) < 12 }) {
                        c.state = .perched
                        c.x = bn.x + CGFloat.random(in: -3...3)
                        c.perchY = 4.6
                        c.stateTimer = CGFloat.random(in: 9...18)
                    } else {
                        c.state = .napping
                        c.stateTimer = CGFloat.random(in: 10...20)
                    }
                }
            case .perched:
                c.y += (c.perchY - c.y) * min(1, dt * 7.5)
                if c.stateTimer <= 0 {
                    c.state = .walking
                    c.direction = Bool.random() ? 1 : -1
                    c.stateTimer = CGFloat.random(in: 8...18)
                }
            case .napping:
                c.y += (0 - c.y) * min(1, dt * 8)
                if c.stateTimer <= 0 {
                    c.state = .walking
                    c.direction = Bool.random() ? 1 : -1
                    c.stateTimer = CGFloat.random(in: 8...18)
                }
            case .sheltering, .petted:
                break
            }
            strayCats[i] = c
        }
    }

    private func updatePigeons(dt: CGFloat, resolvedTime: TownTimeMode, weather: WeatherType, mouseWorldPos: CGPoint?) {
        let activeDay = (currentTheme != .neon) && !weather.isRainy && !weather.isSnowy
            && (resolvedTime == .morning || resolvedTime == .day)
        guard activeDay else { return }

        for i in 0..<pigeons.count {
            var pg = pigeons[i]
            if pg.isFlying {
                pg.wingPhase += dt * 22.0
                pg.x += pg.vx * dt
                pg.y += pg.vy * dt
                pg.vy -= 56.0 * dt
                if pg.y <= 0 {
                    pg.y = 0
                    pg.vx = 0
                    pg.vy = 0
                    pg.isFlying = false
                    pg.stateTimer = CGFloat.random(in: 3.5...9.0)
                }
            } else {
                pg.peckPhase += dt * 4.5
                pg.stateTimer -= dt
                if pg.stateTimer <= 0 {
                    pg.direction = Bool.random() ? 1 : -1
                    pg.stateTimer = CGFloat.random(in: 2.5...7.0)
                }
                // ゆっくり首を振りながら数ピクセル歩く
                if sin(pg.peckPhase * 0.45) > 0.3 {
                    pg.x = max(35, min(size.width - 35, pg.x + pg.direction * 7.5 * dt))
                }
                // 人・車・自転車・カーソルが近づくとパタパタっと軽く飛んで避ける
                var spookX: CGFloat? = nil
                if let m = mouseWorldPos, abs(m.x - pg.x) < 24 && m.y < 32 {
                    spookX = m.x
                } else if let p = people.first(where: { !$0.isOffDuty && !$0.isInShop && !$0.isRiding && abs($0.x - pg.x) < 15 }) {
                    spookX = p.x
                } else if let car = cars.first(where: { !$0.isOffDuty && abs($0.x - pg.x) < 24 }) {
                    spookX = car.x
                }
                if let sx = spookX {
                    let awayDir: CGFloat = (pg.x >= sx) ? 1 : -1
                    pg.direction = awayDir
                    pg.isFlying = true
                    pg.vx = awayDir * CGFloat.random(in: 36...54)
                    pg.vy = CGFloat.random(in: 24...34)
                }
            }
            pigeons[i] = pg
        }
    }

    private func updateRoadwork(dt: CGFloat, weather: WeatherType) {
        if weather == .thunderstorm || weather == .blizzard {
            roadwork.fade = max(0, roadwork.fade - dt * 0.8)
            if roadwork.fade <= 0.01 { roadwork.active = false }
            return
        }
        if roadwork.active {
            roadwork.wavePhase += dt * 2.8
            roadwork.duration -= dt
            if roadwork.duration > 3.0 {
                roadwork.fade = min(1, roadwork.fade + dt * 0.5)
            } else {
                roadwork.fade = max(0, roadwork.fade - dt * 0.4)
                if roadwork.duration <= 0 {
                    roadwork.active = false
                    roadwork.cooldown = CGFloat.random(in: 65...115)
                }
            }
        } else {
            roadwork.cooldown -= dt
            if roadwork.cooldown <= 0 && size.width > 500 {
                // 電停・信号・踏切・お店・ベンチと重ならない落ち着いた場所を選ぶ
                for _ in 0..<12 {
                    let rx = CGFloat.random(in: 95...(size.width - 95))
                    let crowded = stops.contains(where: { abs($0.x - rx) < 52 })
                        || trafficLights.contains(where: { abs($0.x - rx) < 50 })
                        || railCrossings.contains(where: { abs($0.x - rx) < 56 })
                        || benches.contains(where: { abs($0.x - rx) < 34 })
                        || vendingMachines.contains(where: { abs($0.x - rx) < 34 })
                        || ramenStalls.contains(where: { abs($0.x - rx) < 42 })
                        || buildings.contains(where: { ($0.hasShop || $0.isFamilyHouse || $0.isApartmentHouse) && abs(($0.x + $0.width * 0.5) - rx) < ($0.width * 0.5 + 16) })
                    if !crowded {
                        roadwork.active = true
                        roadwork.x = rx
                        roadwork.fade = 0
                        roadwork.duration = CGFloat.random(in: 30...44)
                        break
                    }
                }
                if !roadwork.active { roadwork.cooldown = 18 }
            }
        }
    }

    private func updateAirplaneAndRainbow(dt: CGFloat, settings: WeatherSettingsSnapshot, resolvedTime: TownTimeMode) {
        // 1. 高空をゆっくり横切る飛行機（赤・白の点滅灯）
        if airplane.active {
            airplane.x += airplane.vx * dt
            airplane.y += airplane.vy * dt
            airplane.blinkPhase += dt * 4.5
            if airplane.x > size.width + 60 || airplane.x < -60 {
                airplane.active = false
                airplane.cooldown = CGFloat.random(in: 24...52)
            }
        } else {
            airplane.cooldown -= dt
            if airplane.cooldown <= 0 && size.width > 400 {
                let dir: CGFloat = Bool.random() ? 1 : -1
                airplane.active = true
                airplane.x = dir > 0 ? -30 : size.width + 30
                airplane.y = CGFloat.random(in: 148...205)
                airplane.vx = dir * CGFloat.random(in: 15...22)
                airplane.vy = CGFloat.random(in: -1.4...1.8)
            }
        }

        // 2. 雨上がりのうっすら虹（雨から晴れ系へ切り替わったあと数分間だけ淡く現れる）
        if settings.weather.isRainy {
            recentRainMemory = min(150.0, recentRainMemory + dt * 12.0)
            rainbowAlpha = max(0, rainbowAlpha - dt * 0.4)
        } else {
            let daylightSky = (resolvedTime == .morning || resolvedTime == .day || resolvedTime == .evening)
            if recentRainMemory > 0 && daylightSky && !settings.weather.isSnowy {
                recentRainMemory = max(0, recentRainMemory - dt)
                let target = min(1.0, recentRainMemory / 25.0) * 0.16
                rainbowAlpha += (target - rainbowAlpha) * min(1, dt * 0.45)
            } else {
                recentRainMemory = max(0, recentRainMemory - dt * 3.0)
                rainbowAlpha = max(0, rainbowAlpha - dt * 0.25)
            }
        }
    }

    private func isChatReady(_ p: TownPerson) -> Bool {
        p.groupSize == 1 && !p.isCouple && !p.isOffDuty && !p.isMergedIntoCouple
            && p.flirtTargetID == nil && p.vendingIndex == nil && p.benchIndex == nil && !p.isWaitingAtSignal
            && p.targetBenchIndex == nil && p.trashDropSpotIndex == nil && p.dogGreetPartnerID == nil
            && !p.isHailingTaxi && !p.isBoardingTaxi && !p.isShelteringRain && p.stargazeTimer <= 0
            && p.chatPartnerID == nil && p.chatCooldown <= 0
            && !p.isShoveling && p.buildingSnowmanID == nil && p.pauseTimer <= 0
            && p.shelteredAmount < 0.05 && p.stopIndex == nil
            && !p.isRiding && !p.isBoarding && !p.isAlighting
            && !p.isSweeping && p.picnicID == nil && p.sitBlend < 0.05
            && p.fade >= 1 && p.x > 20 && p.x < size.width - 20
    }

    private func isFlirtReady(_ p: TownPerson) -> Bool {
        p.groupSize == 1 && !p.isCouple && !p.isOffDuty && !p.isMergedIntoCouple && !p.hasDog
            && p.flirtTargetID == nil && p.flirtCooldown <= 0 && p.vendingIndex == nil && p.benchIndex == nil && !p.isWaitingAtSignal
            && p.targetBenchIndex == nil && p.trashDropSpotIndex == nil && p.dogGreetPartnerID == nil
            && !p.isHailingTaxi && !p.isBoardingTaxi && !p.isShelteringRain && p.stargazeTimer <= 0
            && p.chatPartnerID == nil && p.stopIndex == nil
            && !p.isRiding && !p.isBoarding && !p.isAlighting
            && !p.isInShop && !p.isEnteringShop && !p.isExitingShop
            && !p.isShoveling && p.buildingSnowmanID == nil
            && !p.isSweeping && p.picnicID == nil && p.sitBlend < 0.05
            && p.tipsyTimer <= 0 && p.phoneTimer <= 0 && p.startledTimer <= 0
            && p.fade >= 1 && p.x > 40 && p.x < size.width - 40
    }

    /// 犬: 飼い主の少し前をトコトコ歩く。雪ではピョンピョン、雨は飼い主の近くを早足、立ち話中は尻尾ブンブン。
    private func updateDeliveryCourier(dt: CGFloat) {
        guard deliveryCourier.active else { return }
        var c = deliveryCourier
        if !c.returning {
            c.fade = min(1, c.fade + dt * 3.5)
            if c.pauseAtDoor > 0 {
                c.pauseAtDoor -= dt
                if let bIdx = c.buildingIndex, buildings.indices.contains(bIdx) {
                    if buildings[bIdx].hasShop {
                        buildings[bIdx].shopDoorOpen = min(1, buildings[bIdx].shopDoorOpen + dt * 4.0)
                    } else if buildings[bIdx].isFamilyHouse {
                        buildings[bIdx].familyDoorOpen = min(1, buildings[bIdx].familyDoorOpen + dt * 4.0)
                    }
                }
                if c.pauseAtDoor <= 0 {
                    c.carryingBox = false
                    c.returning = true
                    c.direction = c.vanX >= c.x ? 1 : -1
                }
            } else if abs(c.x - c.doorX) > 2.2 {
                c.direction = c.doorX > c.x ? 1 : -1
                c.x += c.direction * 30.0 * dt
                c.walkPhase += dt * 9.5
            } else {
                c.pauseAtDoor = 1.25
            }
        } else {
            if abs(c.x - c.vanX) > 2.4 {
                c.direction = c.vanX > c.x ? 1 : -1
                c.x += c.direction * 34.0 * dt
                c.walkPhase += dt * 10.5
            } else {
                c.fade = max(0, c.fade - dt * 4.0)
                if c.fade <= 0.02 {
                    c.active = false
                    if cars.indices.contains(c.carIndex) && cars[c.carIndex].isDeliveryVan {
                        cars[c.carIndex].dwellTimer = min(cars[c.carIndex].dwellTimer, 0.45)
                        cars[c.carIndex].hazardTimer = min(cars[c.carIndex].hazardTimer, 0.45)
                    }
                }
            }
        }
        deliveryCourier = c
    }

    private func updateDog(_ p: inout TownPerson, dt: CGFloat, weather: WeatherType) {
        let rainy = weather.isRainy
        let snowy = weather.isSnowy
        let chatting = p.chatPartnerID != nil
        let greeting = p.dogGreetPartnerID != nil
        let offset: CGFloat = greeting ? 10.2 : (chatting ? 7.5 : (rainy ? 6.5 : (p.standing ? 9 : 12)))
        let target = p.x + p.direction * offset
        p.dogX += (target - p.dogX) * min(1, dt * (rainy ? 7 : 5))

        let ownerMoving = !p.standing
        if ownerMoving {
            p.dogPhase += dt * (rainy ? 15 : (snowy ? 11 : 9.5))
        }
        p.dogTail += dt * (greeting ? 20 : (chatting ? 17 : (snowy ? 13 : 8.5)))
        if greeting {
            p.dogHop += dt * 5.2
        } else if chatting {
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

    private func updateMysteryEvents(dt: CGFloat, settings: WeatherSettingsSnapshot) {
        let resolved = resolvedMode(settings.townTimeMode)

        // 1. 尾行者イベント（夕方・夜・深夜にときどき発生）
        if stalker.active {
            stalker.duration -= dt
            if let tid = stalker.targetID,
               let tIdx = people.firstIndex(where: { $0.id == tid }),
               !people[tIdx].isOffDuty, !people[tIdx].isRiding, !people[tIdx].isInShop,
               people[tIdx].chatPartnerID == nil, people[tIdx].stopIndex == nil,
               stalker.duration > 0 {
                stalker.fade = min(1, stalker.fade + dt * 2.5)
                let target = people[tIdx]

                if stalker.lookBackTimer > 0 {
                    // ターゲットが立ち止まって振り返る → 尾行者は慌てて反対を向いて知らんぷり！
                    stalker.lookBackTimer -= dt
                    people[tIdx].pauseTimer = max(people[tIdx].pauseTimer, 0.2)
                    people[tIdx].direction = stalker.x < target.x ? -1 : 1
                    stalker.direction = stalker.x < target.x ? -1 : 1
                    if stalker.lookBackTimer <= 0 {
                        people[tIdx].direction = stalker.targetSavedDir
                        stalker.lookBackCooldown = CGFloat.random(in: 5.5...9.5)
                    }
                } else {
                    // ターゲットの 26pt 後ろをそろ〜っと尾行
                    let desiredX = target.x - target.direction * 26.0
                    let dx = desiredX - stalker.x
                    if abs(dx) > 1.8 {
                        let moveDir: CGFloat = dx >= 0 ? 1 : -1
                        let speed = min(46, max(16, abs(dx) * 1.6))
                        stalker.x += moveDir * speed * dt
                        stalker.direction = target.direction
                        stalker.walkPhase += dt * (speed * 0.26)
                    } else {
                        stalker.direction = target.direction
                    }

                    // 画面中央付近にいるとき、たまにターゲットが「ん？」と振り返る
                    stalker.lookBackCooldown -= dt
                    if stalker.lookBackCooldown <= 0 && target.x > 80 && target.x < size.width - 80 && abs(dx) < 18 {
                        stalker.targetSavedDir = target.direction
                        stalker.lookBackTimer = CGFloat.random(in: 1.8...2.8)
                    }
                }
            } else {
                // 終了時はすっとフェードアウト
                stalker.fade -= dt * 2.0
                if stalker.fade <= 0 {
                    stalker.active = false
                    stalker.targetID = nil
                    stalker.cooldown = CGFloat.random(in: 28...55)
                }
            }
        } else if resolved == .evening || resolved == .night || resolved == .lateNight {
            stalker.cooldown -= dt
            if stalker.cooldown <= 0 {
                let candidates = people.filter { p in
                    p.groupSize == 1 && !p.isOffDuty && !p.isCouple && !p.hasDog && !p.isRiding && !p.isInShop
                        && p.chatPartnerID == nil && p.stopIndex == nil
                        && p.x > 60 && p.x < size.width - 60
                }
                if let target = candidates.randomElement() {
                    stalker.active = true
                    stalker.targetID = target.id
                    stalker.x = target.x - target.direction * 34.0
                    stalker.direction = target.direction
                    stalker.duration = CGFloat.random(in: 18...30)
                    stalker.lookBackCooldown = CGFloat.random(in: 3.5...6.5)
                    stalker.lookBackTimer = 0
                    stalker.fade = 0
                } else {
                    stalker.cooldown = 6.0
                }
            }
        }

        // 2. 怪盗 vs おまわりさん追いかけっこ（夜・深夜にときどき発生）
        if chase.active {
            chase.thiefX += chase.direction * chase.speed * dt
            // おまわりさんは少し波のあるスピードで必死に追いかける
            let copSpeed = chase.speed * (0.98 + sin(clock * 3.0) * 0.05)
            chase.copX += chase.direction * copSpeed * dt
            chase.runPhase += dt * 15.0

            let done = (chase.direction > 0 && chase.copX > size.width + 40)
                || (chase.direction < 0 && chase.copX < -40)
            if done {
                chase.active = false
                chase.cooldown = CGFloat.random(in: 35...70)
            }
        } else if resolved == .night || resolved == .lateNight {
            chase.cooldown -= dt
            if chase.cooldown <= 0 {
                chase.active = true
                chase.direction = Bool.random() ? 1 : -1
                chase.speed = CGFloat.random(in: 72...88)
                chase.thiefX = chase.direction > 0 ? -24 : size.width + 24
                chase.copX = chase.thiefX - chase.direction * 38.0
                chase.runPhase = 0
            }
        }
    }

    private func updateTouts(dt: CGFloat, settings: WeatherSettingsSnapshot) {
        guard currentTheme == .neon, !touts.isEmpty else { return }
        let resolved = resolvedMode(settings.townTimeMode)
        let activeHours = (resolved == .evening || resolved == .night || resolved == .lateNight)

        for i in 0..<touts.count {
            var t = touts[i]
            t.idlePhase += dt * 1.6
            t.cooldown = max(0, t.cooldown - dt)

            if activeHours {
                t.fade = min(1, t.fade + dt * 1.4)
            } else {
                t.fade = max(0, t.fade - dt * 1.4)
                t.state = .idle
                t.targetID = nil
                touts[i] = t
                continue
            }

            switch t.state {
            case .idle:
                // 持ち場できょろきょろ左右を見渡す
                t.direction = sin(t.idlePhase * 0.55) >= 0 ? 1 : -1
                if t.cooldown <= 0 && t.fade > 0.85 {
                    if let target = people.first(where: { p in
                        p.groupSize == 1 && !p.isOffDuty && !p.isCouple && !p.hasDog && !p.isRiding && !p.isInShop
                            && !p.isEnteringShop && !p.isExitingShop && p.chatPartnerID == nil
                            && p.stopIndex == nil && p.startledTimer <= 0 && p.phoneTimer <= 0
                            && p.fade > 0.9 && abs(p.x - t.x) < 22
                            && !touts.contains(where: { $0.targetID == p.id })
                    }) {
                        t.state = .pitching
                        t.targetID = target.id
                        t.stateTimer = CGFloat.random(in: 2.2...3.4)
                        t.direction = target.x >= t.x ? 1 : -1
                    }
                }

            case .pitching:
                t.stateTimer -= dt
                if let tid = t.targetID,
                   let pIdx = people.firstIndex(where: { $0.id == tid }),
                   !people[pIdx].isOffDuty, !people[pIdx].isInShop, !people[pIdx].isEnteringShop,
                   abs(people[pIdx].x - t.homeX) < 115 {
                    let target = people[pIdx]
                    let desiredX = target.x - target.direction * 7.8
                    let dx = desiredX - t.x
                    if abs(dx) > 1.2 {
                        let stepDir: CGFloat = dx >= 0 ? 1 : -1
                        let speed = min(44, max(18, abs(dx) * 3.0))
                        t.x += stepDir * speed * dt
                        t.walkPhase += dt * (speed * 0.28)
                    }
                    t.direction = target.x >= t.x ? 1 : -1

                    if t.stateTimer <= 0 {
                        // 約25%で交渉成立（近くの酒場へ案内）、約75%は早足でスルーされる！
                        let canGuide: Bool = {
                            guard let bIdx = t.shopBuildingIndex, buildings.indices.contains(bIdx),
                                  buildings[bIdx].hasShop, buildings[bIdx].shopKind == .izakaya else { return false }
                            return people.filter({ $0.shopBuildingIndex == bIdx }).count < 2
                        }()
                        if canGuide && CGFloat.random(in: 0...1) < 0.28 {
                            t.state = .guiding
                            t.stateTimer = 6.0
                        } else {
                            // スルーされて通行人がちょっと早足で去っていく
                            people[pIdx].startledTimer = CGFloat.random(in: 1.4...2.0)
                            t.state = .rejected
                            t.targetID = nil
                            t.stateTimer = CGFloat.random(in: 1.2...1.8)
                        }
                    }
                } else {
                    t.state = .rejected
                    t.targetID = nil
                    t.stateTimer = 1.0
                }

            case .guiding:
                t.stateTimer -= dt
                if let bIdx = t.shopBuildingIndex, buildings.indices.contains(bIdx),
                   let tid = t.targetID, let pIdx = people.firstIndex(where: { $0.id == tid }),
                   !people[pIdx].isOffDuty, !people[pIdx].isInShop, t.stateTimer > 0 {
                    let doorX = buildings[bIdx].x + buildings[bIdx].shopDoorOffset
                    let dx = doorX - t.x
                    if abs(dx) > 3.5 {
                        let moveDir: CGFloat = dx >= 0 ? 1 : -1
                        t.direction = moveDir
                        t.x += moveDir * 24 * dt
                        t.walkPhase += dt * 6.5
                        // 通行人も一緒にお店のドアへ向かう
                        let pdx = (doorX - moveDir * 6.0) - people[pIdx].x
                        if abs(pdx) > 1.5 {
                            people[pIdx].direction = pdx >= 0 ? 1 : -1
                            people[pIdx].x += people[pIdx].direction * 24 * dt
                            people[pIdx].walkPhase += dt * 6.5
                        }
                    } else {
                        // お店へご案内完了！
                        people[pIdx].shopBuildingIndex = bIdx
                        people[pIdx].isEnteringShop = true
                        people[pIdx].x = doorX
                        t.targetID = nil
                        t.state = .returning
                        t.cooldown = CGFloat.random(in: 10.0...16.0)
                    }
                } else {
                    t.targetID = nil
                    t.state = .returning
                    t.cooldown = CGFloat.random(in: 7.0...12.0)
                }

            case .rejected:
                // スルーされて一瞬立ち止まり、肩を落として持ち場へ戻る
                t.stateTimer -= dt
                if t.stateTimer <= 0 {
                    t.state = .returning
                    t.cooldown = CGFloat.random(in: 7.0...13.0)
                }

            case .returning:
                let dx = t.homeX - t.x
                if abs(dx) > 1.5 {
                    let moveDir: CGFloat = dx >= 0 ? 1 : -1
                    t.direction = moveDir
                    t.x += moveDir * 19 * dt
                    t.walkPhase += dt * 5.2
                } else {
                    t.x = t.homeX
                    t.state = .idle
                }
            }

            touts[i] = t
        }
    }

    // MARK: - Procedural Town Generation

    private func generateTown(width: CGFloat) {
        staticVersion += 1
        staticCache.removeAll()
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
        neonSigns.removeAll()
        touts.removeAll()
        distantLandmarks.removeAll()
        trafficLights.removeAll()
        ramenStalls.removeAll()
        vendingMachines.removeAll()
        benches.removeAll()
        trashSpots.removeAll()
        railCrossings.removeAll()
        utilityPoles.removeAll()
        curveMirrors.removeAll()
        wireBirds.removeAll()
        strayCats.removeAll()
        pigeons.removeAll()
        mailboxes.removeAll()
        roadwork = TownRoadworkEvent()
        deliveryCourier = TownDeliveryCourier()
        tram = TownTram(x: -120, direction: 1, speed: 52, length: 68, height: 18, active: false, cooldown: 5.0)
        let isNeon = (currentTheme == .neon)

        // 3rd far-distant horizon layer (gentle skyscrapers / slender radio towers with slow-blinking aviation beacons)
        var dx: CGFloat = 20
        var towerCounter = 0
        while dx < width - 20 {
            let isTower = (towerCounter % 4 == 1)
            let w: CGFloat = isTower ? CGFloat.random(in: 12...18) : CGFloat.random(in: 52...96)
            let h: CGFloat = isTower ? CGFloat.random(in: 102...128) : CGFloat.random(in: 72...112)
            let hasBeacon = isTower || h > 100
            distantLandmarks.append(DistantLandmark(
                x: dx, width: w, height: h,
                isTower: isTower,
                hasBeacon: hasBeacon,
                blinkPhase: CGFloat.random(in: 0...(2 * .pi))
            ))
            dx += w + CGFloat.random(in: 75...145)
            towerCounter += 1
        }

        // Background skyline layer (softer, slightly taller silhouettes)
        var x: CGFloat = -10
        while x < width + 20 {
            let w = CGFloat.random(in: isNeon ? 44...84 : 42...88)
            let h = CGFloat.random(in: isNeon ? 58...106 : 54...108)
            let style: RoofStyle = isNeon ? .flat : (Bool.random() ? .flat : (Bool.random() ? .slopedLeft : .slopedRight))
            let roofH: CGFloat = style == .flat ? 0 : CGFloat.random(in: 8...18)
            buildings.append(makeBuilding(
                x: x, width: w, height: h,
                roofStyle: style, roofHeight: roofH,
                shade: CGFloat.random(in: 0.14...0.20),
                depthLayer: 0
            ))
            x += w + CGFloat.random(in: isNeon ? 3...14 : 4...22)
        }

        // Foreground cozy houses, shops & apartments with gaps for trees and lamps
        x = CGFloat.random(in: 8...28)
        while x < width - 20 {
            let roll = CGFloat.random(in: 0...1)
            if !isNeon && roll < 0.22 {
                // Small park gap with tree & street lamp
                let treeX = x + CGFloat.random(in: 14...28)
                trees.append(TownTree(
                    x: treeX,
                    trunkHeight: CGFloat.random(in: 14...22),
                    crownRadius: CGFloat.random(in: 12...19)
                ))
                x += CGFloat.random(in: 46...68)
            } else {
                let w = CGFloat.random(in: isNeon ? 44...78 : 38...78)
                let h = CGFloat.random(in: isNeon ? 44...84 : 32...74)
                let styles: [RoofStyle] = [.gabled, .gabled, .flat, .slopedLeft, .slopedRight]
                let style: RoofStyle = isNeon ? .flat : (styles.randomElement() ?? .gabled)
                let roofH: CGFloat = style == .flat ? 0 : (style == .gabled ? CGFloat.random(in: 14...24) : CGFloat.random(in: 8...14))
                buildings.append(makeBuilding(
                    x: x, width: w, height: h,
                    roofStyle: style, roofHeight: roofH,
                    shade: CGFloat.random(in: 0.08...0.13),
                    depthLayer: 1
                ))
                x += w + CGFloat.random(in: isNeon ? 4...14 : 6...24)
            }
        }

        // 煙突(三角屋根の一部)・屋上物干し(平屋根の一部)・ベランダ物干し(中層階の一部) — ネオン街では非表示
        if !isNeon {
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
        }

        // 1階の小さなお店（複数スペース分の広い街なら各エリアにバランス良く配置）
        let screenUnits = max(1, Int(round(width / 1400.0)))
        let shopCandidates = buildings.indices.filter { idx in
            let b = buildings[idx]
            return b.depthLayer == 1 && b.width >= 48 && b.height >= 36 && b.x > 40 && (b.x + b.width) < (width - 40)
        }.shuffled()
        let baseShopOrder: [(ShopKind, CGFloat)] = isNeon
            ? [
                (.hotel, 0.90),        // ピンクネオンのホテル
                (.hotel, 0.78),        // パープルネオンのホテル
                (.convenience, 0.36),  // 24時間営業コンビニ
                (.izakaya, 0.62)       // 夜更けの酒場
            ]
            : [
                (.cafe, 0.02),         // レンガ赤オーニングのカフェ
                (.convenience, 0.36),  // 24時間営業コンビニ
                (.bookstore, 0.38),    // 深緑オーニングの本屋さん
                (.izakaya, 0.62),      // 紺色の暖簾＆赤ちょうちんの居酒屋
                (.laundromat, 0.56)    // 24時間営業の青いコインランドリー
            ]
        let shopOrder: [(ShopKind, CGFloat)] = Array(repeating: baseShopOrder, count: screenUnits).flatMap { $0 }
        var placedShopXs: [CGFloat] = []
        for idx in shopCandidates {
            guard placedShopXs.count < shopOrder.count else { break }
            let cx = buildings[idx].x + buildings[idx].width * 0.5
            if placedShopXs.contains(where: { abs($0 - cx) < 110 }) { continue }
            let (kind, hue) = shopOrder[placedShopXs.count]
            buildings[idx].hasShop = true
            buildings[idx].shopKind = kind
            buildings[idx].shopAwningHue = hue
            buildings[idx].shopDoorOffset = kind == .hotel ? buildings[idx].width * 0.5 : (buildings[idx].width - 10.5)
            buildings[idx].shopResidentGuests = (kind == .bookstore || kind == .laundromat || kind == .hotel) ? 1 : 2
            buildings[idx].shopCafePhase = CGFloat.random(in: 0...(2 * .pi))
            buildings[idx].shopResidentTimer = CGFloat.random(in: 18...34)
            placedShopXs.append(cx)
        }

        // いつもの街に4つの窓から家族の生活が見える2階建て住宅を配置（各スペースに1軒目安）
        if !isNeon {
            let unitW = width / CGFloat(screenUnits)
            for unit in 0..<screenUnits {
                let minX = CGFloat(unit) * unitW + 60
                let maxX = CGFloat(unit + 1) * unitW - 60
                let familyCandidates = buildings.indices.filter { idx in
                    let b = buildings[idx]
                    return b.depthLayer == 1 && !b.hasShop && !b.isFamilyHouse && b.width >= 56 && b.height >= 48
                        && b.x > minX && (b.x + b.width) < maxX
                }
                let chosenIdx = familyCandidates.first(where: { buildings[$0].roofStyle == .gabled })
                    ?? familyCandidates.max(by: { buildings[$0].width * buildings[$0].height < buildings[$1].width * buildings[$1].height })
                if let fIdx = chosenIdx {
                    buildings[fIdx].isFamilyHouse = true
                    buildings[fIdx].familyPhase = CGFloat.random(in: 0...(2 * .pi))
                    buildings[fIdx].familyDoorOffset = buildings[fIdx].width * 0.5
                    buildings[fIdx].hasClothesline = false
                }
            }

            // いつもの街に「ひとり暮らしアパート（4部屋）」を配置（各スペースに1軒目安、家族の家から離す）
            for unit in 0..<screenUnits {
                let minX = CGFloat(unit) * unitW + 55
                let maxX = CGFloat(unit + 1) * unitW - 55
                let aptCandidates = buildings.indices.filter { idx in
                    let b = buildings[idx]
                    guard b.depthLayer == 1 && !b.hasShop && !b.isFamilyHouse && !b.isApartmentHouse
                        && b.width >= 54 && b.height >= 50 && b.x > minX && (b.x + b.width) < maxX else { return false }
                    let cx = b.x + b.width * 0.5
                    return !buildings.contains(where: { $0.isFamilyHouse && abs(($0.x + $0.width * 0.5) - cx) < 160 })
                }
                let chosenApt = aptCandidates.first(where: { buildings[$0].roofStyle == .flat })
                    ?? aptCandidates.max(by: { buildings[$0].width * buildings[$0].height < buildings[$1].width * buildings[$1].height })
                if let aIdx = chosenApt {
                    buildings[aIdx].isApartmentHouse = true
                    buildings[aIdx].apartmentPhase = CGFloat.random(in: 0...(2 * .pi))
                    buildings[aIdx].hasClothesline = false
                }
            }
        } else {
            // ネオン街にガラス張り雑居ビル（2Fバー＋3Fカラオケ/ラウンジ）を配置（各スペースに1軒目安）
            let unitW = width / CGFloat(screenUnits)
            for unit in 0..<screenUnits {
                let minX = CGFloat(unit) * unitW + 55
                let maxX = CGFloat(unit + 1) * unitW - 55
                let loungeCandidates = buildings.indices.filter { idx in
                    let b = buildings[idx]
                    return b.depthLayer == 1 && !b.hasShop && !b.isNeonLoungeBuilding
                        && b.width >= 54 && b.height >= 54 && b.x > minX && (b.x + b.width) < maxX
                }
                if let lIdx = loungeCandidates.max(by: { buildings[$0].width * buildings[$0].height < buildings[$1].width * buildings[$1].height }) {
                    buildings[lIdx].isNeonLoungeBuilding = true
                    buildings[lIdx].loungePhase = CGFloat.random(in: 0...(2 * .pi))
                }
            }
        }

        // 静的キャッシュに焼く日本建築の微細ディテール（給水タンク・TVアンテナ・室外機・非常階段）
        for i in buildings.indices {
            let b = buildings[i]
            let isSpecialInterior = b.isFamilyHouse || b.isApartmentHouse || b.isNeonLoungeBuilding
            if b.roofStyle == .flat && !b.hasClothesline && b.width >= 44 && b.height >= 48 {
                if CGFloat.random(in: 0...1) < (b.depthLayer == 0 ? 0.34 : 0.28) {
                    buildings[i].hasWaterTank = true
                    buildings[i].waterTankOffset = b.width * CGFloat.random(in: 0.22...0.74)
                }
            }
            if b.depthLayer == 1 && !b.hasClothesline && !b.hasChimney && b.width >= 38 {
                if CGFloat.random(in: 0...1) < 0.36 {
                    buildings[i].hasAntenna = true
                    buildings[i].antennaOffset = b.roofStyle == .gabled
                        ? b.width * (Bool.random() ? 0.28 : 0.72)
                        : b.width * CGFloat.random(in: 0.20...0.80)
                }
            }
            if b.depthLayer == 1 && !isSpecialInterior && !b.hasShop && b.height >= 46 && b.width >= 44 {
                if CGFloat.random(in: 0...1) < 0.32 {
                    buildings[i].hasFireEscape = true
                    buildings[i].fireEscapeRight = Bool.random()
                }
            }
            if b.depthLayer == 1 && !isSpecialInterior && b.height >= 36 && b.width >= 42 {
                if CGFloat.random(in: 0...1) < 0.45 {
                    let onRight = buildings[i].hasFireEscape ? !buildings[i].fireEscapeRight : Bool.random()
                    buildings[i].acUnitsOnRight = onRight
                    var ys: [CGFloat] = []
                    var y: CGFloat = b.hasShop ? 21.0 : 12.0
                    while y < b.height - 10.0 && ys.count < 3 {
                        if CGFloat.random(in: 0...1) < 0.65 { ys.append(y) }
                        y += 14.5
                    }
                    buildings[i].acUnitYs = ys
                }
            }
        }

        // ネオン街の看板（文字なし・縦型ネオン看板 & ハート型ネオン）
        if isNeon {
            let neonHues: [CGFloat] = [0.90, 0.80, 0.52, 0.97, 0.74]
            for b in buildings where b.depthLayer == 1 {
                if b.hasShop && b.shopKind == .hotel {
                    // ホテル上部にハート型ネオン
                    neonSigns.append(TownNeonSign(
                        x: b.x + b.width * 0.5,
                        y: b.height - 13,
                        width: 12,
                        height: 11,
                        hue: b.shopAwningHue,
                        kind: .heart,
                        flickerSeed: CGFloat.random(in: 0...(2 * .pi))
                    ))
                    // ビル側面に縦型ネオン看板
                    let sideX = b.x + (Bool.random() ? 6.5 : b.width - 6.5)
                    neonSigns.append(TownNeonSign(
                        x: sideX,
                        y: max(30, b.height * 0.58),
                        width: 7.5,
                        height: min(24, b.height * 0.36),
                        hue: neonHues.randomElement() ?? 0.52,
                        kind: .verticalBar,
                        flickerSeed: CGFloat.random(in: 0...(2 * .pi))
                    ))
                } else if !b.isNeonLoungeBuilding && b.height >= 48 && CGFloat.random(in: 0...1) < 0.72 {
                    let isHeart = CGFloat.random(in: 0...1) < 0.28
                    if isHeart {
                        neonSigns.append(TownNeonSign(
                            x: b.x + b.width * CGFloat.random(in: 0.32...0.68),
                            y: b.height - CGFloat.random(in: 12...18),
                            width: 10,
                            height: 9.5,
                            hue: [0.90, 0.97, 0.82].randomElement() ?? 0.90,
                            kind: .heart,
                            flickerSeed: CGFloat.random(in: 0...(2 * .pi))
                        ))
                    } else {
                        let onLeft = Bool.random()
                        let signX = onLeft ? (b.x + 5.5) : (b.x + b.width - 5.5)
                        let signH = min(26, max(15, b.height * 0.38))
                        neonSigns.append(TownNeonSign(
                            x: signX,
                            y: max(28, b.height - signH * 0.5 - 6),
                            width: CGFloat.random(in: 6.5...9.0),
                            height: signH,
                            hue: neonHues.randomElement() ?? 0.52,
                            kind: .verticalBar,
                            flickerSeed: CGFloat.random(in: 0...(2 * .pi))
                        ))
                    }
                }
            }
        }

        // 路面電車の電停(各スペースに1〜2か所、木やカフェのドアと重ならない位置に調整) — いつもの街のみ
        if !isNeon && width > 520 {
            let stopCount = max(1, min(8, Int(round(width / 680.0))))
            let preferred: [CGFloat] = (0..<stopCount).map { idx in
                width * (CGFloat(idx) + 0.5) / CGFloat(stopCount)
            }
            for baseX in preferred {
                var sx = baseX
                for _ in 0..<4 {
                    var nudged = false
                    for tree in trees where abs(tree.x - sx) < 30 {
                        sx += (sx < width * 0.5 ? 34 : -34)
                        nudged = true
                    }
                    for b in buildings where (b.hasShop && abs((b.x + b.shopDoorOffset) - sx) < 34)
                        || ((b.isFamilyHouse || b.isApartmentHouse) && abs((b.x + b.width * 0.5) - sx) < (b.width * 0.5 + 24)) {
                        sx += (sx < width * 0.5 ? 42 : -42)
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
            for b in buildings where (b.hasShop && abs((b.x + b.shopDoorOffset) - clkX) < 28)
                || ((b.isFamilyHouse || b.isApartmentHouse || b.isNeonLoungeBuilding) && abs((b.x + b.width * 0.5) - clkX) < (b.width * 0.5 + 18)) { clkX += 34; nudged = true }
            if !nudged { break }
        }
        streetClockX = max(55, min(width - 55, clkX))

        // Street lamps spaced nicely along the sidewalk (avoid crowding stops/clock/trees/family house)
        var lx: CGFloat = CGFloat.random(in: 65...110)
        while lx < width - 55 {
            let crowded = stops.contains(where: { abs($0.x - lx) < 34 })
                || abs(streetClockX - lx) < 28
                || trees.contains(where: { abs($0.x - lx) < 18 })
                || buildings.contains(where: { ($0.isFamilyHouse || $0.isApartmentHouse || $0.isNeonLoungeBuilding) && abs(($0.x + $0.width * 0.5) - lx) < ($0.width * 0.5 + 10) })
            if !crowded {
                lamps.append(StreetLamp(x: lx, height: CGFloat.random(in: 32...38)))
            }
            lx += CGFloat.random(in: 160...235)
        }

        // 小さな信号機（各スペースに1基目安、電停・お店のドア・家族の家・街灯と重ならない位置に配置）
        let signalCount = max(1, min(6, screenUnits))
        let unitSpan = width / CGFloat(signalCount)
        for sIdx in 0..<signalCount {
            var tx = CGFloat(sIdx) * unitSpan + unitSpan * 0.62
            for _ in 0..<7 {
                var nudged = false
                for stop in stops where abs(stop.x - tx) < 42 { tx += 46; nudged = true }
                for b in buildings where (b.hasShop || b.isFamilyHouse || b.isApartmentHouse || b.isNeonLoungeBuilding) && abs((b.x + b.width * 0.5) - tx) < (b.width * 0.5 + 16) { tx += 40; nudged = true }
                for l in lamps where abs(l.x - tx) < 20 { tx += 24; nudged = true }
                if abs(streetClockX - tx) < 32 { tx += 36; nudged = true }
                if !nudged { break }
            }
            tx = max(70, min(width - 70, tx))
            let initPhase: TrafficLightPhase = (sIdx % 2 == 0) ? .green : .red
            trafficLights.append(TownTrafficLight(x: tx, phase: initPhase, timer: CGFloat.random(in: 4.0...9.0)))
        }

        // 深夜のラーメン屋台（ネオン街の各スペースに1台、お店・信号・時計・街灯と重ならない位置に配置）
        if isNeon {
            let stallCount = max(1, min(4, screenUnits))
            let stallSpan = width / CGFloat(stallCount)
            for idx in 0..<stallCount {
                var rx = CGFloat(idx) * stallSpan + stallSpan * 0.36
                for _ in 0..<8 {
                    var nudged = false
                    for b in buildings where b.hasShop && abs((b.x + b.shopDoorOffset) - rx) < 36 { rx += 40; nudged = true }
                    for sig in trafficLights where abs(sig.x - rx) < 34 { rx += 38; nudged = true }
                    for l in lamps where abs(l.x - rx) < 24 { rx += 28; nudged = true }
                    if abs(streetClockX - rx) < 34 { rx += 38; nudged = true }
                    if !nudged { break }
                }
                rx = max(70, min(width - 70, rx))
                ramenStalls.append(TownRamenStall(x: rx, guestCount: Int.random(in: 1...2)))
            }
        }

        // 街角の光る自動販売機（各スペースに1〜2台、ドア・電停・信号・屋台・街灯と重ならない位置に配置）
        let vmCount = max(1, min(6, screenUnits + (width > 900 ? 1 : 0)))
        let vmSpan = width / CGFloat(vmCount)
        let vmHues: [CGFloat] = [0.58, 0.02, 0.36] // 青系・赤系・緑系自販機
        for idx in 0..<vmCount {
            var vx = CGFloat(idx) * vmSpan + vmSpan * 0.24
            for _ in 0..<9 {
                var nudged = false
                for b in buildings where (b.hasShop || b.isFamilyHouse || b.isApartmentHouse || b.isNeonLoungeBuilding)
                    && abs((b.x + b.width * 0.5) - vx) < b.width * 0.5 + 12 { vx += 30; nudged = true }
                for stop in stops where abs(stop.x - vx) < 34 { vx += 36; nudged = true }
                for sig in trafficLights where abs(sig.x - vx) < 24 { vx += 28; nudged = true }
                for l in lamps where abs(l.x - vx) < 18 { vx += 22; nudged = true }
                for t in trees where abs(t.x - vx) < 18 { vx += 22; nudged = true }
                for st in ramenStalls where abs(st.x - vx) < 30 { vx += 34; nudged = true }
                if abs(streetClockX - vx) < 26 { vx += 30; nudged = true }
                if !nudged { break }
            }
            vx = max(58, min(width - 58, vx))
            vendingMachines.append(TownVendingMachine(x: vx, accentHue: vmHues[idx % vmHues.count]))
        }

        // 街角の木製ベンチ（各スペースに1台）
        let benchCount = max(1, min(4, screenUnits))
        let benchSpan = width / CGFloat(benchCount)
        for idx in 0..<benchCount {
            var bx = CGFloat(idx) * benchSpan + benchSpan * 0.78
            for _ in 0..<9 {
                var nudged = false
                for b in buildings where (b.hasShop || b.isFamilyHouse || b.isApartmentHouse || b.isNeonLoungeBuilding)
                    && abs((b.x + b.width * 0.5) - bx) < b.width * 0.5 + 14 { bx -= 32; nudged = true }
                for stop in stops where abs(stop.x - bx) < 36 { bx -= 38; nudged = true }
                for sig in trafficLights where abs(sig.x - bx) < 28 { bx -= 30; nudged = true }
                for l in lamps where abs(l.x - bx) < 20 { bx -= 24; nudged = true }
                for st in ramenStalls where abs(st.x - bx) < 34 { bx -= 38; nudged = true }
                for vm in vendingMachines where abs(vm.x - bx) < 24 { bx -= 28; nudged = true }
                if abs(streetClockX - bx) < 28 { bx -= 32; nudged = true }
                if !nudged { break }
            }
            bx = max(62, min(width - 62, bx))
            benches.append(TownBench(x: bx))
        }

        // 朝のゴミ出しスポット（いつもの街の各スペースに1か所、青いカラスよけネット＋ゴミ袋）
        if !isNeon {
            let trashCount = max(1, min(4, screenUnits))
            let trashSpan = width / CGFloat(trashCount)
            for idx in 0..<trashCount {
                var tx = CGFloat(idx) * trashSpan + trashSpan * 0.14
                for _ in 0..<6 {
                    var nudged = false
                    for b in buildings where (b.hasShop || b.isFamilyHouse || b.isApartmentHouse) && abs((b.x + b.width * 0.5) - tx) < b.width * 0.5 + 12 { tx += 28; nudged = true }
                    for stop in stops where abs(stop.x - tx) < 30 { tx += 34; nudged = true }
                    for vm in vendingMachines where abs(vm.x - tx) < 22 { tx += 26; nudged = true }
                    for bn in benches where abs(bn.x - tx) < 24 { tx += 28; nudged = true }
                    if !nudged { break }
                }
                tx = max(55, min(width - 55, tx))
                trashSpots.append(TownTrashSpot(x: tx))
            }
        }

        // 路面電車の踏切（いつもの街の各スペースに1か所目安、電停・信号・お店・住宅・街灯と離して配置）
        if !isNeon && width > 560 {
            let crossingCount = max(1, min(3, screenUnits))
            let crossingSpan = width / CGFloat(crossingCount)
            for idx in 0..<crossingCount {
                var cx = CGFloat(idx) * crossingSpan + crossingSpan * 0.30
                for _ in 0..<10 {
                    var nudged = false
                    for stop in stops where abs(stop.x - cx) < 76 { cx += 52; nudged = true }
                    for sig in trafficLights where abs(sig.x - cx) < 72 { cx += 48; nudged = true }
                    for b in buildings where (b.hasShop || b.isFamilyHouse || b.isApartmentHouse) && abs((b.x + b.width * 0.5) - cx) < (b.width * 0.5 + 22) { cx += 44; nudged = true }
                    for l in lamps where abs(l.x - cx) < 22 { cx += 26; nudged = true }
                    for t in trees where abs(t.x - cx) < 24 { cx += 28; nudged = true }
                    for vm in vendingMachines where abs(vm.x - cx) < 26 { cx += 30; nudged = true }
                    for bn in benches where abs(bn.x - cx) < 28 { cx += 32; nudged = true }
                    for tr in trashSpots where abs(tr.x - cx) < 24 { cx += 28; nudged = true }
                    if abs(streetClockX - cx) < 36 { cx += 40; nudged = true }
                    if !nudged { break }
                }
                cx = max(90, min(width - 90, cx))
                let tooClose = stops.contains(where: { abs($0.x - cx) < 42 })
                    || trafficLights.contains(where: { abs($0.x - cx) < 40 })
                    || railCrossings.contains(where: { abs($0.x - cx) < 220 })
                if !tooClose {
                    railCrossings.append(TownRailCrossing(x: cx))
                }
            }
        }

        // 日本の街らしい電柱＆ゆるく垂れる電線（控えめな高さ、主要プロップの邪魔にならない位置）
        let poleStep: CGFloat = isNeon ? 380 : 250
        var px: CGFloat = CGFloat.random(in: 85...135)
        while px < width - 70 {
            var candidate = px
            for _ in 0..<5 {
                var nudged = false
                for b in buildings where (b.isFamilyHouse || b.isApartmentHouse || b.isNeonLoungeBuilding)
                    && abs((b.x + b.width * 0.5) - candidate) < (b.width * 0.5 + 10) { candidate += 32; nudged = true }
                for stop in stops where abs(stop.x - candidate) < 28 { candidate += 32; nudged = true }
                for sig in trafficLights where abs(sig.x - candidate) < 22 { candidate += 26; nudged = true }
                for cr in railCrossings where abs(cr.x - candidate) < 26 { candidate += 30; nudged = true }
                if abs(streetClockX - candidate) < 26 { candidate += 30; nudged = true }
                if !nudged { break }
            }
            if candidate < width - 55 {
                let nearStreetLamp = lamps.contains(where: { abs($0.x - candidate) < 42 })
                utilityPoles.append(TownUtilityPole(
                    x: candidate,
                    height: CGFloat.random(in: 50...58),
                    hasTransformer: (utilityPoles.count % 2 == 0),
                    hasSecurityLamp: !nearStreetLamp && (utilityPoles.count % 2 == 1),
                    lampSide: (utilityPoles.count % 4 == 1) ? 1 : -1
                ))
            }
            px = candidate + CGFloat.random(in: (poleStep * 0.85)...(poleStep * 1.15))
        }

        // 街角のオレンジ枠カーブミラー（各スペースに1〜2基目安、静的キャッシュ描画）
        let mirrorCount = max(1, min(3, screenUnits + (width > 950 ? 1 : 0)))
        let mirrorSpan = width / CGFloat(mirrorCount)
        for idx in 0..<mirrorCount {
            var mx = CGFloat(idx) * mirrorSpan + mirrorSpan * 0.68
            for _ in 0..<8 {
                var nudged = false
                for b in buildings where (b.hasShop || b.isFamilyHouse || b.isApartmentHouse || b.isNeonLoungeBuilding)
                    && abs((b.x + b.width * 0.5) - mx) < b.width * 0.5 + 12 { mx += 26; nudged = true }
                for stop in stops where abs(stop.x - mx) < 30 { mx += 32; nudged = true }
                for sig in trafficLights where abs(sig.x - mx) < 28 { mx += 30; nudged = true }
                for cr in railCrossings where abs(cr.x - mx) < 30 { mx += 34; nudged = true }
                for vm in vendingMachines where abs(vm.x - mx) < 22 { mx += 26; nudged = true }
                for bn in benches where abs(bn.x - mx) < 24 { mx += 28; nudged = true }
                for l in lamps where abs(l.x - mx) < 18 { mx += 22; nudged = true }
                if abs(streetClockX - mx) < 26 { mx += 30; nudged = true }
                if !nudged { break }
            }
            mx = max(55, min(width - 55, mx))
            curveMirrors.append(TownCurveMirror(x: mx, facing: idx % 2 == 0 ? 1 : -1))
        }

        // 電線に止まるスズメ＆カラス（各スパンに1〜2羽）
        if utilityPoles.count >= 2 {
            let spanCount = utilityPoles.count - 1
            let birdCount = min(10, max(3, spanCount + (isNeon ? 0 : 2)))
            for idx in 0..<birdCount {
                let span = idx % spanCount
                let t = CGFloat.random(in: 0.18...0.82)
                let pt = wirePoint(spanIndex: span, t: t, wireIndex: 0)
                wireBirds.append(TownWireBird(
                    spanIndex: span,
                    wireT: t,
                    isCrow: (idx % 3 == 0),
                    facing: Bool.random() ? 1 : -1,
                    isFlying: false,
                    x: pt.x,
                    y: pt.y,
                    stateTimer: CGFloat.random(in: 8...24)
                ))
            }
        }

        // 赤い郵便ポスト（いつもの街の各スペースに1基目安、干渉回避）
        if !isNeon {
            let postCount = max(1, min(3, screenUnits))
            let postSpan = width / CGFloat(postCount)
            for idx in 0..<postCount {
                var mx = CGFloat(idx) * postSpan + postSpan * 0.45
                for _ in 0..<8 {
                    var nudged = false
                    for b in buildings where (b.hasShop || b.isFamilyHouse || b.isApartmentHouse)
                        && abs((b.x + b.width * 0.5) - mx) < b.width * 0.5 + 12 { mx += 28; nudged = true }
                    for stop in stops where abs(stop.x - mx) < 30 { mx += 32; nudged = true }
                    for sig in trafficLights where abs(sig.x - mx) < 26 { mx += 28; nudged = true }
                    for cr in railCrossings where abs(cr.x - mx) < 32 { mx += 34; nudged = true }
                    for vm in vendingMachines where abs(vm.x - mx) < 22 { mx += 26; nudged = true }
                    for bn in benches where abs(bn.x - mx) < 24 { mx += 28; nudged = true }
                    for l in lamps where abs(l.x - mx) < 16 { mx += 20; nudged = true }
                    if abs(streetClockX - mx) < 26 { mx += 28; nudged = true }
                    if !nudged { break }
                }
                mx = max(55, min(width - 55, mx))
                mailboxes.append(TownMailbox(x: mx))
            }
        }

        // 街角の野良猫（いつもの街に2〜3匹、ネオン街に1〜2匹）
        let catCount = isNeon ? max(1, min(2, screenUnits)) : max(2, min(4, screenUnits + 1))
        for idx in 0..<catCount {
            let cx = width * (CGFloat(idx) + 0.5) / CGFloat(catCount) + CGFloat.random(in: -80...80)
            strayCats.append(TownStrayCat(
                x: max(45, min(width - 45, cx)),
                direction: Bool.random() ? 1 : -1,
                coat: idx % 3,
                state: idx == 0 ? .walking : .napping,
                stateTimer: CGFloat.random(in: 7...16)
            ))
        }

        // 歩道のハト（いつもの街の朝〜昼に3〜6羽）
        if !isNeon {
            let pigeonCount = max(3, min(7, screenUnits * 2 + 1))
            for idx in 0..<pigeonCount {
                let clusterCenter = width * (CGFloat(idx / 2) + 0.35) / CGFloat(max(1, (pigeonCount + 1) / 2))
                pigeons.append(TownPigeon(
                    x: max(50, min(width - 50, clusterCenter + CGFloat.random(in: -22...22))),
                    direction: Bool.random() ? 1 : -1
                ))
            }
        }

        // 雨の日の水たまり候補（ネオン街ではピンク・シアン・紫のネオン反射が付く）
        let puddleCount = max(2, min(16, (isNeon ? 3 : 2) * screenUnits + 1))
        let puddleNeonHues: [CGFloat] = [0.90, 0.52, 0.78, 0.96]
        for idx in 0..<puddleCount {
            let base = width * (CGFloat(idx) + 0.5) / CGFloat(puddleCount)
            let px = max(60, min(width - 60, base + CGFloat.random(in: -70...70)))
            let nearLight = lamps.contains(where: { abs($0.x - px) < 55 })
                || buildings.contains(where: { $0.hasShop && abs(($0.x + $0.width * 0.5) - px) < 55 })
            puddles.append(TownPuddle(
                x: px,
                width: CGFloat.random(in: 28...44),
                hasWarmReflection: isNeon ? false : nearLight,
                neonHue: isNeon ? puddleNeonHues[idx % puddleNeonHues.count] : nil
            ))
        }

        // Mini pedestrians (複数スペースでも1画面あたりの密度が保たれるようにスケール)
        let personCount = max(7, min(48, Int(width / 135)))
        let dogOwnerIndices: Set<Int> = isNeon ? [] : Set((0..<personCount).shuffled().prefix(max(1, min(6, screenUnits * 2))))
        let coupleTargetCount = isNeon ? min(8, max(2, personCount / 4)) : max(1, min(3, screenUnits))
        let coupleIndices = Set((0..<personCount).filter { !dogOwnerIndices.contains($0) }.prefix(coupleTargetCount))
        let remaining = (0..<personCount).filter { !dogOwnerIndices.contains($0) && !coupleIndices.contains($0) }
        let groupIndices = Set(remaining.prefix(max(1, min(3, screenUnits))))
        let flirterIndex = isNeon ? remaining.first(where: { !groupIndices.contains($0) }) : nil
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
            } else if coupleIndices.contains(idx) {
                person.isCouple = true
                person.baseSpeed = CGFloat.random(in: 17...23)
            } else if groupIndices.contains(idx) {
                person.groupSize = Int.random(in: 3...4)
                person.baseSpeed = CGFloat.random(in: 17...22)
            } else if idx == flirterIndex {
                person.canFlirt = true
            } else {
                // リアルな日常属性を割り当て（会社員・学生・キャリーケース・ベビーカー親子・お年寄り・普段着）
                let archRoll = CGFloat.random(in: 0...1)
                if archRoll < 0.26 {
                    person.archetype = .salaryman
                } else if archRoll < 0.46 {
                    person.archetype = .student
                } else if archRoll < 0.57 {
                    person.archetype = .traveler
                } else if !isNeon && archRoll < 0.65 {
                    person.archetype = .parentStroller
                    person.baseSpeed = CGFloat.random(in: 15...20)
                } else if !isNeon && archRoll < 0.73 {
                    person.archetype = .elderly
                    person.baseSpeed = CGFloat.random(in: 14...18)
                } else {
                    person.archetype = .casual
                }
                if CGFloat.random(in: 0...1) < 0.16 {
                    // 一部の人は傘を持っておらず、雨が降ると最寄りの屋根へ雨宿りに駆け込む
                    person.hasOwnUmbrella = false
                }
            }
            people.append(person)
        }

        // ネオン街のキャッチ（各酒場の近くや繁華街の歩道に配置）
        if isNeon {
            let izakayaIndices = buildings.indices.filter { buildings[$0].hasShop && buildings[$0].shopKind == .izakaya }
            for bIdx in izakayaIndices {
                let tx = max(55, min(width - 55, buildings[bIdx].x + buildings[bIdx].shopDoorOffset - 18))
                touts.append(TownTout(homeX: tx, shopBuildingIndex: bIdx, x: tx, cooldown: CGFloat.random(in: 4...9)))
            }
            if touts.count < screenUnits && width > 780 {
                let altX = (touts.first?.homeX ?? width * 0.5) > width * 0.5 ? width * 0.28 : width * 0.72
                touts.append(TownTout(homeX: altX, shopBuildingIndex: izakayaIndices.first, x: altX, cooldown: 9.0))
            }
        }

        // Miniature cars along the bottom road (ネオン街は行灯タクシー＋深夜の巡回パトカー1台、等間隔配置で渋滞しにくく)
        let carCount = isNeon ? max(3, min(8, Int(width / 460))) : max(2, min(7, Int(width / 520)))
        let carHues: [CGFloat] = [0.02, 0.58, 0.12, 0.35, 0.78]
        for idx in 0..<carCount {
            let dir: CGFloat = idx % 2 == 0 ? 1 : -1
            let isPatrol = isNeon && (idx == carCount - 1)
            let isTaxi = isNeon && !isPatrol
            let spd = CGFloat.random(in: isPatrol ? 54...66 : (isTaxi ? 56...78 : 60...86))
            let spacedX = (CGFloat(idx) + 0.5) * (width / CGFloat(max(1, carCount)))
            cars.append(TownCar(
                x: spacedX,
                direction: dir,
                speed: spd,
                currentSpeed: spd,
                length: CGFloat.random(in: 24...30),
                height: CGFloat.random(in: 9.5...11.5),
                colorHue: isTaxi ? (idx % 2 == 0 ? 0.13 : 0.62) : carHues[idx % carHues.count],
                isTaxi: isTaxi,
                isPatrolCar: isPatrol
            ))
        }

        // 生活車両：いつもの街には朝のゴミ収集車1台、両方の街にハザード停車する宅配・納品バン1台を追加
        if !isNeon {
            cars.append(TownCar(
                x: -70,
                direction: 1,
                speed: 44,
                currentSpeed: 44,
                length: 33,
                height: 14.5,
                colorHue: 0.56,
                isGarbageTruck: true,
                isOffDuty: true
            ))
        }
        cars.append(TownCar(
            x: width * 0.25,
            direction: isNeon ? -1 : 1,
            speed: 54,
            currentSpeed: 54,
            length: 29,
            height: 13.0,
            colorHue: 0.0,
            isDeliveryVan: true,
            deliveryCooldown: CGFloat.random(in: 6...14),
            isOffDuty: false
        ))
        // レア救急車（白＋赤帯・点滅灯、接近すると周囲の車が減速停車して道を譲る）
        cars.append(TownCar(
            x: -90,
            direction: 1,
            speed: 90,
            currentSpeed: 90,
            length: 32,
            height: 14.0,
            colorHue: 0.0,
            isAmbulance: true,
            ambulanceCooldown: CGFloat.random(in: 35...70),
            isOffDuty: true
        ))

        // Cyclists & food delivery riders (フードデリバリー配達員はいつもの街・ネオン街どちらも走る！)
        let cyclistCount = isNeon ? max(1, min(3, screenUnits)) : max(2, min(5, screenUnits + 1))
        let bikeHues: [CGFloat] = [0.56, 0.04, 0.38, 0.11]
        let coatHues: [CGFloat] = [0.13, 0.55, 0.04] // マスタード黄・淡ブルー・赤系レインコート
        for idx in 0..<cyclistCount {
            let dir: CGFloat = idx % 2 == 0 ? 1 : -1
            let isDelivery = isNeon ? true : (idx == 0 || idx == 2)
            cyclists.append(TownCyclist(
                x: idx == 0 ? CGFloat.random(in: width * 0.15 ... width * 0.85) : (dir > 0 ? -36 : width + 36),
                direction: dir,
                baseSpeed: CGFloat.random(in: isDelivery ? 48...60 : 42...56),
                pedalPhase: CGFloat.random(in: 0...(2 * .pi)),
                wheelAngle: 0,
                frameHue: isDelivery ? 0.35 : bikeHues[idx % bikeHues.count],
                raincoatHue: coatHues[idx % coatHues.count],
                isDelivery: isDelivery,
                active: idx == 0,
                cooldown: idx == 0 ? 0 : CGFloat.random(in: 5.0...14.0)
            ))
        }

        // 赤い郵便配達カブ（いつもの街の朝〜昼に集配して回る）
        if !isNeon {
            cyclists.append(TownCyclist(
                x: -36,
                direction: 1,
                baseSpeed: 62,
                pedalPhase: 0,
                wheelAngle: 0,
                frameHue: 0.0,
                raincoatHue: 0.0,
                isDelivery: false,
                isPostalScooter: true,
                active: false,
                cooldown: CGFloat.random(in: 4.0...10.0)
            ))
        }
    }

    func buildingRoofY(_ b: TownBuilding, at x: CGFloat) -> CGFloat {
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

    struct TownLighting {
        let buildingTintR: CGFloat
        let buildingTintG: CGFloat
        let buildingTintB: CGFloat
        let windowLightAlpha: CGFloat
        let litWindowFraction: CGFloat   // 深夜は夜ふかしの数部屋だけ点灯
        let lampGlowAlpha: CGFloat
        let headlightAlpha: CGFloat
    }

    /// 24時間の連続キーフレーム補間で街の明るさ・灯りを滑らかに算出
    func sampleLighting(hour rawHour: CGFloat, weather: WeatherType) -> TownLighting {
        let h = rawHour.truncatingRemainder(dividingBy: 24.0)
        let hour = h < 0 ? h + 24.0 : h

        // (hour, r, g, b, windowAlpha, litFraction, lampGlow, headlight)
        // 夜は暗闇に潰れない視認性を確保しつつ、朝〜真昼はさらに爽やかに持ち上げて昼夜差をはっきり出す
        let keys: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.0,  0.13, 0.16, 0.25, 0.84, 0.24, 0.96, 1.00), // 深夜
            (4.8,  0.15, 0.18, 0.28, 0.72, 0.30, 0.92, 0.95), // 夜明け前
            (6.5,  0.34, 0.34, 0.42, 0.28, 0.55, 0.22, 0.25), // 朝焼け
            (8.5,  0.40, 0.46, 0.55, 0.14, 0.85, 0.00, 0.02), // 朝
            (12.5, 0.44, 0.50, 0.59, 0.10, 1.00, 0.00, 0.00), // 真昼
            (15.5, 0.39, 0.42, 0.50, 0.20, 0.90, 0.08, 0.10), // 午後
            (17.4, 0.30, 0.24, 0.35, 0.72, 0.88, 0.75, 0.75), // 夕焼け
            (19.2, 0.18, 0.21, 0.31, 0.92, 1.00, 0.98, 1.00), // 宵の口
            (21.5, 0.16, 0.19, 0.29, 0.95, 1.00, 1.00, 1.00), // 夜
            (23.5, 0.13, 0.16, 0.25, 0.84, 0.24, 0.96, 1.00), // 深夜入り
            (24.0, 0.13, 0.16, 0.25, 0.84, 0.24, 0.96, 1.00)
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
        // 夜〜深夜でも最低 0.48 の繊細な月明かりリムを残して視認性を確保
        if hour < 5.5 || hour > 19.2 { return 0.48 }
        if hour < 7.5 { return 0.48 + 0.52 * ((hour - 5.5) / 2.0) }
        if hour <= 16.0 { return 1.0 }
        return max(0.48, 1.0 - 0.52 * ((hour - 16.0) / 3.2))
    }

    func sampleSkyRGBA(hour rawHour: CGFloat, weather: WeatherType) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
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
}
