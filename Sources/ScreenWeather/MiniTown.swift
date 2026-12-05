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
}

enum CatCoat {
    case black
    case white
    case ginger
}

struct TownCat {
    let buildingIndex: Int
    var x: CGFloat
    var direction: CGFloat        // +1 right, -1 left
    var coat: CatCoat
    var walkPhase: CGFloat
    var tailPhase: CGFloat
    var isSitting: Bool
    var stateTimer: CGFloat
    var shelteredAmount: CGFloat = 0
    var heartPhase: CGFloat = 0
    var hopPhase: CGFloat = 0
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
}

struct TownTram {
    var x: CGFloat
    var direction: CGFloat
    var speed: CGFloat
    var length: CGFloat
    var height: CGFloat
    var active: Bool
    var cooldown: CGFloat
}

final class MiniTownEngine {
    private(set) var size: CGSize = .zero
    private(set) var buildings: [TownBuilding] = []
    private(set) var lamps: [StreetLamp] = []
    private(set) var trees: [TownTree] = []
    private(set) var people: [TownPerson] = []
    private(set) var cats: [TownCat] = []
    private(set) var snowmen: [TownSnowman] = []
    private(set) var cars: [TownCar] = []
    private(set) var tram = TownTram(x: -120, direction: 1, speed: 52, length: 68, height: 18, active: false, cooldown: 5.0)

    private var windowToggleTimer: CGFloat = 0
    private var snowmanSpawnCooldown: CGFloat = 4.0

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
                }
            }
        }

        // 3. Update walking pedestrians
        let wantsUmbrella = settings.weather.isRainy
        let weatherSpeedMult: CGFloat = {
            switch settings.weather {
            case .off, .sakura, .autumn, .fireflies, .meteor: return 0.85
            case .rain: return 1.15
            case .thunderstorm: return 1.45
            case .snow: return 0.92
            case .blizzard: return 1.1
            }
        }()

        for i in 0..<people.count {
            var p = people[i]

            // Check if the user is holding the mouse umbrella right over this person!
            let underMouseUmbrella = settings.umbrellaEnabled
                && umbrella.isActive
                && abs(p.x - umbrella.position.x) < (umbrella.radius * 0.95)
                && umbrella.position.y > 10
                && umbrella.position.y < 200

            if underMouseUmbrella {
                p.shelteredAmount = min(1.0, p.shelteredAmount + dt * 4.5)
                p.heartPhase += dt * 3.8
                // Gently walk closer to the center under the user's umbrella
                let diffX = umbrella.position.x - p.x
                if abs(diffX) > 10 {
                    p.direction = diffX >= 0 ? 1 : -1
                    p.x += p.direction * 22 * dt
                    p.walkPhase += dt * 7.0
                }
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

            if underMouseUmbrella {
                // Pause happily under the user's umbrella
                p.pauseTimer = 0.25
                p.buildingSnowmanID = nil
                p.isShoveling = false
            } else if p.isShoveling {
                let targetX = p.x + p.direction * 9
                let snowHere = groundSnowHeight(targetX)
                p.shovelDuration -= dt
                if snowHere < 4.0 || p.shovelDuration <= 0 || settings.weather.isRainy {
                    p.isShoveling = false
                } else {
                    // Cycle 0 ... 2*pi: scoop at bottom, toss snow upward around pi
                    let prevPhase = p.shovelPhase
                    p.shovelPhase += dt * 5.2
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
                let activeShovelers = people.filter { $0.isShoveling }.count
                let snowAhead = groundSnowHeight(p.x + p.direction * 9)
                if !settings.weather.isRainy && snowAhead >= 9.5 && activeShovelers < 3 && CGFloat.random(in: 0...1) < dt * 0.65 {
                    p.isShoveling = true
                    p.shovelPhase = 0
                    p.shovelDuration = CGFloat.random(in: 4.5...9.0)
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

                if p.buildingSnowmanID == nil && !p.isShoveling {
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

            // Wrap around screen edges smoothly
            if p.x > size.width + 24 {
                p.x = -24
            } else if p.x < -24 {
                p.x = size.width + 24
            }

            people[i] = p
        }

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

        // 3.8. Update rooftop cats
        for i in 0..<cats.count {
            var cat = cats[i]
            guard buildings.indices.contains(cat.buildingIndex) else { continue }
            let b = buildings[cat.buildingIndex]
            let catY = buildingRoofY(b, at: cat.x)

            // Check if the user is sheltering the cat with the mouse umbrella!
            let underUmbrella = settings.umbrellaEnabled
                && umbrella.isActive
                && abs(cat.x - umbrella.position.x) < (umbrella.radius * 0.9)
                && umbrella.position.y > catY - 10
                && umbrella.position.y < catY + 140

            if underUmbrella {
                cat.shelteredAmount = min(1.0, cat.shelteredAmount + dt * 4.5)
                cat.heartPhase += dt * 4.0
                cat.hopPhase += dt * 7.5
                cat.isSitting = true
                cat.tailPhase += dt * 5.2
            } else {
                cat.shelteredAmount = max(0.0, cat.shelteredAmount - dt * 2.5)
                cat.tailPhase += dt * (cat.isSitting ? 2.4 : 3.6)

                if settings.weather.isRainy {
                    // Curl up near the roof edge to shelter from rain
                    cat.isSitting = true
                } else {
                    cat.stateTimer -= dt
                    if cat.stateTimer <= 0 {
                        cat.isSitting.toggle()
                        cat.stateTimer = cat.isSitting ? CGFloat.random(in: 3.0...7.5) : CGFloat.random(in: 2.5...6.0)
                        if !cat.isSitting && Bool.random() {
                            cat.direction *= -1
                        }
                    }

                    if !cat.isSitting {
                        let catSpeed: CGFloat = 13.0
                        cat.x += cat.direction * catSpeed * dt
                        cat.walkPhase += dt * 7.5
                        let minX = b.x + 8
                        let maxX = b.x + b.width - 8
                        if cat.x <= minX {
                            cat.x = minX
                            cat.direction = 1
                        } else if cat.x >= maxX {
                            cat.x = maxX
                            cat.direction = -1
                        }
                    }
                }
            }

            cats[i] = cat
        }

        // 4. Update cars
        for i in 0..<cars.count {
            cars[i].x += cars[i].direction * cars[i].speed * dt
            if cars[i].direction > 0 && cars[i].x > size.width + 90 {
                cars[i].x = -90
            } else if cars[i].direction < 0 && cars[i].x < -90 {
                cars[i].x = size.width + 90
            }
        }

        // 5. Update occasional streetcar / tram
        if tram.active {
            tram.x += tram.direction * tram.speed * dt
            if (tram.direction > 0 && tram.x > size.width + tram.length + 40)
                || (tram.direction < 0 && tram.x < -tram.length - 40) {
                tram.active = false
                tram.cooldown = CGFloat.random(in: 12...24)
            }
        } else {
            tram.cooldown -= dt
            if tram.cooldown <= 0 {
                tram.active = true
                tram.direction = Bool.random() ? 1 : -1
                tram.x = tram.direction > 0 ? -tram.length - 20 : size.width + tram.length + 20
                tram.speed = CGFloat.random(in: 48...64)
            }
        }
    }

    // MARK: - Procedural Town Generation

    private func generateTown(width: CGFloat) {
        buildings.removeAll()
        lamps.removeAll()
        trees.removeAll()
        people.removeAll()
        cats.removeAll()
        snowmen.removeAll()
        cars.removeAll()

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

        // Street lamps spaced nicely along the sidewalk
        var lx: CGFloat = CGFloat.random(in: 60...110)
        while lx < width - 50 {
            lamps.append(StreetLamp(x: lx, height: CGFloat.random(in: 32...38)))
            lx += CGFloat.random(in: 155...230)
        }

        // Mini pedestrians
        let personCount = max(5, min(14, Int(width / 165)))
        let umbrellaHues: [CGFloat] = [0.02, 0.09, 0.14, 0.56, 0.62, 0.88, 0.96]
        for _ in 0..<personCount {
            people.append(TownPerson(
                x: CGFloat.random(in: 0...width),
                direction: Bool.random() ? 1 : -1,
                baseSpeed: CGFloat.random(in: 18...32),
                walkPhase: CGFloat.random(in: 0...(2 * .pi)),
                height: CGFloat.random(in: 14.5...18.0),
                umbrellaHue: umbrellaHues.randomElement() ?? 0.58,
                umbrellaOpen: 0,
                umbrellaTilt: 0,
                startledTimer: 0,
                pauseTimer: 0
            ))
        }

        // Miniature cars along the bottom road
        let carCount = max(2, min(4, Int(width / 480)))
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

        // Rooftop cats perched on foreground buildings (prefer flat/sloped roofs)
        let candidateIndices = buildings.indices.filter { idx in
            let b = buildings[idx]
            return b.depthLayer == 1 && b.width >= 42 && b.x > 30 && (b.x + b.width) < (width - 30)
        }.shuffled()
        let coats: [CatCoat] = [.black, .ginger, .white, .black]
        let catCount = min(3, candidateIndices.count)
        for idx in 0..<catCount {
            let bIdx = candidateIndices[idx]
            let b = buildings[bIdx]
            cats.append(TownCat(
                buildingIndex: bIdx,
                x: b.x + b.width * CGFloat.random(in: 0.25...0.75),
                direction: Bool.random() ? 1 : -1,
                coat: coats[idx % coats.count],
                walkPhase: CGFloat.random(in: 0...(2 * .pi)),
                tailPhase: CGFloat.random(in: 0...(2 * .pi)),
                isSitting: Bool.random(),
                stateTimer: CGFloat.random(in: 2.0...6.0)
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
        let lampGlowAlpha: CGFloat
        let headlightAlpha: CGFloat
    }

    private func resolveLighting(mode: TownTimeMode, weather: WeatherType) -> TownLighting {
        let resolved: TownTimeMode
        if mode == .auto {
            let hour = Calendar.current.component(.hour, from: Date())
            if hour >= 7 && hour < 16 {
                resolved = .day
            } else if hour >= 16 && hour < 19 {
                resolved = .evening
            } else {
                resolved = .night
            }
        } else {
            resolved = mode
        }

        // Stormy weather turns on headlights/lamps slightly even in daytime
        let stormBoost: CGFloat = (weather == .thunderstorm || weather == .blizzard || weather == .fireflies || weather == .meteor) ? 0.35 : 0.0

        switch resolved {
        case .day:
            return TownLighting(
                buildingTintR: 0.32, buildingTintG: 0.36, buildingTintB: 0.44,
                windowLightAlpha: 0.14 + stormBoost * 0.6,
                lampGlowAlpha: stormBoost * 0.7,
                headlightAlpha: stormBoost * 0.7
            )
        case .evening:
            return TownLighting(
                buildingTintR: 0.22, buildingTintG: 0.19, buildingTintB: 0.28,
                windowLightAlpha: 0.65,
                lampGlowAlpha: 0.68,
                headlightAlpha: 0.68
            )
        case .night, .auto:
            return TownLighting(
                buildingTintR: 0.10, buildingTintG: 0.12, buildingTintB: 0.18,
                windowLightAlpha: 0.92,
                lampGlowAlpha: 1.0,
                headlightAlpha: 1.0
            )
        }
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

        let lighting = resolveLighting(mode: timeMode, weather: weather)

        ctx.saveGState()

        // 1. Background buildings
        for b in buildings where b.depthLayer == 0 {
            drawBuilding(b, in: ctx, alpha: alpha * 0.62, lighting: lighting)
        }

        // 2. Foreground buildings
        for b in buildings where b.depthLayer == 1 {
            drawBuilding(b, in: ctx, alpha: alpha * 0.86, lighting: lighting)
        }

        // 2.5. Rooftop cats
        for cat in cats {
            if buildings.indices.contains(cat.buildingIndex) {
                let b = buildings[cat.buildingIndex]
                let y = buildingRoofY(b, at: cat.x) + b.snowDepth * 0.4
                drawCat(cat, roofY: y, in: ctx, alpha: alpha, weather: weather)
            }
        }

        // 3. Trees
        for tree in trees {
            drawTree(tree, in: ctx, alpha: alpha * 0.85)
        }

        // 4. Street lamps & warm glow
        for lamp in lamps {
            drawStreetLamp(lamp, in: ctx, alpha: alpha, glowStrength: lighting.lampGlowAlpha)
        }

        // 5. Occasional tram
        if tram.active {
            drawTram(tram, in: ctx, alpha: alpha, lighting: lighting)
        }

        // 6. Miniature cars with headlights
        for car in cars {
            drawCar(car, in: ctx, alpha: alpha, lighting: lighting)
        }

        // 6.5. Mini snowmen built by townspeople
        for sm in snowmen {
            let groundY = min(14, groundSnowHeight(sm.x) * 0.55)
            drawSnowman(sm, groundY: groundY, in: ctx, alpha: alpha)
        }

        // 7. Walking people (with mouse-umbrella heart reactions)
        for person in people {
            let groundY = min(14, groundSnowHeight(person.x) * 0.65)
            drawPerson(person, groundY: groundY, in: ctx, alpha: alpha, weather: weather)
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

            for w in b.windows where w.isLit {
                let wx = b.x + padX + CGFloat(w.col) * cellW + (cellW - winW) * 0.5
                let wy = padY + CGFloat(w.row) * cellH + (cellH - winH) * 0.5
                let green = 0.76 + w.warmth * 0.16
                let blue = 0.38 + w.warmth * 0.25
                ctx.setFillColor(NSColor(calibratedRed: 1.0, green: green, blue: blue, alpha: alpha * 0.88 * lighting.windowLightAlpha).cgColor)
                ctx.fill(CGRect(x: wx, y: wy, width: winW, height: winH))
            }
        }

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

    private func drawPerson(_ p: TownPerson, groundY: CGFloat, in ctx: CGContext, alpha: CGFloat, weather: WeatherType) {
        let baseX = p.x
        let baseY = groundY
        let h = p.height
        let stride = (p.pauseTimer > 0 || p.isShoveling || p.buildingSnowmanID != nil) ? 0 : sin(p.walkPhase) * 3.2
        let bob = (p.pauseTimer > 0 || p.isShoveling) ? 0 : abs(cos(p.walkPhase)) * 1.1

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Slight lean forward in snow/blizzard or when shoveling
        let shovelLean: CGFloat = p.isShoveling ? p.direction * (1.8 + cos(p.shovelPhase) * 1.4) : 0
        let leanX: CGFloat = p.isShoveling ? shovelLean : (weather.isSnowy ? p.direction * 1.6 : 0)

        let hipY = baseY + h * 0.40 + bob
        let shoulderY = baseY + h * 0.76 + bob
        let headY = baseY + h * 0.90 + bob

        // Legs
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.12, alpha: alpha * 0.92).cgColor)
        ctx.setLineWidth(1.6)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: baseX, y: hipY))
        ctx.addLine(to: CGPoint(x: baseX - stride, y: baseY))
        ctx.move(to: CGPoint(x: baseX, y: hipY))
        ctx.addLine(to: CGPoint(x: baseX + stride, y: baseY))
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
        ctx.setFillColor(NSColor(calibratedWhite: 0.16, alpha: alpha * 0.95).cgColor)
        ctx.fillEllipse(in: CGRect(x: baseX + leanX - headR, y: headY - headR, width: headR * 2, height: headR * 2))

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

        // Mini umbrella when raining
        if p.umbrellaOpen > 0.05 {
            let uRadius = 9.5 * p.umbrellaOpen
            let handX = baseX + leanX + p.direction * 2.2
            let handY = shoulderY - 1.0
            let domeCenter = CGPoint(x: handX, y: headY + 6.5)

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

    private func drawCat(_ cat: TownCat, roofY: CGFloat, in ctx: CGContext, alpha: CGFloat, weather: WeatherType) {
        let coatColor: NSColor
        let eyeColor: NSColor
        switch cat.coat {
        case .black:
            coatColor = NSColor(calibratedWhite: 0.08, alpha: alpha * 0.96)
            eyeColor = NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.35, alpha: alpha)
        case .white:
            coatColor = NSColor(calibratedRed: 0.94, green: 0.94, blue: 0.96, alpha: alpha * 0.95)
            eyeColor = NSColor(calibratedRed: 0.25, green: 0.65, blue: 0.45, alpha: alpha)
        case .ginger:
            coatColor = NSColor(calibratedRed: 0.86, green: 0.52, blue: 0.24, alpha: alpha * 0.95)
            eyeColor = NSColor(calibratedRed: 0.16, green: 0.14, blue: 0.10, alpha: alpha)
        }

        let dir = cat.direction
        let hop = cat.shelteredAmount > 0.2 ? max(0, sin(cat.hopPhase)) * 3.0 : 0
        let baseY = roofY + hop

        ctx.saveGState()
        ctx.translateBy(x: cat.x, y: baseY)
        ctx.scaleBy(x: dir, y: 1.0)
        ctx.setFillColor(coatColor.cgColor)
        ctx.setStrokeColor(coatColor.cgColor)
        ctx.setLineCap(.round)

        // Tail (swaying upright when happy/sitting, tucked when sheltering in rain)
        let tailSway = sin(cat.tailPhase) * (cat.shelteredAmount > 0.2 ? 3.5 : 2.2)
        let curledInRain = weather.isRainy && cat.shelteredAmount < 0.2
        ctx.setLineWidth(1.8)
        ctx.beginPath()
        if curledInRain {
            ctx.move(to: CGPoint(x: -4.0, y: 2.0))
            ctx.addQuadCurve(to: CGPoint(x: 2.5, y: 1.5), control: CGPoint(x: -5.5, y: 0.5))
        } else {
            ctx.move(to: CGPoint(x: -4.2, y: 3.5))
            ctx.addQuadCurve(
                to: CGPoint(x: -6.5 + tailSway, y: 11.5),
                control: CGPoint(x: -8.5, y: 7.0)
            )
        }
        ctx.strokePath()

        if cat.isSitting {
            // Sitting / loaf body
            let bodyH: CGFloat = curledInRain ? 5.0 : 6.8
            ctx.fillEllipse(in: CGRect(x: -4.8, y: 0, width: 9.6, height: bodyH))

            // Head
            let headY: CGFloat = curledInRain ? 4.2 : 6.8
            ctx.fillEllipse(in: CGRect(x: 0.2, y: headY - 2.6, width: 6.2, height: 5.6))

            // Pointy ears
            let ears = CGMutablePath()
            ears.move(to: CGPoint(x: 1.2, y: headY + 2.2))
            ears.addLine(to: CGPoint(x: 2.0, y: headY + 5.2))
            ears.addLine(to: CGPoint(x: 3.4, y: headY + 2.5))
            ears.move(to: CGPoint(x: 3.6, y: headY + 2.5))
            ears.addLine(to: CGPoint(x: 5.0, y: headY + 5.2))
            ears.addLine(to: CGPoint(x: 5.6, y: headY + 2.0))
            ctx.addPath(ears)
            ctx.fillPath()

            // Glowing tiny eye
            ctx.setFillColor(eyeColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: 4.1, y: headY - 0.3, width: 1.4, height: 1.4))
        } else {
            // Walking body
            let step = sin(cat.walkPhase) * 2.0
            ctx.setLineWidth(1.5)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -3.2, y: 3.5))
            ctx.addLine(to: CGPoint(x: -3.2 - step, y: 0))
            ctx.move(to: CGPoint(x: 3.2, y: 3.5))
            ctx.addLine(to: CGPoint(x: 3.2 + step, y: 0))
            ctx.strokePath()

            ctx.fillEllipse(in: CGRect(x: -5.2, y: 2.5, width: 10.4, height: 5.0))
            ctx.fillEllipse(in: CGRect(x: 2.8, y: 5.0, width: 5.8, height: 5.2))

            // Ears
            let ears = CGMutablePath()
            ears.move(to: CGPoint(x: 3.8, y: 9.5))
            ears.addLine(to: CGPoint(x: 4.6, y: 12.2))
            ears.addLine(to: CGPoint(x: 5.8, y: 9.7))
            ears.move(to: CGPoint(x: 6.0, y: 9.6))
            ears.addLine(to: CGPoint(x: 7.2, y: 12.2))
            ears.addLine(to: CGPoint(x: 7.8, y: 9.2))
            ctx.addPath(ears)
            ctx.fillPath()

            // Eye
            ctx.setFillColor(eyeColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: 6.5, y: 7.2, width: 1.3, height: 1.3))
        }

        ctx.restoreGState()

        // Heart above cat when sheltered by mouse umbrella!
        if cat.shelteredAmount > 0.12 {
            let floatY = baseY + 17.5 + sin(cat.heartPhase) * 2.6
            drawMiniHeart(at: CGPoint(x: cat.x, y: floatY), size: 6.8, in: ctx, alpha: cat.shelteredAmount * min(1.0, alpha + 0.15))
        }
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
}
