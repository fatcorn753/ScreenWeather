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
}

final class MiniTownEngine {
    private(set) var size: CGSize = .zero
    private(set) var buildings: [TownBuilding] = []
    private(set) var lamps: [StreetLamp] = []
    private(set) var trees: [TownTree] = []
    private(set) var people: [TownPerson] = []

    private var windowToggleTimer: CGFloat = 0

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

    func step(dt: CGFloat, settings: WeatherSettingsSnapshot) {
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
        let targetUmbrellaOpen: CGFloat = wantsUmbrella ? 1.0 : 0.0
        let weatherSpeedMult: CGFloat = {
            switch settings.weather {
            case .off: return 0.85
            case .rain: return 1.15
            case .thunderstorm: return 1.45
            case .snow: return 0.92
            case .blizzard: return 1.1
            }
        }()

        for i in 0..<people.count {
            var p = people[i]

            // Smoothly open/close umbrella when weather changes
            p.umbrellaOpen += (targetUmbrellaOpen - p.umbrellaOpen) * min(1, dt * 4.0)

            // Tilt umbrella slightly into the wind
            let targetTilt = settings.wind * 0.32 + p.direction * 0.06
            p.umbrellaTilt += (targetTilt - p.umbrellaTilt) * min(1, dt * 5.0)

            if p.startledTimer > 0 {
                p.startledTimer = max(0, p.startledTimer - dt)
            }

            if p.pauseTimer > 0 {
                p.pauseTimer = max(0, p.pauseTimer - dt)
            } else {
                // Rare brief stop when not raining hard
                if settings.weather == .off && CGFloat.random(in: 0...1) < dt * 0.06 {
                    p.pauseTimer = CGFloat.random(in: 1.5...3.5)
                } else {
                    let rushMult: CGFloat = p.startledTimer > 0 ? 1.55 : 1.0
                    let speed = p.baseSpeed * weatherSpeedMult * rushMult
                    p.x += p.direction * speed * dt
                    p.walkPhase += dt * (speed * 0.28)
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
    }

    // MARK: - Procedural Town Generation

    private func generateTown(width: CGFloat) {
        buildings.removeAll()
        lamps.removeAll()
        trees.removeAll()
        people.removeAll()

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

    func draw(in ctx: CGContext, globalOpacity: CGFloat, weather: WeatherType, groundSnowHeight: (CGFloat) -> CGFloat) {
        let alpha = min(1.0, globalOpacity)
        guard alpha > 0.01 else { return }

        ctx.saveGState()

        // 1. Background buildings
        for b in buildings where b.depthLayer == 0 {
            drawBuilding(b, in: ctx, alpha: alpha * 0.62)
        }

        // 2. Foreground buildings
        for b in buildings where b.depthLayer == 1 {
            drawBuilding(b, in: ctx, alpha: alpha * 0.86)
        }

        // 3. Trees
        for tree in trees {
            drawTree(tree, in: ctx, alpha: alpha * 0.85)
        }

        // 4. Street lamps & warm glow
        for lamp in lamps {
            drawStreetLamp(lamp, in: ctx, alpha: alpha)
        }

        // 5. Walking people
        for person in people {
            let groundY = min(14, groundSnowHeight(person.x) * 0.65)
            drawPerson(person, groundY: groundY, in: ctx, alpha: alpha, weather: weather)
        }

        ctx.restoreGState()
    }

    private func drawBuilding(_ b: TownBuilding, in ctx: CGContext, alpha: CGFloat) {
        let bodyRect = CGRect(x: b.x, y: 0, width: b.width, height: b.height)
        ctx.setFillColor(NSColor(calibratedRed: b.shade * 0.8, green: b.shade * 0.9, blue: b.shade * 1.25, alpha: alpha).cgColor)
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
                ctx.setFillColor(NSColor(calibratedRed: 1.0, green: green, blue: blue, alpha: alpha * 0.85).cgColor)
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

    private func drawStreetLamp(_ lamp: StreetLamp, in ctx: CGContext, alpha: CGFloat) {
        // Pole
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.22, alpha: alpha * 0.9).cgColor)
        ctx.setLineWidth(1.6)
        ctx.setLineCap(.round)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: lamp.x, y: 0))
        ctx.addLine(to: CGPoint(x: lamp.x, y: lamp.height))
        ctx.strokePath()

        let bulbCenter = CGPoint(x: lamp.x, y: lamp.height + 1.5)

        // Soft warm light halo
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let glowColors = [
            NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.58, alpha: 0.36 * alpha).cgColor,
            NSColor(calibratedRed: 1.0, green: 0.82, blue: 0.45, alpha: 0.10 * alpha).cgColor,
            NSColor(calibratedRed: 1.0, green: 0.80, blue: 0.40, alpha: 0.0).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.45, 1.0]) {
            ctx.drawRadialGradient(
                grad,
                startCenter: bulbCenter,
                startRadius: 0,
                endCenter: bulbCenter,
                endRadius: 28,
                options: []
            )
        }

        // Bright bulb dot
        ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.78, alpha: 0.95 * alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: bulbCenter.x - 2.2, y: bulbCenter.y - 2.2, width: 4.4, height: 4.4))
    }

    private func drawPerson(_ p: TownPerson, groundY: CGFloat, in ctx: CGContext, alpha: CGFloat, weather: WeatherType) {
        let baseX = p.x
        let baseY = groundY
        let h = p.height
        let stride = p.pauseTimer > 0 ? 0 : sin(p.walkPhase) * 3.2
        let bob = p.pauseTimer > 0 ? 0 : abs(cos(p.walkPhase)) * 1.1

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Slight lean forward in snow/blizzard
        let leanX: CGFloat = weather.isSnowy ? p.direction * 1.6 : 0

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

        ctx.restoreGState()
    }
}
