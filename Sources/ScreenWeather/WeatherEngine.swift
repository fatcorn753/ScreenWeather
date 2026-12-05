import AppKit
import CoreGraphics

struct RainDrop {
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var length: CGFloat
    var thickness: CGFloat
    var alpha: CGFloat
    var depth: CGFloat       // 0.3 (far) ... 1.0 (near)
    var interactsWithWindows: Bool
}

struct SplashParticle {
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var life: CGFloat
    var maxLife: CGFloat
    var radius: CGFloat
}

struct SnowFlake {
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var radius: CGFloat
    var alpha: CGFloat
    var depth: CGFloat
    var phase: CGFloat
    var swaySpeed: CGFloat
    var swayAmp: CGFloat
    var interactsWithWindows: Bool
}

struct LightningBolt {
    var mainPath: [CGPoint]
    var branches: [[CGPoint]]
    var life: CGFloat
    var maxLife: CGFloat
}

struct UmbrellaState {
    var position: CGPoint = .zero
    var velocity: CGVector = .zero
    var tilt: CGFloat = 0          // radians (+ = tilt left, - = tilt right)
    var radius: CGFloat = 56
    var isActive: Bool = false
    var initialized: Bool = false
}

struct UmbrellaSurfaceDrop {
    var angle: CGFloat             // local dome angle: 0 (right rim) ... pi/2 (top) ... pi (left rim)
    var angularVelocity: CGFloat
    var radius: CGFloat
    var alpha: CGFloat
}

struct UmbrellaDrip {
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var radius: CGFloat
    var alpha: CGFloat
    var life: CGFloat
    var maxLife: CGFloat
}

struct WindowSnowBank {
    var windowID: CGWindowID
    var lastFrame: CGRect
    var heights: [CGFloat]
    let bucketWidth: CGFloat
    var missingTicks: Int = 0
}

struct WeatherSettingsSnapshot {
    var weather: WeatherType
    var intensity: CGFloat
    var wind: CGFloat
    var opacity: CGFloat
    var windowInteractionEnabled: Bool
    var mouseInteractionEnabled: Bool
    var umbrellaEnabled: Bool
    var townEnabled: Bool
    var snowAccumulationEnabled: Bool
}

final class WeatherEngine {
    private(set) var size: CGSize = .zero

    private(set) var rainDrops: [RainDrop] = []
    private(set) var splashes: [SplashParticle] = []
    private(set) var snowFlakes: [SnowFlake] = []
    private(set) var lightningBolts: [LightningBolt] = []
    private(set) var flashAlpha: CGFloat = 0

    // Umbrella state & water droplets
    private(set) var umbrella = UmbrellaState()
    private(set) var umbrellaSurfaceDrops: [UmbrellaSurfaceDrop] = []
    private(set) var umbrellaDrips: [UmbrellaDrip] = []

    // Bottom miniature town & pedestrians
    let town = MiniTownEngine()

    // Ground snow heightmap
    let groundBucketWidth: CGFloat = 8
    private(set) var groundSnow: [CGFloat] = []

    // Per-window top edge snow heightmaps
    let windowBucketWidth: CGFloat = 6
    private(set) var windowSnowBanks: [CGWindowID: WindowSnowBank] = [:]
    private(set) var currentSurfaces: [WindowTopSurface] = []

    // Mouse tracking (in local view coordinates)
    private var lastMousePos: CGPoint?
    private var mouseVelocity: CGVector = .zero
    private(set) var currentMousePos: CGPoint?

    // Timing
    private var elapsed: CGFloat = 0
    private var nextLightningCooldown: CGFloat = 2.5
    private var snowSpawnAccumulator: CGFloat = 0
    private var rainSpawnAccumulator: CGFloat = 0

    func resize(to newSize: CGSize) {
        guard newSize.width > 0, newSize.height > 0 else { return }
        if size != newSize {
            size = newSize
            let bucketCount = max(2, Int(ceil(newSize.width / groundBucketWidth)) + 1)
            if groundSnow.count != bucketCount {
                groundSnow = Array(repeating: 0, count: bucketCount)
            }
            town.resize(to: newSize)
        }
    }

    func updateSurfaces(_ surfaces: [WindowTopSurface]) {
        currentSurfaces = surfaces
        var seenIDs = Set<CGWindowID>()

        for surface in surfaces {
            seenIDs.insert(surface.windowID)
            let count = max(2, Int(ceil(surface.frame.width / windowBucketWidth)) + 1)

            if var bank = windowSnowBanks[surface.windowID] {
                let dx = abs(surface.frame.origin.x - bank.lastFrame.origin.x)
                let dy = abs(surface.frame.origin.y - bank.lastFrame.origin.y)

                // If the user dragged the window quickly, shake some snow loose
                if dx > 25 || dy > 25 {
                    for i in 0..<bank.heights.count {
                        if bank.heights[i] > 1.0 && CGFloat.random(in: 0...1) < 0.35 {
                            let spawnX = surface.frame.minX + CGFloat(i) * bank.bucketWidth
                            spawnLooseSnow(at: CGPoint(x: spawnX, y: surface.topY + bank.heights[i] * 0.5))
                            bank.heights[i] *= 0.45
                        }
                    }
                }

                // Resize heightmap if window width changed
                if bank.heights.count != count {
                    var resized = Array(repeating: CGFloat(0), count: count)
                    let minCount = min(bank.heights.count, count)
                    for i in 0..<minCount {
                        resized[i] = bank.heights[i]
                    }
                    bank.heights = resized
                }

                bank.lastFrame = surface.frame
                bank.missingTicks = 0
                windowSnowBanks[surface.windowID] = bank
            } else {
                windowSnowBanks[surface.windowID] = WindowSnowBank(
                    windowID: surface.windowID,
                    lastFrame: surface.frame,
                    heights: Array(repeating: 0, count: count),
                    bucketWidth: windowBucketWidth,
                    missingTicks: 0
                )
            }
        }

        // Remove banks for closed/minimized windows
        for id in Array(windowSnowBanks.keys) where !seenIDs.contains(id) {
            if var bank = windowSnowBanks[id] {
                bank.missingTicks += 1
                if bank.missingTicks > 4 {
                    windowSnowBanks.removeValue(forKey: id)
                } else {
                    windowSnowBanks[id] = bank
                }
            }
        }
    }

    func updateMouse(localPoint: CGPoint?, dt: CGFloat) {
        if let point = localPoint, let last = lastMousePos, dt > 0 {
            let rawVx = (point.x - last.x) / dt
            let rawVy = (point.y - last.y) / dt
            mouseVelocity = CGVector(
                dx: mouseVelocity.dx * 0.65 + rawVx * 0.35,
                dy: mouseVelocity.dy * 0.65 + rawVy * 0.35
            )
        } else {
            mouseVelocity = CGVector(dx: mouseVelocity.dx * 0.8, dy: mouseVelocity.dy * 0.8)
        }
        lastMousePos = localPoint
        currentMousePos = localPoint
    }

    func triggerLightning() {
        guard size.width > 100, size.height > 100 else { return }
        let startX = CGFloat.random(in: size.width * 0.12 ... size.width * 0.88)
        let endY = CGFloat.random(in: size.height * 0.18 ... size.height * 0.55)
        let bolt = generateLightningBolt(start: CGPoint(x: startX, y: size.height + 10), targetY: endY)
        lightningBolts.append(bolt)
        flashAlpha = CGFloat.random(in: 0.28...0.48)
        town.notifyLightning()
    }

    func clearSnow() {
        for i in 0..<groundSnow.count {
            groundSnow[i] = 0
        }
        for id in windowSnowBanks.keys {
            if var bank = windowSnowBanks[id] {
                bank.heights = Array(repeating: 0, count: bank.heights.count)
                windowSnowBanks[id] = bank
            }
        }
        town.clearSnow()
    }

    func step(dt rawDt: CGFloat, settings: WeatherSettingsSnapshot) {
        guard size.width > 0, size.height > 0 else { return }
        let dt = min(max(rawDt, 0.001), 0.05)
        elapsed += dt

        // 1. Target particle counts
        let areaScale = max(0.5, min(2.2, (size.width * size.height) / (1440.0 * 900.0)))
        let targetRain: Int
        let targetSnow: Int

        switch settings.weather {
        case .off:
            targetRain = 0
            targetSnow = 0
        case .rain:
            targetRain = Int((90 + settings.intensity * 320) * areaScale)
            targetSnow = 0
        case .thunderstorm:
            targetRain = Int((180 + settings.intensity * 420) * areaScale)
            targetSnow = 0
        case .snow:
            targetRain = 0
            targetSnow = Int((130 + settings.intensity * 350) * areaScale)
        case .blizzard:
            targetRain = 0
            targetSnow = Int((220 + settings.intensity * 420) * areaScale)
        }

        // Smooth continuous spawning to prevent bursty waves
        if rainDrops.count < targetRain {
            let rainRate = max(30, CGFloat(targetRain) / 1.4)
            rainSpawnAccumulator += rainRate * dt
            let spawnCount = min(targetRain - rainDrops.count, Int(rainSpawnAccumulator))
            if spawnCount > 0 {
                rainSpawnAccumulator -= CGFloat(spawnCount)
                for _ in 0..<spawnCount {
                    rainDrops.append(makeRainDrop(settings: settings, initialSpread: false))
                }
            }
        } else {
            rainSpawnAccumulator = 0
        }

        if snowFlakes.count < targetSnow {
            // On fresh switch into snow, seed a portion across the screen so it starts naturally right away
            if snowFlakes.isEmpty {
                let initialCount = Int(CGFloat(targetSnow) * 0.45)
                for _ in 0..<initialCount {
                    snowFlakes.append(makeSnowFlake(settings: settings, initialSpread: true))
                }
            }
            // Feed the rest at a steady rate matching the average fall duration (~7s)
            let avgFallDuration: CGFloat = settings.weather == .blizzard ? 4.5 : 7.5
            let snowRate = max(12, CGFloat(targetSnow) / avgFallDuration)
            snowSpawnAccumulator += snowRate * dt
            let spawnCount = min(targetSnow - snowFlakes.count, Int(snowSpawnAccumulator))
            if spawnCount > 0 {
                snowSpawnAccumulator -= CGFloat(spawnCount)
                for _ in 0..<spawnCount {
                    snowFlakes.append(makeSnowFlake(settings: settings, initialSpread: false))
                }
            }
        } else {
            snowSpawnAccumulator = 0
        }

        // 1.5. Update umbrella position, tilt, and surface water physics
        updateUmbrella(dt: dt, settings: settings)

        // 2. Update rain
        updateRain(dt: dt, settings: settings, targetRain: targetRain)

        // 3. Update splashes & umbrella drips
        updateSplashes(dt: dt)
        updateUmbrellaWater(dt: dt, settings: settings)

        // 4. Update snow
        updateSnow(dt: dt, settings: settings, targetSnow: targetSnow)

        // 5. Update snow melting & smoothing
        updateSnowAccumulation(dt: dt, settings: settings)

        // 6. Update lightning
        updateLightning(dt: dt, settings: settings)

        // 7. Update miniature town
        if settings.townEnabled {
            town.step(dt: dt, settings: settings)
        }
    }

    // MARK: - Rain

    private func makeRainDrop(settings: WeatherSettingsSnapshot, initialSpread: Bool) -> RainDrop {
        let depth = CGFloat.random(in: 0.35...1.0)
        let speedScale: CGFloat = settings.weather == .thunderstorm ? 1.25 : 1.0
        let baseSpeed: CGFloat = (680 + depth * 520) * speedScale * (0.75 + settings.intensity * 0.45)
        let windVx = settings.wind * 420 * (0.6 + depth * 0.5)

        let x: CGFloat
        let y: CGFloat
        if initialSpread {
            x = CGFloat.random(in: 0...size.width)
            y = CGFloat.random(in: 0...size.height)
        } else {
            let sideChance = min(0.45, abs(windVx) / max(1, baseSpeed) * 0.5)
            if CGFloat.random(in: 0...1) < sideChance {
                x = windVx >= 0 ? -CGFloat.random(in: 5...30) : size.width + CGFloat.random(in: 5...30)
                y = CGFloat.random(in: 0...size.height)
            } else {
                x = CGFloat.random(in: 0...size.width)
                y = size.height + CGFloat.random(in: 10...120)
            }
        }

        return RainDrop(
            x: x,
            y: y,
            vx: windVx,
            vy: -baseSpeed,
            length: (12 + depth * 18) * (0.8 + settings.intensity * 0.35),
            thickness: 0.7 + depth * 1.15,
            alpha: (0.22 + depth * 0.48),
            depth: depth,
            interactsWithWindows: depth > 0.55
        )
    }

    private func updateRain(dt: CGFloat, settings: WeatherSettingsSnapshot, targetRain: Int) {
        let desiredWindVx = settings.wind * 460
        let mouseUmbrellaRadius: CGFloat = 34

        var i = rainDrops.count - 1
        while i >= 0 {
            var drop = rainDrops[i]
            let prevY = drop.y

            // Smoothly adjust wind velocity
            let targetVx = desiredWindVx * (0.6 + drop.depth * 0.5)
            drop.vx += (targetVx - drop.vx) * min(1, dt * 6)
            drop.x += drop.vx * dt
            drop.y += drop.vy * dt

            var hit = false
            var hitPoint = CGPoint(x: drop.x, y: drop.y)

            // Umbrella or simple mouse interaction
            var hitNormal: CGVector?
            if settings.umbrellaEnabled && umbrella.isActive {
                if let contact = collideWithUmbrella(x: drop.x, y: drop.y, prevX: drop.x - drop.vx * dt, prevY: prevY) {
                    hit = true
                    hitPoint = contact.point
                    hitNormal = contact.normal
                    if CGFloat.random(in: 0...1) < 0.58 {
                        addUmbrellaSurfaceDrop(localAngle: contact.localAngle)
                    }
                }
            } else if settings.mouseInteractionEnabled, let mouse = currentMousePos {
                let dx = drop.x - mouse.x
                let dy = drop.y - (mouse.y + 6)
                if dy >= -4 && dy <= mouseUmbrellaRadius {
                    let distSq = dx * dx + dy * dy
                    if distSq <= mouseUmbrellaRadius * mouseUmbrellaRadius {
                        hit = true
                        hitPoint = CGPoint(x: drop.x, y: drop.y)
                    }
                }
            }

            // Window top-edge collision
            if !hit && settings.windowInteractionEnabled && drop.interactsWithWindows {
                for surface in currentSurfaces {
                    if prevY >= surface.topY && drop.y <= surface.topY {
                        for seg in surface.segments {
                            if seg.contains(drop.x) {
                                hit = true
                                hitPoint = CGPoint(x: drop.x, y: surface.topY)
                                break
                            }
                        }
                        if hit { break }
                    }
                }
            }

            // Town roof collision (subtle rain splashes on miniature roofs)
            if !hit && settings.townEnabled && drop.interactsWithWindows && drop.y < 110 {
                if let roofY = town.roofY(at: drop.x), prevY >= roofY && drop.y <= roofY {
                    hit = true
                    hitPoint = CGPoint(x: drop.x, y: roofY)
                }
            }

            // Ground collision
            if !hit && drop.y <= 0 {
                hit = true
                hitPoint = CGPoint(x: drop.x, y: 1)
            }

            // Horizontal wrap-around so strong wind never leaves an empty corner
            let wrapMargin: CGFloat = 40
            if drop.x > size.width + wrapMargin {
                drop.x -= (size.width + wrapMargin * 2)
            } else if drop.x < -wrapMargin {
                drop.x += (size.width + wrapMargin * 2)
            }

            if hit {
                if hitPoint.x >= -10 && hitPoint.x <= size.width + 10 {
                    if let normal = hitNormal {
                        spawnNormalSplash(at: hitPoint, normal: normal, intensity: drop.depth)
                    } else {
                        spawnSplash(at: hitPoint, intensity: drop.depth)
                    }
                }
                if rainDrops.count > targetRain {
                    rainDrops.remove(at: i)
                } else {
                    rainDrops[i] = makeRainDrop(settings: settings, initialSpread: false)
                }
            } else {
                rainDrops[i] = drop
            }

            i -= 1
        }
    }

    private func spawnSplash(at point: CGPoint, intensity: CGFloat) {
        guard splashes.count < 320 else { return }
        let count = Int.random(in: 2...3)
        for _ in 0..<count {
            let angle = CGFloat.random(in: (.pi * 0.15)...(.pi * 0.85))
            let speed = CGFloat.random(in: 45...130) * (0.6 + intensity * 0.5)
            splashes.append(SplashParticle(
                x: point.x,
                y: point.y,
                vx: cos(angle) * speed,
                vy: sin(angle) * speed,
                life: 0,
                maxLife: CGFloat.random(in: 0.16...0.32),
                radius: CGFloat.random(in: 0.8...1.7)
            ))
        }
    }

    private func updateSplashes(dt: CGFloat) {
        let gravity: CGFloat = -580
        var i = splashes.count - 1
        while i >= 0 {
            splashes[i].life += dt
            if splashes[i].life >= splashes[i].maxLife {
                splashes.remove(at: i)
            } else {
                splashes[i].vy += gravity * dt
                splashes[i].x += splashes[i].vx * dt
                splashes[i].y += splashes[i].vy * dt
            }
            i -= 1
        }
    }

    // MARK: - Snow

    private func makeSnowFlake(settings: WeatherSettingsSnapshot, initialSpread: Bool) -> SnowFlake {
        let depth = CGFloat.random(in: 0.3...1.0)
        let isBlizzard = settings.weather == .blizzard
        let baseFall: CGFloat = isBlizzard
            ? (95 + depth * 110) * (0.75 + settings.intensity * 0.5)
            : (36 + depth * 58) * (0.7 + settings.intensity * 0.45)

        let windVx = settings.wind * (isBlizzard ? 340 : 140)
        let x: CGFloat
        let y: CGFloat
        if initialSpread {
            x = CGFloat.random(in: 0...size.width)
            y = CGFloat.random(in: 0...size.height)
        } else {
            // Spawn proportionally from the upwind side edge so corners stay filled even in strong wind
            let horizRatio = abs(windVx) / max(1, baseFall)
            let sideChance = min(0.65, (horizRatio * size.height) / (horizRatio * size.height + size.width))
            if CGFloat.random(in: 0...1) < sideChance {
                x = windVx >= 0 ? -CGFloat.random(in: 4...24) : size.width + CGFloat.random(in: 4...24)
                y = CGFloat.random(in: 0...size.height)
            } else {
                x = CGFloat.random(in: 0...size.width)
                y = size.height + CGFloat.random(in: 6...80)
            }
        }

        return SnowFlake(
            x: x,
            y: y,
            vx: windVx,
            vy: -baseFall,
            radius: 1.6 + depth * (isBlizzard ? 3.2 : 3.8),
            alpha: 0.35 + depth * 0.6,
            depth: depth,
            phase: CGFloat.random(in: 0...(2 * .pi)),
            swaySpeed: CGFloat.random(in: 1.2...2.8),
            swayAmp: CGFloat.random(in: 14...38) * (0.5 + depth * 0.5),
            interactsWithWindows: depth > 0.45
        )
    }

    private func spawnLooseSnow(at point: CGPoint) {
        guard snowFlakes.count < 700 else { return }
        snowFlakes.append(SnowFlake(
            x: point.x,
            y: point.y,
            vx: CGFloat.random(in: -35...35),
            vy: CGFloat.random(in: -40 ... -10),
            radius: CGFloat.random(in: 2.0...3.6),
            alpha: 0.85,
            depth: 0.85,
            phase: CGFloat.random(in: 0...(2 * .pi)),
            swaySpeed: 2.0,
            swayAmp: 18,
            interactsWithWindows: false
        ))
    }

    private func updateSnow(dt: CGFloat, settings: WeatherSettingsSnapshot, targetSnow: Int) {
        let isBlizzard = settings.weather == .blizzard
        let windScale: CGFloat = isBlizzard ? 360 : 150
        let mouseRadius: CGFloat = 68

        var i = snowFlakes.count - 1
        while i >= 0 {
            var flake = snowFlakes[i]
            let prevY = flake.y

            let sway = sin(elapsed * flake.swaySpeed + flake.phase) * flake.swayAmp
            let targetVx = settings.wind * windScale * (0.55 + flake.depth * 0.55) + sway
            flake.vx += (targetVx - flake.vx) * min(1, dt * 3.5)

            // Umbrella dome deflection for snow (slides off the curved canopy)
            if settings.umbrellaEnabled && umbrella.isActive {
                let dx = flake.x - umbrella.position.x
                let dy = flake.y - umbrella.position.y
                let cosT = cos(-umbrella.tilt)
                let sinT = sin(-umbrella.tilt)
                let localX = dx * cosT - dy * sinT
                let localY = dx * sinT + dy * cosT
                let dist = hypot(localX, localY)
                let r = umbrella.radius + flake.radius + 2

                if localY >= -4 && dist < r && dist > 1 {
                    let nxLocal = localX / dist
                    let nyLocal = localY / dist
                    // Push flake onto the dome surface and slide it along the tangent
                    let pushedLocalX = nxLocal * r
                    let pushedLocalY = nyLocal * r
                    let cosW = cos(umbrella.tilt)
                    let sinW = sin(umbrella.tilt)
                    flake.x = umbrella.position.x + pushedLocalX * cosW - pushedLocalY * sinW
                    flake.y = umbrella.position.y + pushedLocalX * sinW + pushedLocalY * cosW

                    // Slide off towards left or right rim
                    let slideDir: CGFloat = pushedLocalX >= 0 ? 1 : -1
                    flake.vx += (slideDir * 95 + umbrella.velocity.dx * 0.35) * dt * 10
                    flake.vy = max(flake.vy, -25)
                }
            } else if settings.mouseInteractionEnabled, let mouse = currentMousePos {
                let dx = flake.x - mouse.x
                let dy = flake.y - mouse.y
                let distSq = dx * dx + dy * dy
                if distSq < mouseRadius * mouseRadius && distSq > 1 {
                    let dist = sqrt(distSq)
                    let factor = (1 - dist / mouseRadius)
                    // Gentle push away + follow mouse breeze
                    flake.vx += ((dx / dist) * 180 + mouseVelocity.dx * 0.25) * factor * dt * 8
                    flake.vy += ((dy / dist) * 120 + mouseVelocity.dy * 0.2) * factor * dt * 6
                }
            }

            // Gently restore downward fall speed
            let targetVy = -((isBlizzard ? 110 : 42) + flake.depth * (isBlizzard ? 105 : 54))
            flake.vy += (targetVy - flake.vy) * min(1, dt * 2.5)

            flake.x += flake.vx * dt
            flake.y += flake.vy * dt

            var landed = false

            // Window top-edge accumulation
            if settings.windowInteractionEnabled && flake.interactsWithWindows {
                for surface in currentSurfaces {
                    if prevY >= surface.topY && flake.y <= surface.topY {
                        for seg in surface.segments {
                            if seg.contains(flake.x) {
                                landed = true
                                if settings.snowAccumulationEnabled {
                                    addWindowSnow(windowID: surface.windowID, localX: flake.x, windowMinX: surface.frame.minX, amount: flake.radius * 0.34)
                                }
                                break
                            }
                        }
                        if landed { break }
                    }
                }
            }

            // Ground accumulation
            if !landed {
                let groundHeight = groundSnowHeight(at: flake.x)
                if flake.y <= groundHeight {
                    landed = true
                    if settings.snowAccumulationEnabled && flake.x >= 0 && flake.x <= size.width {
                        addGroundSnow(at: flake.x, amount: flake.radius * 0.38)
                    }
                }
            }

            // Horizontal wrap-around so snow covers the entire screen evenly in any wind
            let wrapMargin: CGFloat = 30
            if flake.x > size.width + wrapMargin {
                flake.x -= (size.width + wrapMargin * 2)
            } else if flake.x < -wrapMargin {
                flake.x += (size.width + wrapMargin * 2)
            }

            if landed || flake.y < -20 {
                if snowFlakes.count > targetSnow {
                    snowFlakes.remove(at: i)
                } else {
                    snowFlakes[i] = makeSnowFlake(settings: settings, initialSpread: false)
                }
            } else {
                snowFlakes[i] = flake
            }

            i -= 1
        }
    }

    func groundSnowHeight(at x: CGFloat) -> CGFloat {
        guard !groundSnow.isEmpty else { return 0 }
        let idx = max(0, min(groundSnow.count - 1, Int(x / groundBucketWidth)))
        return groundSnow[idx]
    }

    private func addGroundSnow(at x: CGFloat, amount: CGFloat) {
        guard !groundSnow.isEmpty else { return }
        let maxGroundHeight: CGFloat = 42
        let idx = max(0, min(groundSnow.count - 1, Int(x / groundBucketWidth)))
        groundSnow[idx] = min(maxGroundHeight, groundSnow[idx] + amount)
        if idx > 0 {
            groundSnow[idx - 1] = min(maxGroundHeight, groundSnow[idx - 1] + amount * 0.45)
        }
        if idx + 1 < groundSnow.count {
            groundSnow[idx + 1] = min(maxGroundHeight, groundSnow[idx + 1] + amount * 0.45)
        }
    }

    private func addWindowSnow(windowID: CGWindowID, localX: CGFloat, windowMinX: CGFloat, amount: CGFloat) {
        guard var bank = windowSnowBanks[windowID], !bank.heights.isEmpty else { return }
        let maxWindowSnowHeight: CGFloat = 15
        let idx = max(0, min(bank.heights.count - 1, Int((localX - windowMinX) / bank.bucketWidth)))
        bank.heights[idx] = min(maxWindowSnowHeight, bank.heights[idx] + amount)
        if idx > 0 {
            bank.heights[idx - 1] = min(maxWindowSnowHeight, bank.heights[idx - 1] + amount * 0.45)
        }
        if idx + 1 < bank.heights.count {
            bank.heights[idx + 1] = min(maxWindowSnowHeight, bank.heights[idx + 1] + amount * 0.45)
        }
        windowSnowBanks[windowID] = bank
    }

    private func updateSnowAccumulation(dt: CGFloat, settings: WeatherSettingsSnapshot) {
        let shouldMelt = !settings.weather.isSnowy || !settings.snowAccumulationEnabled
        let meltRate: CGFloat = settings.weather.isRainy ? 12.0 : 5.5

        // Ground snow smoothing & melting
        if groundSnow.count > 2 {
            var next = groundSnow
            for i in 1..<(groundSnow.count - 1) {
                // Smooth steep snow slopes
                let avg = (groundSnow[i - 1] + groundSnow[i] * 2 + groundSnow[i + 1]) * 0.25
                next[i] = groundSnow[i] + (avg - groundSnow[i]) * min(1, dt * 1.4)
            }
            if shouldMelt {
                for i in 0..<next.count {
                    next[i] = max(0, next[i] - meltRate * dt)
                }
            }
            groundSnow = next
        }

        // Window snow smoothing & melting
        for id in Array(windowSnowBanks.keys) {
            guard var bank = windowSnowBanks[id], bank.heights.count > 2 else { continue }
            var next = bank.heights
            for i in 1..<(bank.heights.count - 1) {
                let avg = (bank.heights[i - 1] + bank.heights[i] * 2 + bank.heights[i + 1]) * 0.25
                next[i] = bank.heights[i] + (avg - bank.heights[i]) * min(1, dt * 1.8)
            }
            if shouldMelt || !settings.windowInteractionEnabled {
                for i in 0..<next.count {
                    next[i] = max(0, next[i] - meltRate * dt)
                }
            }
            bank.heights = next
            windowSnowBanks[id] = bank
        }
    }

    // MARK: - Lightning

    private func updateLightning(dt: CGFloat, settings: WeatherSettingsSnapshot) {
        if flashAlpha > 0 {
            flashAlpha = max(0, flashAlpha - dt * 1.6)
        }

        var i = lightningBolts.count - 1
        while i >= 0 {
            lightningBolts[i].life += dt
            if lightningBolts[i].life >= lightningBolts[i].maxLife {
                lightningBolts.remove(at: i)
            }
            i -= 1
        }

        if settings.weather == .thunderstorm {
            nextLightningCooldown -= dt * (0.6 + settings.intensity * 0.8)
            if nextLightningCooldown <= 0 {
                triggerLightning()
                nextLightningCooldown = CGFloat.random(in: 3.5...9.5)
            }
        }
    }

    private func generateLightningBolt(start: CGPoint, targetY: CGFloat) -> LightningBolt {
        var mainPath: [CGPoint] = [start]
        var branches: [[CGPoint]] = []

        var curr = start
        let steps = 16
        let stepY = (start.y - targetY) / CGFloat(steps)

        for step in 1...steps {
            let jitterX = CGFloat.random(in: -38...38)
            curr = CGPoint(x: curr.x + jitterX, y: start.y - stepY * CGFloat(step))
            mainPath.append(curr)

            // Random branch
            if step > 2 && step < steps - 2 && CGFloat.random(in: 0...1) < 0.35 {
                var branch: [CGPoint] = [curr]
                var bCurr = curr
                let dir: CGFloat = Bool.random() ? 1 : -1
                let bSteps = Int.random(in: 3...6)
                for _ in 0..<bSteps {
                    bCurr = CGPoint(
                        x: bCurr.x + dir * CGFloat.random(in: 12...34),
                        y: bCurr.y - CGFloat.random(in: 18...38)
                    )
                    branch.append(bCurr)
                }
                branches.append(branch)
            }
        }

        return LightningBolt(
            mainPath: mainPath,
            branches: branches,
            life: 0,
            maxLife: CGFloat.random(in: 0.22...0.38)
        )
    }

    // MARK: - Umbrella Physics & Water Behavior

    func umbrellaWorldPoint(forLocalAngle localAngle: CGFloat, radiusOffset: CGFloat = 0) -> CGPoint {
        let r = umbrella.radius + radiusOffset
        let worldAngle = localAngle + umbrella.tilt
        return CGPoint(
            x: umbrella.position.x + cos(worldAngle) * r,
            y: umbrella.position.y + sin(worldAngle) * r
        )
    }

    private func updateUmbrella(dt: CGFloat, settings: WeatherSettingsSnapshot) {
        guard settings.umbrellaEnabled, let mouse = currentMousePos else {
            umbrella.isActive = false
            umbrella.initialized = false
            return
        }

        // Anchor the dome slightly above the cursor so the handle sits near the pointer
        let targetPos = CGPoint(x: mouse.x, y: mouse.y + 34)
        if !umbrella.initialized {
            umbrella.position = targetPos
            umbrella.velocity = .zero
            umbrella.tilt = 0
            umbrella.initialized = true
        } else {
            let follow = min(1.0, dt * 18.0)
            let prevPos = umbrella.position
            umbrella.position.x += (targetPos.x - umbrella.position.x) * follow
            umbrella.position.y += (targetPos.y - umbrella.position.y) * follow
            umbrella.velocity = CGVector(
                dx: (umbrella.position.x - prevPos.x) / max(dt, 0.001),
                dy: (umbrella.position.y - prevPos.y) / max(dt, 0.001)
            )
        }

        // Natural tilt from movement inertia + leaning slightly into the wind
        let moveTilt = max(-0.28, min(0.28, -umbrella.velocity.dx * 0.00032))
        let windTilt = settings.wind * 0.16
        let targetTilt = max(-0.38, min(0.38, moveTilt + windTilt))
        umbrella.tilt += (targetTilt - umbrella.tilt) * min(1.0, dt * 10.0)
        umbrella.isActive = true
    }

    private struct UmbrellaContact {
        let point: CGPoint
        let normal: CGVector
        let localAngle: CGFloat
    }

    private func collideWithUmbrella(x: CGFloat, y: CGFloat, prevX: CGFloat, prevY: CGFloat) -> UmbrellaContact? {
        let cosT = cos(-umbrella.tilt)
        let sinT = sin(-umbrella.tilt)

        let dx = x - umbrella.position.x
        let dy = y - umbrella.position.y
        let localX = dx * cosT - dy * sinT
        let localY = dx * sinT + dy * cosT

        // Quick reject outside upper dome bounding box
        let r = umbrella.radius
        guard localY >= -4, abs(localX) <= r + 4 else { return nil }

        let distSq = localX * localX + localY * localY
        guard distSq <= (r + 2) * (r + 2) else { return nil }

        // Check previous point was outside or above the dome shell so rain doesn't hit from underneath
        let pdx = prevX - umbrella.position.x
        let pdy = prevY - umbrella.position.y
        let pLocalX = pdx * cosT - pdy * sinT
        let pLocalY = pdx * sinT + pdy * cosT
        let pDistSq = pLocalX * pLocalX + pLocalY * pLocalY
        guard pDistSq >= (r - 12) * (r - 12) || pLocalY > localY else { return nil }

        let localAngle = max(0.06, min(.pi - 0.06, atan2(max(0, localY), localX)))
        let worldAngle = localAngle + umbrella.tilt
        let point = CGPoint(
            x: umbrella.position.x + cos(worldAngle) * r,
            y: umbrella.position.y + sin(worldAngle) * r
        )
        let normal = CGVector(dx: cos(worldAngle), dy: sin(worldAngle))
        return UmbrellaContact(point: point, normal: normal, localAngle: localAngle)
    }

    private func addUmbrellaSurfaceDrop(localAngle: CGFloat) {
        // Coalesce with a nearby bead if one already exists on the canopy
        for i in 0..<umbrellaSurfaceDrops.count {
            if abs(umbrellaSurfaceDrops[i].angle - localAngle) < 0.07 {
                umbrellaSurfaceDrops[i].radius = min(3.4, umbrellaSurfaceDrops[i].radius + 0.45)
                umbrellaSurfaceDrops[i].alpha = min(0.95, umbrellaSurfaceDrops[i].alpha + 0.15)
                return
            }
        }
        guard umbrellaSurfaceDrops.count < 42 else { return }
        umbrellaSurfaceDrops.append(UmbrellaSurfaceDrop(
            angle: localAngle,
            angularVelocity: 0,
            radius: CGFloat.random(in: 1.3...2.1),
            alpha: CGFloat.random(in: 0.65...0.88)
        ))
    }

    private func spawnNormalSplash(at point: CGPoint, normal: CGVector, intensity: CGFloat) {
        guard splashes.count < 360 else { return }
        let baseAngle = atan2(normal.dy, normal.dx)
        let count = Int.random(in: 2...4)
        for _ in 0..<count {
            let spread = CGFloat.random(in: -0.75...0.75)
            let angle = baseAngle + spread
            let speed = CGFloat.random(in: 55...155) * (0.65 + intensity * 0.45)
            splashes.append(SplashParticle(
                x: point.x,
                y: point.y,
                vx: cos(angle) * speed + umbrella.velocity.dx * 0.2,
                vy: sin(angle) * speed + umbrella.velocity.dy * 0.15,
                life: 0,
                maxLife: CGFloat.random(in: 0.14...0.28),
                radius: CGFloat.random(in: 0.7...1.5)
            ))
        }
    }

    private func updateUmbrellaWater(dt: CGFloat, settings: WeatherSettingsSnapshot) {
        let gravity: CGFloat = 620
        let shakeSpeed = hypot(umbrella.velocity.dx, umbrella.velocity.dy)

        // 1. Slide droplets along the curved canopy surface
        var i = umbrellaSurfaceDrops.count - 1
        while i >= 0 {
            if !umbrella.isActive {
                umbrellaSurfaceDrops.remove(at: i)
                i -= 1
                continue
            }

            var drop = umbrellaSurfaceDrops[i]
            let worldAngle = drop.angle + umbrella.tilt

            // Tangential gravity along the dome arc (pulls droplets toward the lower rim)
            let tangentialGravity = -gravity * cos(worldAngle)
            // Larger droplets overcome surface tension faster
            let sizeFactor = 0.55 + (drop.radius - 1.2) * 0.55
            let angularAccel = (tangentialGravity / max(20, umbrella.radius)) * sizeFactor
            // Viscous damping on vinyl canopy
            drop.angularVelocity += angularAccel * dt
            drop.angularVelocity *= pow(0.18, dt)
            drop.angle += drop.angularVelocity * dt

            // Shake off droplets if user whips the umbrella quickly
            let shakenOff = shakeSpeed > 650 && CGFloat.random(in: 0...1) < min(0.85, (shakeSpeed - 650) / 1400 * dt * 18)

            // Detach when reaching either rim or shaken off
            if shakenOff || drop.angle <= 0.05 || drop.angle >= .pi - 0.05 {
                let pos = umbrellaWorldPoint(forLocalAngle: max(0.04, min(.pi - 0.04, drop.angle)), radiusOffset: 1)
                let tangentSpeed = drop.angularVelocity * umbrella.radius
                let tx = -sin(worldAngle) * tangentSpeed
                let ty = cos(worldAngle) * tangentSpeed
                let flingBoost: CGFloat = shakenOff ? 0.55 : 0.25

                if umbrellaDrips.count < 160 {
                    umbrellaDrips.append(UmbrellaDrip(
                        x: pos.x,
                        y: pos.y,
                        vx: tx + umbrella.velocity.dx * flingBoost + settings.wind * 60,
                        vy: ty + umbrella.velocity.dy * flingBoost - 25,
                        radius: drop.radius * 0.95,
                        alpha: drop.alpha,
                        life: 0,
                        maxLife: CGFloat.random(in: 0.65...1.2)
                    ))
                }
                umbrellaSurfaceDrops.remove(at: i)
            } else {
                umbrellaSurfaceDrops[i] = drop
            }
            i -= 1
        }

        // 2. Fall detached drips with gravity & wind
        var j = umbrellaDrips.count - 1
        while j >= 0 {
            umbrellaDrips[j].life += dt
            umbrellaDrips[j].vx += (settings.wind * 180 - umbrellaDrips[j].vx) * min(1, dt * 1.2)
            umbrellaDrips[j].vy -= 760 * dt
            umbrellaDrips[j].x += umbrellaDrips[j].vx * dt
            umbrellaDrips[j].y += umbrellaDrips[j].vy * dt

            if umbrellaDrips[j].life >= umbrellaDrips[j].maxLife || umbrellaDrips[j].y < -10 {
                if umbrellaDrips[j].y <= 2 && umbrellaDrips[j].x >= 0 && umbrellaDrips[j].x <= size.width {
                    spawnSplash(at: CGPoint(x: umbrellaDrips[j].x, y: 1), intensity: 0.5)
                }
                umbrellaDrips.remove(at: j)
            }
            j -= 1
        }
    }
}
