import AppKit
import CoreGraphics

final class WeatherOverlayWindow: NSPanel {
    let canvasView: WeatherCanvasView
    let targetScreen: NSScreen

    init(screen: NSScreen, state: WeatherState, sharedTown: MiniTownEngine? = nil, isTownOwner: Bool = true, townOffsetX: CGFloat = 0) {
        self.targetScreen = screen
        self.canvasView = WeatherCanvasView(
            frame: CGRect(origin: .zero, size: screen.frame.size),
            screen: screen,
            state: state,
            sharedTown: sharedTown,
            isTownOwner: isTownOwner,
            townOffsetX: townOffsetX
        )

        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.ignoresMouseEvents = true
        self.isReleasedWhenClosed = false
        self.hidesOnDeactivate = false
        self.isFloatingPanel = true
        self.becomesKeyOnlyIfNeeded = true

        // Float above all normal & floating app windows, right below the macOS menu bar
        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) - 1)
        self.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]

        self.contentView = canvasView
        self.setFrame(screen.frame, display: true)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class WeatherCanvasView: NSView {
    private let screen: NSScreen?
    private let state: WeatherState
    let engine = WeatherEngine()
    private let windowTracker = WindowTracker()

    private var renderTimer: Timer?
    private var loopFPS: Int = 30
    private var wasFullscreenCleared = false
    private var needsFullClearOnce = true
    private var effectiveLite: Bool {
        state.lightModeEnabled || ProcessInfo.processInfo.isLowPowerModeEnabled
    }
    private var lastFrameTime: CFTimeInterval = CACurrentMediaTime()
    private var lastWindowScanTime: CFTimeInterval = 0
    private var lastFullscreenScanTime: CFTimeInterval = 0
    private var isFullscreenHidden: Bool = false
    private var fullscreenVisibility: CGFloat = 1.0
    private var snowSprite: CGImage?

    init(frame frameRect: NSRect, screen: NSScreen, state: WeatherState, sharedTown: MiniTownEngine? = nil, isTownOwner: Bool = true, townOffsetX: CGFloat = 0) {
        self.screen = screen
        self.state = state
        super.init(frame: frameRect)

        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
        if let sharedTown {
            engine.town = sharedTown
            engine.managesOwnTownSize = false
        }
        engine.isTownOwner = isTownOwner
        engine.townOffsetX = townOffsetX
        engine.resize(to: frameRect.size)
        snowSprite = Self.makeSnowSprite()
        startLoop()
    }

    init(offscreenFrame frameRect: NSRect, state: WeatherState) {
        self.screen = nil
        self.state = state
        super.init(frame: frameRect)

        engine.resize(to: frameRect.size)
        snowSprite = Self.makeSnowSprite()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        renderTimer?.invalidate()
    }

    override var isOpaque: Bool { false }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        engine.resize(to: newSize)
    }

    func triggerLightning() {
        engine.triggerLightning()
    }

    func triggerMeteor() {
        engine.triggerMeteor()
    }

    func clearSnow() {
        engine.clearSnow()
    }

    func stopLoop() {
        renderTimer?.invalidate()
        renderTimer = nil
    }

    func startLoopIfNeeded() {
        if renderTimer == nil {
            startLoop()
        }
    }

    private func isTownOnlyFrame() -> Bool {
        state.weather == .off
            && engine.rainDrops.isEmpty
            && engine.splashes.isEmpty
            && engine.snowFlakes.isEmpty
            && engine.seasonalParticles.isEmpty
            && engine.fireflies.isEmpty
            && engine.twinkleStars.isEmpty
            && engine.meteors.isEmpty
            && engine.lightningBolts.isEmpty
            && engine.glassDrops.isEmpty
            && engine.shoveledSnowClumps.isEmpty
            && engine.flashAlpha <= 0.005
            && !engine.umbrella.isActive
            && engine.umbrellaSurfaceDrops.isEmpty
            && engine.umbrellaDrips.isEmpty
    }

    private func desiredFPS() -> Int {
        if fullscreenVisibility <= 0.005 { return 4 }
        if effectiveLite { return 24 }
        return isTownOnlyFrame() ? 30 : 45
    }

    private func startLoop() {
        lastFrameTime = CACurrentMediaTime()
        loopFPS = desiredFPS()
        let interval = 1.0 / Double(loopFPS)
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }
        timer.tolerance = interval * 0.15
        RunLoop.main.add(timer, forMode: .common)
        renderTimer = timer
    }

    @MainActor
    private func tick() {
        guard let screen = screen else { return }
        let now = CACurrentMediaTime()
        let dt = min(0.1, CGFloat(now - lastFrameTime))
        lastFrameTime = now

        let snapshot = WeatherSettingsSnapshot(
            weather: state.weather,
            intensity: CGFloat(state.intensity),
            wind: CGFloat(state.wind),
            opacity: CGFloat(state.opacity),
            windowInteractionEnabled: state.windowInteractionEnabled,
            mouseInteractionEnabled: state.mouseInteractionEnabled,
            umbrellaEnabled: state.umbrellaEnabled,
            glassDropsEnabled: state.glassDropsEnabled,
            townEnabled: state.townEnabled,
            townTheme: state.townTheme,
            townTimeMode: state.townTimeMode,
            snowAccumulationEnabled: true,
            lite: effectiveLite,
            celestialEnabled: state.townCelestialEnabled
        )

        // Check fullscreen auto-hide (~2Hz)
        if state.hideInFullscreen {
            if (now - lastFullscreenScanTime) >= 0.5 {
                lastFullscreenScanTime = now
                isFullscreenHidden = windowTracker.isFullscreenAppActive(on: screen)
            }
        } else {
            isFullscreenHidden = false
        }
        let targetVis: CGFloat = isFullscreenHidden ? 0.0 : 1.0
        fullscreenVisibility += (targetVis - fullscreenVisibility) * min(1.0, dt * 4.5)

        // フルスクリーンアプリの裏で完全に非表示の間は描画・物理更新をスキップして負荷ゼロ近くへ
        if fullscreenVisibility <= 0.005 {
            if !wasFullscreenCleared {
                wasFullscreenCleared = true
                needsDisplay = true
            }
            if desiredFPS() != loopFPS {
                stopLoop()
                startLoop()
            }
            return
        }
        wasFullscreenCleared = false

        // 状況（軽量モード・街のみ表示・天気演出中）に応じてフレームレートを自動調整
        if desiredFPS() != loopFPS {
            stopLoop()
            startLoop()
            return
        }

        // Periodically scan other windows' visible top edges (天気がオフの時は WindowServer スキャンを省略)
        let needsWindowSurfaces = snapshot.windowInteractionEnabled && state.weather != .off
        if needsWindowSurfaces && (now - lastWindowScanTime) >= (snapshot.lite ? 0.5 : 0.25) {
            lastWindowScanTime = now
            let surfaces = windowTracker.visibleTopSurfaces(for: screen)
            engine.updateSurfaces(surfaces)
        } else if !needsWindowSurfaces && !engine.currentSurfaces.isEmpty {
            engine.updateSurfaces([])
        }

        // Update mouse position in local coordinates
        if snapshot.mouseInteractionEnabled || snapshot.umbrellaEnabled {
            let globalMouse = NSEvent.mouseLocation
            if screen.frame.contains(globalMouse) {
                let local = CGPoint(
                    x: globalMouse.x - screen.frame.origin.x,
                    y: globalMouse.y - screen.frame.origin.y
                )
                engine.updateMouse(localPoint: local, dt: dt)
            } else {
                engine.updateMouse(localPoint: nil, dt: dt)
            }
        } else {
            engine.updateMouse(localPoint: nil, dt: dt)
        }

        engine.step(dt: dt, settings: snapshot)

        // 街だけ表示中は画面下部の帯（最大 295pt）のみ部分再描画してピクセル転送量を大幅削減
        if isTownOnlyFrame() {
            if needsFullClearOnce {
                needsFullClearOnce = false
                needsDisplay = true
            } else {
                let bandH = min(bounds.height, 295)
                setNeedsDisplay(CGRect(x: 0, y: 0, width: bounds.width, height: bandH))
            }
        } else {
            needsFullClearOnce = true
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(dirtyRect)
        let globalOpacity = CGFloat(state.opacity) * fullscreenVisibility
        guard globalOpacity > 0.01 else { return }
        renderOverlay(in: ctx, rect: bounds, globalOpacity: globalOpacity)
    }

    func renderOverlay(in ctx: CGContext, rect: CGRect, globalOpacity: CGFloat) {
        guard globalOpacity > 0.01 else { return }

        // 1. Lightning screen flash
        if engine.flashAlpha > 0.005 {
            ctx.setFillColor(NSColor(calibratedRed: 0.88, green: 0.94, blue: 1.0, alpha: engine.flashAlpha * globalOpacity).cgColor)
            ctx.fill(rect)
        }

        // 2. Blizzard subtle atmospheric haze
        if state.weather == .blizzard {
            let hazeAlpha = CGFloat(state.intensity) * 0.08 * globalOpacity
            ctx.setFillColor(NSColor(calibratedWhite: 0.95, alpha: hazeAlpha).cgColor)
            ctx.fill(rect)
        }

        // 3. Lightning bolts & meteors/stars
        if !engine.twinkleStars.isEmpty || !engine.meteors.isEmpty {
            drawStarsAndMeteors(in: ctx, globalOpacity: globalOpacity)
        }
        if !engine.lightningBolts.isEmpty {
            drawLightning(in: ctx, globalOpacity: globalOpacity)
        }

        // 3.5. Bottom miniature town & pedestrians (supports multi-display continuous world)
        if state.townEnabled {
            let offsetX = engine.townOffsetX
            engine.town.draw(
                in: ctx,
                globalOpacity: globalOpacity,
                weather: state.weather,
                timeMode: state.townTimeMode,
                viewportOffsetX: offsetX,
                viewportWidth: rect.width,
                groundSnowHeight: { [weak engine] worldX in
                    guard let engine else { return 0 }
                    return engine.groundSnowHeight(at: worldX - offsetX)
                }
            )
        }

        // 4. Rain drops
        if !engine.rainDrops.isEmpty {
            drawRain(in: ctx, globalOpacity: globalOpacity)
        }

        // 5. Rain splashes
        if !engine.splashes.isEmpty {
            drawSplashes(in: ctx, globalOpacity: globalOpacity)
        }

        // 6. Snow flakes, seasonal petals/leaves, and fireflies
        if !engine.snowFlakes.isEmpty {
            drawSnowFlakes(in: ctx, globalOpacity: globalOpacity)
        }
        if !engine.seasonalParticles.isEmpty {
            drawSeasonalParticles(in: ctx, globalOpacity: globalOpacity)
        }
        if !engine.fireflies.isEmpty {
            drawFireflies(in: ctx, globalOpacity: globalOpacity)
        }

        // 7. Window top-edge snow accumulation
        drawWindowSnow(in: ctx, globalOpacity: globalOpacity)

        // 8. Ground snow accumulation & shoveled snow clumps
        drawGroundSnow(in: ctx, globalOpacity: globalOpacity)
        if !engine.shoveledSnowClumps.isEmpty {
            drawShoveledSnowClumps(in: ctx, globalOpacity: globalOpacity)
        }

        // 9. Mouse umbrella & water droplets sliding/dripping from it
        if engine.umbrella.isActive {
            drawUmbrella(in: ctx, globalOpacity: globalOpacity)
        }
        if !engine.umbrellaSurfaceDrops.isEmpty || !engine.umbrellaDrips.isEmpty {
            drawUmbrellaWater(in: ctx, globalOpacity: globalOpacity)
        }

        // 10. Foreground window glass droplets
        if !engine.glassDrops.isEmpty {
            drawGlassDrops(in: ctx, globalOpacity: globalOpacity)
        }
    }

    // MARK: - Drawing Helpers

    private func drawRain(in ctx: CGContext, globalOpacity: CGFloat) {
        ctx.saveGState()
        ctx.setLineCap(.round)

        // 200本超の雨粒を3段階の奥行きバケットにまとめ、strokePath を 3 回に集約
        let paths = [CGMutablePath(), CGMutablePath(), CGMutablePath()]
        for drop in engine.rainDrops {
            let speed = hypot(drop.vx, drop.vy)
            guard speed > 1 else { continue }
            let inv = drop.length / speed
            let x1 = drop.x
            let y1 = drop.y
            let x2 = x1 - drop.vx * inv
            let y2 = y1 - drop.vy * inv
            let bucket = drop.alpha < 0.34 ? 0 : (drop.alpha < 0.56 ? 1 : 2)
            paths[bucket].move(to: CGPoint(x: x1, y: y1))
            paths[bucket].addLine(to: CGPoint(x: x2, y: y2))
        }

        let bucketAlphas: [CGFloat] = [0.26, 0.46, 0.72]
        let bucketWidths: [CGFloat] = [0.95, 1.25, 1.6]
        for idx in 0..<3 where !paths[idx].isEmpty {
            ctx.setStrokeColor(CGColor(srgbRed: 0.78, green: 0.89, blue: 1.0, alpha: bucketAlphas[idx] * globalOpacity))
            ctx.setLineWidth(bucketWidths[idx])
            ctx.addPath(paths[idx])
            ctx.strokePath()
        }

        ctx.restoreGState()
    }

    private func drawSplashes(in ctx: CGContext, globalOpacity: CGFloat) {
        ctx.saveGState()
        for p in engine.splashes {
            let t = 1.0 - (p.life / p.maxLife)
            let alpha = t * 0.65 * globalOpacity
            ctx.setFillColor(NSColor(calibratedRed: 0.84, green: 0.93, blue: 1.0, alpha: alpha).cgColor)
            let r = p.radius * (0.5 + 0.5 * t)
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        }
        ctx.restoreGState()
    }

    private func drawSnowFlakes(in ctx: CGContext, globalOpacity: CGFloat) {
        ctx.saveGState()
        if let sprite = snowSprite {
            for flake in engine.snowFlakes {
                let r = flake.radius * 1.45
                ctx.setAlpha(flake.alpha * globalOpacity)
                ctx.draw(sprite, in: CGRect(x: flake.x - r, y: flake.y - r, width: r * 2, height: r * 2))
            }
        } else {
            for flake in engine.snowFlakes {
                ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: flake.alpha * globalOpacity).cgColor)
                let r = flake.radius
                ctx.fillEllipse(in: CGRect(x: flake.x - r, y: flake.y - r, width: r * 2, height: r * 2))
            }
        }
        ctx.restoreGState()
    }

    private func drawGroundSnow(in ctx: CGContext, globalOpacity: CGFloat) {
        let heights = engine.groundSnow
        guard heights.count > 1 else { return }

        var maxH: CGFloat = 0
        for h in heights { if h > maxH { maxH = h } }
        guard maxH > 0.4 else { return }

        ctx.saveGState()
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: 0, y: heights[0]))

        let bw = engine.groundBucketWidth
        for i in 1..<heights.count {
            let prevX = CGFloat(i - 1) * bw
            let currX = CGFloat(i) * bw
            let midX = (prevX + currX) * 0.5
            let midY = (heights[i - 1] + heights[i]) * 0.5
            path.addQuadCurve(to: CGPoint(x: midX, y: midY), control: CGPoint(x: prevX, y: heights[i - 1]))
        }
        let lastX = CGFloat(heights.count - 1) * bw
        path.addLine(to: CGPoint(x: lastX, y: heights[heights.count - 1]))
        path.addLine(to: CGPoint(x: lastX, y: 0))
        path.closeSubpath()

        ctx.addPath(path)
        ctx.setFillColor(NSColor(calibratedRed: 0.94, green: 0.97, blue: 1.0, alpha: 0.88 * globalOpacity).cgColor)
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func drawShoveledSnowClumps(in ctx: CGContext, globalOpacity: CGFloat) {
        ctx.saveGState()
        for c in engine.shoveledSnowClumps {
            let fade = max(0, 1.0 - (c.life / c.maxLife))
            ctx.setFillColor(NSColor(calibratedRed: 0.95, green: 0.98, blue: 1.0, alpha: fade * 0.92 * globalOpacity).cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - c.radius, y: c.y - c.radius, width: c.radius * 2, height: c.radius * 2))
        }
        ctx.restoreGState()
    }

    private func drawWindowSnow(in ctx: CGContext, globalOpacity: CGFloat) {
        guard !engine.currentSurfaces.isEmpty else { return }

        ctx.saveGState()
        let fillColor = NSColor(calibratedRed: 0.95, green: 0.98, blue: 1.0, alpha: 0.9 * globalOpacity).cgColor
        ctx.setFillColor(fillColor)

        for surface in engine.currentSurfaces {
            guard let bank = engine.windowSnowBanks[surface.windowID] else { continue }
            let bw = bank.bucketWidth
            let baseX = surface.frame.minX
            let baseY = surface.topY

            for seg in surface.segments {
                let startIdx = max(0, Int(floor((seg.lowerBound - baseX) / bw)))
                let endIdx = min(bank.heights.count - 1, Int(ceil((seg.upperBound - baseX) / bw)))
                guard endIdx > startIdx else { continue }

                var segMax: CGFloat = 0
                for idx in startIdx...endIdx {
                    if bank.heights[idx] > segMax { segMax = bank.heights[idx] }
                }
                guard segMax > 0.35 else { continue }

                let path = CGMutablePath()
                let firstX = max(seg.lowerBound, baseX + CGFloat(startIdx) * bw)
                path.move(to: CGPoint(x: firstX, y: baseY - 1))

                for idx in startIdx...endIdx {
                    let x = min(seg.upperBound, max(seg.lowerBound, baseX + CGFloat(idx) * bw))
                    // Taper slightly at the very ends of a visible segment for a soft rounded pillow look
                    let edgeTaper: CGFloat = (idx == startIdx || idx == endIdx) ? 0.25 : 1.0
                    let y = baseY + bank.heights[idx] * edgeTaper
                    path.addLine(to: CGPoint(x: x, y: y))
                }

                let lastX = min(seg.upperBound, baseX + CGFloat(endIdx) * bw)
                path.addLine(to: CGPoint(x: lastX, y: baseY - 1))
                path.closeSubpath()

                ctx.addPath(path)
                ctx.fillPath()
            }
        }

        ctx.restoreGState()
    }

    private func drawLightning(in ctx: CGContext, globalOpacity: CGFloat) {
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for bolt in engine.lightningBolts {
            let fade = max(0, 1.0 - (bolt.life / bolt.maxLife))
            let alpha = fade * globalOpacity

            // Outer blue glow
            ctx.setStrokeColor(NSColor(calibratedRed: 0.55, green: 0.78, blue: 1.0, alpha: alpha * 0.45).cgColor)
            ctx.setLineWidth(8.0)
            strokePolyline(bolt.mainPath, in: ctx)

            // Bright white core
            ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: alpha * 0.95).cgColor)
            ctx.setLineWidth(2.4)
            strokePolyline(bolt.mainPath, in: ctx)

            // Branches
            for branch in bolt.branches {
                ctx.setStrokeColor(NSColor(calibratedRed: 0.65, green: 0.85, blue: 1.0, alpha: alpha * 0.35).cgColor)
                ctx.setLineWidth(4.0)
                strokePolyline(branch, in: ctx)

                ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: alpha * 0.8).cgColor)
                ctx.setLineWidth(1.2)
                strokePolyline(branch, in: ctx)
            }
        }

        ctx.restoreGState()
    }

    private func drawUmbrella(in ctx: CGContext, globalOpacity: CGFloat) {
        let u = engine.umbrella
        let r = u.radius
        let alpha = min(1.0, globalOpacity + 0.1)

        ctx.saveGState()
        ctx.translateBy(x: u.position.x, y: u.position.y)
        ctx.rotate(by: u.tilt)

        // 1. Shaft & J-handle (drawn first so canopy sits naturally over the upper shaft)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.86, alpha: 0.65 * alpha).cgColor)
        ctx.setLineWidth(2.0)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 0, y: r + 7))   // Ferrule tip above canopy
        ctx.addLine(to: CGPoint(x: 0, y: -32))  // Shaft down to cursor
        ctx.strokePath()

        // J-curve handle
        ctx.setStrokeColor(NSColor(calibratedRed: 0.90, green: 0.94, blue: 0.98, alpha: 0.78 * alpha).cgColor)
        ctx.setLineWidth(2.8)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 0, y: -26))
        ctx.addLine(to: CGPoint(x: 0, y: -34))
        ctx.addArc(center: CGPoint(x: -5.5, y: -34), radius: 5.5, startAngle: 0, endAngle: -.pi, clockwise: true)
        ctx.strokePath()

        // 2. Clear vinyl canopy dome with subtle scalloped bottom edge
        let canopyPath = CGMutablePath()
        canopyPath.addArc(center: .zero, radius: r, startAngle: 0, endAngle: .pi, clockwise: false)
        // Three gentle inward scallops along the bottom rim
        let segW = (r * 2) / 3.0
        canopyPath.addQuadCurve(to: CGPoint(x: -r + segW, y: 0), control: CGPoint(x: -r + segW * 0.5, y: 5.5))
        canopyPath.addQuadCurve(to: CGPoint(x: -r + segW * 2, y: 0), control: CGPoint(x: 0, y: 6.5))
        canopyPath.addQuadCurve(to: CGPoint(x: r, y: 0), control: CGPoint(x: r - segW * 0.5, y: 5.5))
        canopyPath.closeSubpath()

        // Subtle translucent vinyl fill
        ctx.saveGState()
        ctx.addPath(canopyPath)
        ctx.clip()

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let gradColors = [
            NSColor(calibratedRed: 0.88, green: 0.95, blue: 1.0, alpha: 0.26 * alpha).cgColor,
            NSColor(calibratedRed: 0.72, green: 0.86, blue: 0.98, alpha: 0.14 * alpha).cgColor,
            NSColor(calibratedRed: 0.65, green: 0.80, blue: 0.95, alpha: 0.22 * alpha).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: [0.0, 0.55, 1.0]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: -r * 0.3, y: r),
                end: CGPoint(x: r * 0.3, y: 0),
                options: []
            )
        }
        ctx.restoreGState()

        // 3. Internal umbrella ribs
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.95, alpha: 0.34 * alpha).cgColor)
        ctx.setLineWidth(1.0)
        let ribEnds: [CGFloat] = [-r + segW, -r + segW * 2]
        for endX in ribEnds {
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 0, y: r))
            ctx.addQuadCurve(to: CGPoint(x: endX, y: 0), control: CGPoint(x: endX * 0.85, y: r * 0.62))
            ctx.strokePath()
        }

        // 4. Glossy vinyl highlight arc on upper-left
        ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.42 * alpha).cgColor)
        ctx.setLineWidth(2.2)
        ctx.beginPath()
        ctx.addArc(center: .zero, radius: r - 4.5, startAngle: .pi * 0.56, endAngle: .pi * 0.84, clockwise: false)
        ctx.strokePath()

        // 5. Crisp canopy outline
        ctx.addPath(canopyPath)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.85, green: 0.94, blue: 1.0, alpha: 0.68 * alpha).cgColor)
        ctx.setLineWidth(1.3)
        ctx.strokePath()

        ctx.restoreGState()
    }

    private func drawUmbrellaWater(in ctx: CGContext, globalOpacity: CGFloat) {
        ctx.saveGState()

        // 1. Droplets sliding along the canopy surface
        for drop in engine.umbrellaSurfaceDrops {
            let p = engine.umbrellaWorldPoint(forLocalAngle: drop.angle, radiusOffset: 0.8)
            let r = drop.radius
            let a = drop.alpha * globalOpacity

            // Water bead body
            ctx.setFillColor(NSColor(calibratedRed: 0.80, green: 0.92, blue: 1.0, alpha: a * 0.85).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))

            // Tiny specular highlight dot
            let hr = max(0.5, r * 0.38)
            ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: a).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - r * 0.4, y: p.y + r * 0.15, width: hr * 2, height: hr * 2))
        }

        // 2. Drips falling off the umbrella rim (elongated teardrop streaks)
        ctx.setLineCap(.round)
        for drip in engine.umbrellaDrips {
            let fade = max(0, 1.0 - (drip.life / drip.maxLife))
            let a = drip.alpha * fade * globalOpacity
            let speed = hypot(drip.vx, drip.vy)
            let tailLen = min(14.0, max(2.5, speed * 0.018))

            if speed > 1 {
                let nx = drip.vx / speed
                let ny = drip.vy / speed
                ctx.setStrokeColor(NSColor(calibratedRed: 0.82, green: 0.93, blue: 1.0, alpha: a * 0.78).cgColor)
                ctx.setLineWidth(drip.radius * 1.15)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: drip.x, y: drip.y))
                ctx.addLine(to: CGPoint(x: drip.x - nx * tailLen, y: drip.y - ny * tailLen))
                ctx.strokePath()
            }

            // Rounded drip head
            let r = drip.radius
            ctx.setFillColor(NSColor(calibratedRed: 0.90, green: 0.97, blue: 1.0, alpha: a * 0.95).cgColor)
            ctx.fillEllipse(in: CGRect(x: drip.x - r, y: drip.y - r, width: r * 2, height: r * 2))
        }

        ctx.restoreGState()
    }

    private func drawSeasonalParticles(in ctx: CGContext, globalOpacity: CGFloat) {
        let sakuraColors: [NSColor] = [
            NSColor(calibratedRed: 1.0, green: 0.80, blue: 0.87, alpha: 1.0),
            NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.92, alpha: 1.0),
            NSColor(calibratedRed: 0.98, green: 0.72, blue: 0.82, alpha: 1.0),
            NSColor(calibratedRed: 1.0, green: 0.93, blue: 0.96, alpha: 1.0)
        ]
        let autumnColors: [NSColor] = [
            NSColor(calibratedRed: 0.88, green: 0.24, blue: 0.16, alpha: 1.0),
            NSColor(calibratedRed: 0.95, green: 0.48, blue: 0.14, alpha: 1.0),
            NSColor(calibratedRed: 0.96, green: 0.72, blue: 0.16, alpha: 1.0),
            NSColor(calibratedRed: 0.74, green: 0.20, blue: 0.14, alpha: 1.0)
        ]

        ctx.saveGState()
        for p in engine.seasonalParticles {
            let color = (p.kind == .sakura ? sakuraColors : autumnColors)[p.colorIndex % 4]
            let flipScale = max(0.28, abs(cos(p.flipPhase)))

            ctx.saveGState()
            ctx.translateBy(x: p.x, y: p.y)
            ctx.rotate(by: p.angle)
            ctx.scaleBy(x: 1.0, y: flipScale)
            ctx.setFillColor(color.withAlphaComponent(p.alpha * globalOpacity).cgColor)

            let s = p.size
            let path = CGMutablePath()
            if p.kind == .sakura {
                // Soft notched sakura petal shape
                path.move(to: CGPoint(x: 0, y: -s * 0.55))
                path.addQuadCurve(to: CGPoint(x: s * 0.22, y: s * 0.55), control: CGPoint(x: s * 0.75, y: 0))
                path.addLine(to: CGPoint(x: 0, y: s * 0.34))
                path.addLine(to: CGPoint(x: -s * 0.22, y: s * 0.55))
                path.addQuadCurve(to: CGPoint(x: 0, y: -s * 0.55), control: CGPoint(x: -s * 0.75, y: 0))
                path.closeSubpath()
            } else {
                // Pointed autumn leaf silhouette
                path.move(to: CGPoint(x: 0, y: -s * 0.7))
                path.addQuadCurve(to: CGPoint(x: 0, y: s * 0.7), control: CGPoint(x: s * 0.7, y: 0))
                path.addQuadCurve(to: CGPoint(x: 0, y: -s * 0.7), control: CGPoint(x: -s * 0.7, y: 0))
                path.closeSubpath()
            }
            ctx.addPath(path)
            ctx.fillPath()
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    private func drawFireflies(in ctx: CGContext, globalOpacity: CGFloat) {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        ctx.saveGState()

        for f in engine.fireflies {
            // Smooth pulsing glow (0.15 ... 1.0)
            let pulse = 0.15 + 0.85 * pow((sin(f.glowPhase) + 1.0) * 0.5, 2.0)
            let alpha = pulse * globalOpacity
            let center = CGPoint(x: f.x, y: f.y)
            let outerR = f.radius * (3.2 + pulse * 2.4)

            let glowColors = [
                NSColor(calibratedHue: f.hue, saturation: 0.75, brightness: 1.0, alpha: 0.72 * alpha).cgColor,
                NSColor(calibratedHue: f.hue, saturation: 0.85, brightness: 0.95, alpha: 0.22 * alpha).cgColor,
                NSColor(calibratedHue: f.hue, saturation: 0.9, brightness: 0.9, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.45, 1.0]) {
                ctx.drawRadialGradient(
                    grad,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: outerR,
                    options: []
                )
            }

            // Bright core
            let cr = f.radius * 0.75
            ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 1.0, blue: 0.82, alpha: 0.95 * alpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: f.x - cr, y: f.y - cr, width: cr * 2, height: cr * 2))
        }

        ctx.restoreGState()
    }

    private func drawStarsAndMeteors(in ctx: CGContext, globalOpacity: CGFloat) {
        ctx.saveGState()

        // Twinkling stars
        for s in engine.twinkleStars {
            let twinkle = 0.25 + 0.75 * ((sin(s.phase) + 1.0) * 0.5)
            let a = twinkle * 0.65 * globalOpacity
            ctx.setFillColor(NSColor(calibratedRed: 0.92, green: 0.96, blue: 1.0, alpha: a).cgColor)
            ctx.fillEllipse(in: CGRect(x: s.x - s.radius, y: s.y - s.radius, width: s.radius * 2, height: s.radius * 2))
        }

        // Shooting meteors
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        ctx.setLineCap(.round)
        for m in engine.meteors {
            let progress = m.life / m.maxLife
            let fade = sin(min(1.0, progress) * .pi)
            let alpha = fade * globalOpacity
            let speed = hypot(m.vx, m.vy)
            guard speed > 1 else { continue }
            let nx = m.vx / speed
            let ny = m.vy / speed

            let head = CGPoint(x: m.x, y: m.y)
            let tail = CGPoint(x: m.x - nx * m.length, y: m.y - ny * m.length)

            // Draw glowing tail gradient along path
            ctx.saveGState()
            let tailPath = CGMutablePath()
            tailPath.move(to: head)
            tailPath.addLine(to: tail)
            let stroked = tailPath.copy(strokingWithWidth: 2.4, lineCap: .round, lineJoin: .round, miterLimit: 2)
            ctx.addPath(stroked)
            ctx.clip()

            let colors = [
                NSColor(calibratedWhite: 1.0, alpha: 0.95 * alpha).cgColor,
                NSColor(calibratedRed: 0.72, green: 0.88, blue: 1.0, alpha: 0.45 * alpha).cgColor,
                NSColor(calibratedRed: 0.65, green: 0.82, blue: 1.0, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.35, 1.0]) {
                ctx.drawLinearGradient(grad, start: head, end: tail, options: [])
            }
            ctx.restoreGState()

            // Bright meteor head star
            let hr: CGFloat = 2.6
            ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.98 * alpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: head.x - hr, y: head.y - hr, width: hr * 2, height: hr * 2))
        }

        ctx.restoreGState()
    }

    private func drawGlassDrops(in ctx: CGContext, globalOpacity: CGFloat) {
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for d in engine.glassDrops {
            let a = d.alpha * globalOpacity
            guard a > 0.01 else { continue }

            // Subtle wet trail behind sliding droplet
            if d.trail.count >= 2 {
                ctx.setStrokeColor(NSColor(calibratedRed: 0.84, green: 0.93, blue: 1.0, alpha: a * 0.24).cgColor)
                ctx.setLineWidth(max(1.0, d.radius * 0.55))
                ctx.beginPath()
                ctx.move(to: d.trail[0])
                for pt in d.trail.dropFirst() {
                    ctx.addLine(to: pt)
                }
                ctx.addLine(to: CGPoint(x: d.x, y: d.y))
                ctx.strokePath()
            }

            // Glassy water bead body
            let rx = d.radius
            let ry = d.isSliding ? d.radius * 1.32 : d.radius * 1.08
            let beadRect = CGRect(x: d.x - rx, y: d.y - ry, width: rx * 2, height: ry * 2)

            ctx.setFillColor(NSColor(calibratedRed: 0.80, green: 0.91, blue: 1.0, alpha: a * 0.28).cgColor)
            ctx.fillEllipse(in: beadRect)

            // Crisp translucent rim
            ctx.setStrokeColor(NSColor(calibratedRed: 0.88, green: 0.96, blue: 1.0, alpha: a * 0.62).cgColor)
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: beadRect)

            // Specular highlight dot
            let hr = max(0.6, d.radius * 0.34)
            ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: a * 0.9).cgColor)
            ctx.fillEllipse(in: CGRect(x: d.x - rx * 0.42, y: d.y + ry * 0.15, width: hr * 2, height: hr * 2))
        }

        ctx.restoreGState()
    }

    private func strokePolyline(_ points: [CGPoint], in ctx: CGContext) {
        guard points.count >= 2 else { return }
        ctx.beginPath()
        ctx.move(to: points[0])
        for p in points.dropFirst() {
            ctx.addLine(to: p)
        }
        ctx.strokePath()
    }

    private static func makeSnowSprite() -> CGImage? {
        let dim = 32
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: dim,
            height: dim,
            bitsPerComponent: 8,
            bytesPerRow: dim * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let colors = [
            NSColor(calibratedWhite: 1.0, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.94, green: 0.97, blue: 1.0, alpha: 0.82).cgColor,
            NSColor(calibratedRed: 0.90, green: 0.95, blue: 1.0, alpha: 0.0).cgColor
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.45, 1.0]

        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) else {
            return nil
        }

        let center = CGPoint(x: CGFloat(dim) / 2, y: CGFloat(dim) / 2)
        ctx.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: CGFloat(dim) / 2,
            options: []
        )
        return ctx.makeImage()
    }
}
