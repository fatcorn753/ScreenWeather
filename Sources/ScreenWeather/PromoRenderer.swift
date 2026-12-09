import AppKit
import AVFoundation
import CoreGraphics
import CoreVideo

@MainActor
enum PromoRenderer {
    private static let outW = 1920
    private static let outH = 1080
    private static let fps: Int32 = 60
    private static let logicalSize = CGSize(width: 1440, height: 810)
    private static let duration: CGFloat = 50.0

    static func render(outputPath: String, previewDir: String? = nil) {
        let outURL = URL(fileURLWithPath: outputPath)
        let tempVideoURL = outURL.deletingPathExtension().appendingPathExtension("video.mp4")
        let tempAudioURL = outURL.deletingPathExtension().appendingPathExtension("bgm.m4a")
        try? FileManager.default.removeItem(at: outURL)
        try? FileManager.default.removeItem(at: tempVideoURL)
        try? FileManager.default.removeItem(at: tempAudioURL)
        try? FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        if let pDir = previewDir {
            try? FileManager.default.createDirectory(atPath: pDir, withIntermediateDirectories: true)
        }

        guard let writer = try? AVAssetWriter(outputURL: tempVideoURL, fileType: .mp4) else {
            fputs("PromoRenderer: failed to create AVAssetWriter\n", stderr)
            return
        }

        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: outW,
            AVVideoHeightKey: outH,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 12_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalKey: 60
            ]
        ]

        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        input.expectsMediaDataInRealTime = false

        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: outW,
            kCVPixelBufferHeightKey as String: outH,
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attrs)

        guard writer.canAdd(input) else {
            fputs("PromoRenderer: cannot add video input\n", stderr)
            return
        }
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        // Setup isolated state & canvas (never touches real UserDefaults)
        let state = WeatherState()
        state.isAppEnabled = true
        state.weather = .rain
        state.intensity = 0.54
        state.wind = 0.14
        state.opacity = 0.92
        state.windowInteractionEnabled = true
        state.mouseInteractionEnabled = true
        state.umbrellaEnabled = true
        state.glassDropsEnabled = true
        state.townEnabled = true
        state.townTheme = .residential
        state.townTimeMode = .world
        state.townCelestialEnabled = true
        state.lightModeEnabled = false

        let canvas = WeatherCanvasView(offscreenFrame: CGRect(origin: .zero, size: logicalSize), state: state)
        let engine = canvas.engine

        // Mock code-editor window (AppKit coords: bottom = 0, top = 810)
        let editorRect = CGRect(x: 245, y: 150, width: 950, height: 555)
        let mockSurface = WindowTopSurface(
            windowID: 101,
            segments: [editorRect.minX...editorRect.maxX],
            topY: editorRect.maxY,
            frame: editorRect
        )
        engine.updateSurfaces([mockSurface])
        engine.town.worldHour = 7.45

        let dt: CGFloat = 1.0 / CGFloat(fps)

        func currentSnapshot() -> WeatherSettingsSnapshot {
            WeatherSettingsSnapshot(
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
                lite: false,
                celestialEnabled: state.townCelestialEnabled
            )
        }

        // Pre-warm Act 1 (morning rain, active puddles & pedestrians)
        for _ in 0..<240 {
            engine.step(dt: dt, settings: currentSnapshot())
        }

        // Pick a walking pedestrian near center for Act 2 umbrella-sharing close-up
        var heroPersonID: UUID? = nil
        var flirterPersonID: UUID? = nil
        var switchedToNeon = false
        var stagedToutScene = false
        var stagedFlirtScene = false
        var stagedHotelScene = false
        var neonToutX: CGFloat = 520
        var neonHotelX: CGFloat = 920

        // Smoothed camera state
        var camZoom: CGFloat = 1.0
        var camCenter = CGPoint(x: logicalSize.width * 0.5, y: logicalSize.height * 0.5)
        var cursorPos: CGPoint? = nil
        var cursorAlpha: CGFloat = 0

        let totalFrames = Int(duration * CGFloat(fps))
        let previewFrames: Set<Int> = [120, 720, 1440, 2040, 2280, 2550, 2880]

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue

        print("Rendering ScreenWeather promo (\(outW)x\(outH) @ \(fps)fps, \(totalFrames) frames)...")

        for frameIdx in 0..<totalFrames {
            let t = CGFloat(frameIdx) * dt

            // --- Story Choreography ---
            var targetZoom: CGFloat = 1.0
            var targetCenter = CGPoint(x: logicalSize.width * 0.5, y: logicalSize.height * 0.5)
            var dipAlpha: CGFloat = 0
            var titleAlpha: CGFloat = 0
            var endCardAlpha: CGFloat = 0

            if t < 8.0 {
                // Act 1: Morning desk & gentle rain
                state.weather = .rain
                state.intensity = 0.54
                state.wind = 0.14
                state.umbrellaEnabled = false
                engine.town.worldHour = 7.45 + (t / 8.0) * 0.85

                let p = smoothstep(0, 8.0, t)
                targetZoom = 1.0 + 0.06 * p
                targetCenter = CGPoint(x: logicalSize.width * 0.5, y: logicalSize.height * 0.5 - 15 * p)

                // Minimalist opening title (no explanatory text)
                if t >= 0.7 && t <= 3.8 {
                    let fadeIn = smoothstep(0.7, 1.4, t)
                    let fadeOut = 1.0 - smoothstep(2.9, 3.8, t)
                    titleAlpha = fadeIn * fadeOut
                }
                cursorPos = nil
                cursorAlpha = max(0, cursorAlpha - dt * 3.0)
                engine.updateMouse(localPoint: nil, dt: dt)
            } else if t < 17.0 {
                // Act 2: Sharing the clear vinyl umbrella
                state.weather = .rain
                state.intensity = 0.62
                state.wind = 0.12
                engine.town.worldHour = 8.3 + ((t - 8.0) / 9.0) * 1.0

                // Lock onto a visible walking pedestrian near the center
                if heroPersonID == nil {
                    let candidates = engine.town.people.filter {
                        !$0.isOffDuty && !$0.isMergedIntoCouple && !$0.isRiding && !$0.isInShop
                            && $0.fade > 0.9 && $0.x > 340 && $0.x < 1100
                    }
                    heroPersonID = candidates.min(by: { abs($0.x - 720) < abs($1.x - 720) })?.id
                }
                let heroX = engine.town.people.first(where: { $0.id == heroPersonID })?.x ?? 720

                if t < 14.8 {
                    let zIn = smoothstep(8.0, 10.2, t)
                    targetZoom = 1.06 + 1.08 * zIn
                    targetCenter = CGPoint(x: heroX, y: 120 + (1.0 - zIn) * 260)

                    // Descend vinyl umbrella smoothly onto the pedestrian
                    state.umbrellaEnabled = true
                    let descend = smoothstep(8.6, 10.2, t)
                    let lift = smoothstep(13.8, 14.8, t)
                    let uX = heroX + sin(t * 1.4) * 3.0
                    let uY = 380 * (1.0 - descend) + 26 * descend + lift * 290
                    let pt = CGPoint(x: uX, y: uY)
                    cursorPos = pt
                    cursorAlpha = min(1, descend * 1.4) * (1.0 - lift)
                    engine.updateMouse(localPoint: pt, dt: dt)
                } else {
                    // Glide back out
                    let zOut = smoothstep(14.8, 17.0, t)
                    targetZoom = 2.14 - 1.08 * zOut
                    targetCenter = CGPoint(
                        x: heroX + (logicalSize.width * 0.5 - heroX) * zOut,
                        y: 120 + (logicalSize.height * 0.5 - 120) * zOut
                    )
                    state.umbrellaEnabled = false
                    cursorPos = nil
                    cursorAlpha = 0
                    engine.updateMouse(localPoint: nil, dt: dt)
                }
            } else if t < 28.0 {
                // Act 3: Dusk -> Night -> Snowfall & snow accumulating on the editor window
                state.umbrellaEnabled = false
                cursorPos = nil
                cursorAlpha = 0
                engine.updateMouse(localPoint: nil, dt: dt)

                let p = (t - 17.0) / 11.0
                if t < 18.2 {
                    state.weather = .rain
                    state.intensity = 0.25
                    engine.town.worldHour = 16.8 + ((t - 17.0) / 1.2) * 0.8
                } else {
                    state.weather = .snow
                    state.intensity = 0.78
                    state.wind = -0.10
                    engine.town.worldHour = 17.6 + ((t - 18.2) / 9.8) * 3.9 // 17:36 -> 21:30
                }

                // Wide shot to watch sunset & snow settling on the editor window, then slow glide into the snowy night town
                if t < 21.5 {
                    targetZoom = 1.02
                    targetCenter = CGPoint(x: logicalSize.width * 0.5, y: logicalSize.height * 0.5)
                } else if t < 26.8 {
                    let panT = smoothstep(21.5, 26.8, t)
                    let zIn = smoothstep(21.5, 23.0, t)
                    targetZoom = 1.02 + 0.72 * zIn
                    targetCenter = CGPoint(x: 520 + panT * 420, y: 150 + (1.0 - zIn) * 240)
                } else {
                    targetZoom = 1.74
                    targetCenter = CGPoint(x: 940, y: 150)
                }

                // Smooth crossfade dip into Act 4
                if t >= 27.2 {
                    dipAlpha = smoothstep(27.2, 28.0, t)
                }
                _ = p
            } else if t < 45.0 {
                // Act 4: The Other Night — Neon District (wide reveal -> tout -> blond flirter -> love hotel window story!)
                if !switchedToNeon {
                    switchedToNeon = true
                    engine.clearSnow()
                    state.townTheme = .neon
                    state.weather = .rain
                    state.intensity = 0.56
                    state.wind = 0.10
                    state.glassDropsEnabled = true
                    engine.town.worldHour = 21.8

                    // Step once to generate Neon District, then pre-warm 6s so puddles are full & leftover snow is gone
                    let snap = currentSnapshot()
                    engine.step(dt: dt, settings: snap)
                    for _ in 0..<360 {
                        engine.step(dt: dt, settings: snap)
                    }

                    flirterPersonID = engine.town.people.first(where: { $0.canFlirt })?.id
                    if let tout = engine.town.touts.first {
                        neonToutX = max(340, min(1100, tout.homeX))
                    }
                    if let hotel = engine.town.buildings.first(where: { $0.hasShop && $0.shopKind == .hotel }) {
                        neonHotelX = max(340, min(1100, hotel.x + hotel.width * 0.5))
                    }

                    // Reset camera cleanly for wide reveal
                    camZoom = 1.0
                    camCenter = CGPoint(x: logicalSize.width * 0.5, y: logicalSize.height * 0.5)
                }

                engine.town.worldHour = 21.8 + ((t - 28.0) / 17.0) * 1.4

                // 雨上がりにすることで水たまりのネオン反射を残しつつ傘をたたませ、キャッチ・ナンパ師・ホテルをはっきり映す
                if t >= 31.0 {
                    state.weather = .off
                    state.glassDropsEnabled = false
                }

                // 1. キャッチが実際に通行人へ声かけ（並走＆ペコペコ）する瞬間をステージング
                if !stagedToutScene && t >= 31.3 {
                    stagedToutScene = true
                    if let tx = engine.town.stageToutDemoPitch() {
                        neonToutX = max(330, min(1110, tx))
                    }
                }

                // 2. 金髪サングラスのナンパ師が実際に並走してナンパする瞬間をステージング
                if !stagedFlirtScene && t >= 35.3 {
                    stagedFlirtScene = true
                    if let fid = engine.town.stageFlirterDemoPickup() {
                        flirterPersonID = fid
                    }
                }

                // 3. ホテルへカメラが向かう直前にカップルを入室させ、カーテンが閉まってピンク窓で寄り添う瞬間を映す
                if !stagedHotelScene && t >= 38.8 {
                    stagedHotelScene = true
                    if let hx = engine.town.stageHotelDemoCheckIn() {
                        neonHotelX = max(330, min(1110, hx))
                    }
                }

                if t < 28.8 {
                    dipAlpha = 1.0 - smoothstep(28.0, 28.8, t)
                }

                let flirterX = engine.town.people.first(where: { $0.id == flirterPersonID })?.x ?? neonHotelX
                let clampedFlirtX = max(330, min(1110, flirterX))

                if t < 31.2 {
                    // Wide reveal of the rainy Neon District glowing beneath the working desktop
                    targetZoom = 1.0
                    targetCenter = CGPoint(x: logicalSize.width * 0.5, y: logicalSize.height * 0.5)
                } else if t < 35.2 {
                    // 1. Close-up on the street tout (キャッチ) actively pitching to a passerby
                    let zIn = smoothstep(31.2, 32.6, t)
                    let liveToutX = engine.town.touts.first?.x ?? neonToutX
                    let focusToutX = max(320, min(1120, liveToutX + 10))
                    targetZoom = 1.0 + 1.35 * zIn
                    targetCenter = CGPoint(
                        x: focusToutX,
                        y: 108 + (1.0 - zIn) * 295
                    )
                } else if t < 39.4 {
                    // 2. Smooth glide to track the flashy blond flirter (金髪サングラスのナンパ師) actively flirting
                    let trackBlend = smoothstep(35.2, 36.4, t)
                    let liveToutX = max(320, min(1120, (engine.town.touts.first?.x ?? neonToutX) + 10))
                    let focusX = liveToutX + (clampedFlirtX - liveToutX) * trackBlend
                    targetZoom = 2.35
                    targetCenter = CGPoint(x: focusX, y: 108)
                } else if t < 43.8 {
                    // 3. Glide to the Love Hotel: occupied pink lamp, neon arch & upper window couple cuddling behind curtains
                    let hotelBlend = smoothstep(39.4, 40.6, t)
                    let focusX = clampedFlirtX + (neonHotelX - clampedFlirtX) * hotelBlend
                    targetZoom = 2.40
                    targetCenter = CGPoint(x: focusX, y: 112)
                } else {
                    // Begin gentle pull-back
                    let zOut = smoothstep(43.8, 45.0, t)
                    targetZoom = 2.40 - 0.90 * zOut
                    targetCenter = CGPoint(
                        x: neonHotelX + (logicalSize.width * 0.5 - neonHotelX) * zOut,
                        y: 112 + (logicalSize.height * 0.5 - 112) * zOut
                    )
                }
            } else {
                // Act 5: Pull back to full working desktop & minimalist end card
                engine.town.worldHour = 23.2 + ((t - 45.0) / 5.0) * 0.3
                let zOut = smoothstep(45.0, 46.8, t)
                targetZoom = 1.50 - 0.50 * zOut
                targetCenter = CGPoint(x: logicalSize.width * 0.5, y: logicalSize.height * 0.5)

                endCardAlpha = smoothstep(46.2, 47.4, t)
                if t >= 49.0 {
                    dipAlpha = smoothstep(49.0, 50.0, t)
                }
            }

            // Smooth camera damping
            let camBlend = min(1.0, dt * 4.2)
            camZoom += (targetZoom - camZoom) * camBlend
            camCenter.x += (targetCenter.x - camCenter.x) * camBlend
            camCenter.y += (targetCenter.y - camCenter.y) * camBlend

            // Step real weather & town simulation
            engine.step(dt: dt, settings: currentSnapshot())

            // Wait until AVAssetWriterInput is ready
            while !input.isReadyForMoreMediaData {
                Thread.sleep(forTimeInterval: 0.002)
            }

            guard let pool = adaptor.pixelBufferPool else { continue }
            var pbOpt: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pbOpt)
            guard let pb = pbOpt else { continue }

            CVPixelBufferLockBaseAddress(pb, [])
            if let baseAddr = CVPixelBufferGetBaseAddress(pb),
               let ctx = CGContext(
                   data: baseAddr,
                   width: outW,
                   height: outH,
                   bitsPerComponent: 8,
                   bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                   space: colorSpace,
                   bitmapInfo: bitmapInfo
               ) {
                // Draw everything at crisp vector resolution with cinematic camera transform
                ctx.saveGState()
                let scaleToOut = CGFloat(outW) / logicalSize.width
                ctx.scaleBy(x: scaleToOut, y: scaleToOut)

                // Clamp camera center so viewport stays inside logicalSize
                let halfVisW = (logicalSize.width * 0.5) / camZoom
                let halfVisH = (logicalSize.height * 0.5) / camZoom
                let clampedX = max(halfVisW, min(logicalSize.width - halfVisW, camCenter.x))
                let clampedY = max(halfVisH, min(logicalSize.height - halfVisH, camCenter.y))

                ctx.translateBy(x: logicalSize.width * 0.5, y: logicalSize.height * 0.5)
                ctx.scaleBy(x: camZoom, y: camZoom)
                ctx.translateBy(x: -clampedX, y: -clampedY)

                // 1. Mock working desktop wallpaper + menu bar + code editor window
                drawMockDesktop(
                    in: ctx,
                    size: logicalSize,
                    editorRect: editorRect,
                    worldHour: engine.town.worldHour,
                    isNeon: state.townTheme == .neon,
                    time: t
                )

                // 2. Real ScreenWeather overlay (mini town, rain/snow, window snow, umbrella, glass drops)
                canvas.renderOverlay(in: ctx, rect: CGRect(origin: .zero, size: logicalSize), globalOpacity: CGFloat(state.opacity))

                // 3. Subtle macOS cursor when holding the vinyl umbrella
                if let cp = cursorPos, cursorAlpha > 0.02 {
                    drawCursor(at: cp, in: ctx, alpha: cursorAlpha)
                }

                ctx.restoreGState()

                // 4. Subtle cinema vignette (in screen space)
                ctx.saveGState()
                ctx.scaleBy(x: scaleToOut, y: scaleToOut)
                drawVignette(in: ctx, size: logicalSize)

                // 5. Minimalist opening title
                if titleAlpha > 0.01 {
                    drawMinimalTitle(text: "ScreenWeather", subtitle: nil, y: logicalSize.height * 0.80, in: ctx, size: logicalSize, alpha: titleAlpha)
                }

                // 6. Minimalist closing end card
                if endCardAlpha > 0.01 {
                    ctx.setFillColor(NSColor(calibratedRed: 0.03, green: 0.04, blue: 0.08, alpha: 0.58 * endCardAlpha).cgColor)
                    ctx.fill(CGRect(origin: .zero, size: logicalSize))
                    drawMinimalTitle(text: "ScreenWeather", subtitle: "FOR MACOS", y: logicalSize.height * 0.54, in: ctx, size: logicalSize, alpha: endCardAlpha)
                }

                // 7. Crossfade / fade-out dip
                if dipAlpha > 0.005 {
                    ctx.setFillColor(NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.06, alpha: dipAlpha).cgColor)
                    ctx.fill(CGRect(origin: .zero, size: logicalSize))
                }
                ctx.restoreGState()

                // Optional keyframe preview PNGs for visual verification
                if let pDir = previewDir, previewFrames.contains(frameIdx), let cgImg = ctx.makeImage() {
                    let rep = NSBitmapImageRep(cgImage: cgImg)
                    if let png = rep.representation(using: .png, properties: [:]) {
                        let pURL = URL(fileURLWithPath: pDir).appendingPathComponent(String(format: "frame_%04d.png", frameIdx))
                        try? png.write(to: pURL)
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(pb, [])

            let pts = CMTime(value: CMTimeValue(frameIdx), timescale: fps)
            adaptor.append(pb, withPresentationTime: pts)

            if frameIdx % 300 == 0 {
                let pct = Int(CGFloat(frameIdx) / CGFloat(totalFrames) * 100)
                print("  \(pct)% (\(frameIdx)/\(totalFrames))")
            }
        }

        input.markAsFinished()
        let sem = DispatchSemaphore(value: 0)
        writer.finishWriting {
            sem.signal()
        }
        sem.wait()

        if writer.status == .completed {
            print("Synthesizing & muxing synced Lo-fi / City Pop BGM...")
            let (bgmL, bgmR) = PromoAudio.generateStereoPCM(duration: Double(duration))
            if PromoAudio.writeM4A(left: bgmL, right: bgmR, to: tempAudioURL),
               PromoAudio.mux(videoURL: tempVideoURL, audioURL: tempAudioURL, outputURL: outURL) {
                try? FileManager.default.removeItem(at: tempVideoURL)
                try? FileManager.default.removeItem(at: tempAudioURL)
                print("Done! Saved promo video with BGM to: \(outputPath)")
            } else {
                // Fallback: move video-only file if muxing somehow failed
                try? FileManager.default.moveItem(at: tempVideoURL, to: outURL)
                fputs("PromoRenderer: audio mux failed, kept video-only MP4\n", stderr)
            }
        } else {
            fputs("PromoRenderer: finishWriting failed: \(writer.error?.localizedDescription ?? "unknown")\n", stderr)
        }
    }

    // MARK: - Mock Working macOS Desktop

    private static func drawMockDesktop(
        in ctx: CGContext,
        size: CGSize,
        editorRect: CGRect,
        worldHour: CGFloat,
        isNeon: Bool,
        time: CGFloat
    ) {
        let cs = CGColorSpaceCreateDeviceRGB()

        // Wallpaper gradient (shifts subtly with time of day & neon theme)
        let isNight = worldHour >= 19.0 || worldHour < 6.0
        let isSunset = worldHour >= 16.5 && worldHour < 19.0

        let topColor: NSColor
        let midColor: NSColor
        let botColor: NSColor
        if isNeon {
            topColor = NSColor(calibratedRed: 0.05, green: 0.05, blue: 0.12, alpha: 1.0)
            midColor = NSColor(calibratedRed: 0.09, green: 0.07, blue: 0.17, alpha: 1.0)
            botColor = NSColor(calibratedRed: 0.06, green: 0.05, blue: 0.12, alpha: 1.0)
        } else if isSunset {
            topColor = NSColor(calibratedRed: 0.09, green: 0.10, blue: 0.20, alpha: 1.0)
            midColor = NSColor(calibratedRed: 0.18, green: 0.13, blue: 0.22, alpha: 1.0)
            botColor = NSColor(calibratedRed: 0.12, green: 0.09, blue: 0.16, alpha: 1.0)
        } else if isNight {
            topColor = NSColor(calibratedRed: 0.04, green: 0.07, blue: 0.14, alpha: 1.0)
            midColor = NSColor(calibratedRed: 0.07, green: 0.10, blue: 0.19, alpha: 1.0)
            botColor = NSColor(calibratedRed: 0.05, green: 0.07, blue: 0.13, alpha: 1.0)
        } else {
            topColor = NSColor(calibratedRed: 0.08, green: 0.13, blue: 0.22, alpha: 1.0)
            midColor = NSColor(calibratedRed: 0.12, green: 0.18, blue: 0.28, alpha: 1.0)
            botColor = NSColor(calibratedRed: 0.08, green: 0.12, blue: 0.19, alpha: 1.0)
        }

        if let bgGrad = CGGradient(
            colorsSpace: cs,
            colors: [botColor.cgColor, midColor.cgColor, topColor.cgColor] as CFArray,
            locations: [0.0, 0.55, 1.0]
        ) {
            ctx.drawLinearGradient(
                bgGrad,
                start: CGPoint(x: size.width * 0.5, y: 0),
                end: CGPoint(x: size.width * 0.5, y: size.height),
                options: []
            )
        }

        // Subtle wallpaper ambient light orbs
        let orb1Color = isNeon
            ? NSColor(calibratedRed: 0.85, green: 0.22, blue: 0.62, alpha: 0.10)
            : NSColor(calibratedRed: 0.28, green: 0.52, blue: 0.88, alpha: 0.09)
        if let orb1 = CGGradient(colorsSpace: cs, colors: [orb1Color.cgColor, orb1Color.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1]) {
            let c1 = CGPoint(x: size.width * 0.22, y: size.height * 0.68)
            ctx.drawRadialGradient(orb1, startCenter: c1, startRadius: 10, endCenter: c1, endRadius: 420, options: [])
        }
        let orb2Color = isNeon
            ? NSColor(calibratedRed: 0.18, green: 0.72, blue: 0.92, alpha: 0.09)
            : NSColor(calibratedRed: 0.45, green: 0.38, blue: 0.78, alpha: 0.08)
        if let orb2 = CGGradient(colorsSpace: cs, colors: [orb2Color.cgColor, orb2Color.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1]) {
            let c2 = CGPoint(x: size.width * 0.80, y: size.height * 0.58)
            ctx.drawRadialGradient(orb2, startCenter: c2, startRadius: 10, endCenter: c2, endRadius: 380, options: [])
        }

        // macOS Menu Bar (top 26pt)
        let barH: CGFloat = 26
        let barRect = CGRect(x: 0, y: size.height - barH, width: size.width, height: barH)
        ctx.setFillColor(NSColor(calibratedRed: 0.06, green: 0.08, blue: 0.13, alpha: 0.62).cgColor)
        ctx.fill(barRect)
        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.08).cgColor)
        ctx.fill(CGRect(x: 0, y: size.height - barH, width: size.width, height: 0.8))

        // Menu bar minimal labels & dynamic clock
        let hInt = Int(worldHour) % 24
        let mInt = Int((worldHour - floor(worldHour)) * 60) % 60
        let clockStr = String(format: "%02d:%02d", hInt, mInt)
        drawText("Code    File    Edit    Selection    View", at: CGPoint(x: 24, y: size.height - 19), fontSize: 11.5, weight: .medium, alpha: 0.55, in: ctx)
        drawText(clockStr, at: CGPoint(x: size.width - 54, y: size.height - 19), fontSize: 11.5, weight: .medium, alpha: 0.68, in: ctx)

        // Small cloud icon in menu bar (ScreenWeather status item!)
        ctx.setFillColor(NSColor(calibratedWhite: 0.92, alpha: 0.72).cgColor)
        ctx.fillEllipse(in: CGRect(x: size.width - 78, y: size.height - 17, width: 8, height: 6))
        ctx.fillEllipse(in: CGRect(x: size.width - 73, y: size.height - 16, width: 7, height: 6))
        ctx.fill(CGRect(x: size.width - 76, y: size.height - 17, width: 9, height: 4))

        // Code Editor Window with soft drop shadow
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: NSColor(calibratedWhite: 0, alpha: 0.52).cgColor)
        let winPath = CGPath(roundedRect: editorRect, cornerWidth: 11, cornerHeight: 11, transform: nil)
        ctx.addPath(winPath)
        ctx.setFillColor(NSColor(calibratedRed: 0.09, green: 0.11, blue: 0.16, alpha: 0.92).cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Clip inside window for editor chrome
        ctx.saveGState()
        ctx.addPath(winPath)
        ctx.clip()

        // Title bar (top 32pt)
        let titleBarH: CGFloat = 32
        ctx.setFillColor(NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.19, alpha: 0.96).cgColor)
        ctx.fill(CGRect(x: editorRect.minX, y: editorRect.maxY - titleBarH, width: editorRect.width, height: titleBarH))
        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.06).cgColor)
        ctx.fill(CGRect(x: editorRect.minX, y: editorRect.maxY - titleBarH, width: editorRect.width, height: 0.8))

        // Traffic lights
        let tlY = editorRect.maxY - 16
        let tlColors: [NSColor] = [
            NSColor(calibratedRed: 0.96, green: 0.36, blue: 0.34, alpha: 0.85),
            NSColor(calibratedRed: 0.98, green: 0.74, blue: 0.24, alpha: 0.85),
            NSColor(calibratedRed: 0.26, green: 0.80, blue: 0.36, alpha: 0.85)
        ]
        for (idx, col) in tlColors.enumerated() {
            ctx.setFillColor(col.cgColor)
            ctx.fillEllipse(in: CGRect(x: editorRect.minX + 16 + CGFloat(idx) * 19, y: tlY - 5, width: 10, height: 10))
        }

        // Subtle filename in titlebar
        drawText("MiniTown.swift — ScreenWeather", at: CGPoint(x: editorRect.midX - 88, y: editorRect.maxY - 21), fontSize: 11.5, weight: .regular, alpha: 0.42, in: ctx)

        // Left sidebar
        let sidebarW: CGFloat = 175
        ctx.setFillColor(NSColor(calibratedRed: 0.075, green: 0.09, blue: 0.135, alpha: 0.96).cgColor)
        ctx.fill(CGRect(x: editorRect.minX, y: editorRect.minY, width: sidebarW, height: editorRect.height - titleBarH))
        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.05).cgColor)
        ctx.fill(CGRect(x: editorRect.minX + sidebarW, y: editorRect.minY, width: 0.8, height: editorRect.height - titleBarH))

        // Abstract sidebar file items
        let sidebarWidths: [CGFloat] = [68, 92, 84, 108, 76, 98, 86, 70, 90]
        for (idx, w) in sidebarWidths.enumerated() {
            let sy = editorRect.maxY - titleBarH - 28 - CGFloat(idx) * 24
            if idx == 3 {
                ctx.setFillColor(NSColor(calibratedRed: 0.30, green: 0.46, blue: 0.78, alpha: 0.18).cgColor)
                ctx.fill(CGRect(x: editorRect.minX + 8, y: sy - 5, width: sidebarW - 16, height: 18))
            }
            ctx.setFillColor(NSColor(calibratedWhite: 0.78, alpha: idx == 3 ? 0.55 : 0.22).cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: editorRect.minX + 24 + (idx > 0 ? 10 : 0), y: sy, width: w, height: 6.5), cornerWidth: 3, cornerHeight: 3, transform: nil))
            ctx.fillPath()
        }

        // Abstract syntax-highlighted code lines in the main editor pane
        let codeLeft = editorRect.minX + sidebarW + 46
        let codeTop = editorRect.maxY - titleBarH - 30
        let palette: [NSColor] = [
            NSColor(calibratedRed: 0.78, green: 0.56, blue: 0.92, alpha: 0.55), // keyword purple
            NSColor(calibratedRed: 0.48, green: 0.76, blue: 0.98, alpha: 0.52), // type blue
            NSColor(calibratedRed: 0.68, green: 0.74, blue: 0.84, alpha: 0.34), // identifier gray
            NSColor(calibratedRed: 0.52, green: 0.84, blue: 0.68, alpha: 0.48), // string mint
            NSColor(calibratedRed: 0.48, green: 0.54, blue: 0.64, alpha: 0.24)  // comment
        ]

        let lineDefs: [(indent: CGFloat, tokens: [(CGFloat, Int)])] = [
            (0, [(42, 0), (88, 1)]),
            (0, [(42, 0), (104, 1)]),
            (0, []),
            (0, [(34, 0), (62, 0), (118, 1), (18, 2)]),
            (1, [(28, 0), (76, 2), (54, 1)]),
            (1, [(28, 0), (92, 2), (68, 1)]),
            (1, [(140, 4)]),
            (1, [(32, 0), (72, 1), (86, 2), (50, 1)]),
            (2, [(44, 0), (64, 2), (48, 3)]),
            (2, [(88, 2), (42, 1), (74, 2)]),
            (2, [(24, 0), (68, 2), (92, 2)]),
            (3, [(54, 2), (38, 0), (112, 3)]),
            (3, [(78, 2), (66, 1), (48, 2)]),
            (2, [(14, 2)]),
            (1, [(14, 2)]),
            (0, []),
            (1, [(164, 4)]),
            (1, [(32, 0), (96, 1), (72, 2), (60, 1)]),
            (2, [(64, 2), (48, 0), (84, 2)]),
            (2, [(94, 2), (56, 3), (44, 2)]),
            (2, [(42, 0), (76, 2), (108, 1)]),
            (1, [(14, 2)]),
            (0, [(14, 2)])
        ]

        for (lineIdx, def) in lineDefs.enumerated() {
            let ly = codeTop - CGFloat(lineIdx) * 21.5
            guard ly > editorRect.minY + 18 else { break }

            // Line number gutter bar
            ctx.setFillColor(NSColor(calibratedWhite: 0.65, alpha: 0.14).cgColor)
            ctx.fill(CGRect(x: editorRect.minX + sidebarW + 18, y: ly + 1, width: 12, height: 5))

            var cx = codeLeft + def.indent * 22.0
            for (tw, cIdx) in def.tokens {
                ctx.setFillColor(palette[cIdx % palette.count].cgColor)
                ctx.addPath(CGPath(roundedRect: CGRect(x: cx, y: ly, width: tw, height: 6.5), cornerWidth: 3, cornerHeight: 3, transform: nil))
                ctx.fillPath()
                cx += tw + 9.0
            }

            // Subtle blinking editor cursor on line 12
            if lineIdx == 12 && sin(time * 5.2) > -0.1 {
                ctx.setFillColor(NSColor(calibratedRed: 0.62, green: 0.84, blue: 1.0, alpha: 0.78).cgColor)
                ctx.fill(CGRect(x: cx + 2, y: ly - 2, width: 2.0, height: 12))
            }
        }

        ctx.restoreGState()

        // Crisp 1px window border
        ctx.addPath(winPath)
        ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.12).cgColor)
        ctx.setLineWidth(1.0)
        ctx.strokePath()
    }

    private static func drawCursor(at p: CGPoint, in ctx: CGContext, alpha: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        let path = CGMutablePath()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: 0, y: -13))
        path.addLine(to: CGPoint(x: 3.4, y: -9.8))
        path.addLine(to: CGPoint(x: 6.2, y: -14.2))
        path.addLine(to: CGPoint(x: 8.0, y: -13.1))
        path.addLine(to: CGPoint(x: 5.2, y: -8.8))
        path.addLine(to: CGPoint(x: 9.6, y: -8.6))
        path.closeSubpath()

        ctx.addPath(path)
        ctx.setFillColor(NSColor(calibratedWhite: 0.08, alpha: 0.92 * alpha).cgColor)
        ctx.fillPath()

        ctx.addPath(path)
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.98, alpha: 0.95 * alpha).cgColor)
        ctx.setLineWidth(1.1)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawVignette(in ctx: CGContext, size: CGSize) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let colors = [
            NSColor(calibratedWhite: 0, alpha: 0.0).cgColor,
            NSColor(calibratedWhite: 0, alpha: 0.04).cgColor,
            NSColor(calibratedWhite: 0, alpha: 0.28).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.68, 1.0]) {
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            ctx.drawRadialGradient(grad, startCenter: center, startRadius: size.height * 0.35, endCenter: center, endRadius: size.width * 0.64, options: [.drawsAfterEndLocation])
        }
    }

    private static func drawMinimalTitle(
        text: String,
        subtitle: String?,
        y: CGFloat,
        in ctx: CGContext,
        size: CGSize,
        alpha: CGFloat
    ) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 44, weight: .ultraLight),
            .foregroundColor: NSColor(calibratedWhite: 0.98, alpha: alpha),
            .kern: 4.5
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let strSize = str.size()
        let pt = CGPoint(x: (size.width - strSize.width) * 0.5, y: y - strSize.height * 0.5)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        str.draw(at: pt)

        if let sub = subtitle {
            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13, weight: .medium),
                .foregroundColor: NSColor(calibratedWhite: 0.85, alpha: alpha * 0.72),
                .kern: 6.0
            ]
            let subStr = NSAttributedString(string: sub, attributes: subAttrs)
            let subSize = subStr.size()
            subStr.draw(at: CGPoint(x: (size.width - subSize.width) * 0.5, y: pt.y - 26))
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func drawText(_ text: String, at point: CGPoint, fontSize: CGFloat, weight: NSFont.Weight, alpha: CGFloat, in ctx: CGContext) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: weight),
            .foregroundColor: NSColor(calibratedWhite: 0.96, alpha: alpha)
        ]
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSAttributedString(string: text, attributes: attrs).draw(at: point)
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func smoothstep(_ edge0: CGFloat, _ edge1: CGFloat, _ x: CGFloat) -> CGFloat {
        let t = max(0, min(1, (x - edge0) / max(0.0001, edge1 - edge0)))
        return t * t * (3 - 2 * t)
    }

    /// 住宅街・ネオン街の長時間挙動ログ＋拡大スクリーンショットを採取するビジュアル監査ツール
    static func runAudit(outputDir: String) {
        try? FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)
        let screenW: CGFloat = 1440
        let screenH: CGFloat = 810
        let worldW: CGFloat = screenW * 3.0 // 3-Space multi-space town!

        let state = WeatherState()
        state.isAppEnabled = true
        state.intensity = 0.62
        state.wind = 0.12
        state.opacity = 0.90
        state.windowInteractionEnabled = false
        state.mouseInteractionEnabled = false
        state.umbrellaEnabled = false
        state.glassDropsEnabled = false
        state.townEnabled = true
        state.townCelestialEnabled = true
        state.lightModeEnabled = false

        let canvas = WeatherCanvasView(offscreenFrame: CGRect(x: 0, y: 0, width: screenW, height: screenH), state: state)
        let engine = canvas.engine
        engine.managesOwnTownSize = false
        engine.isTownOwner = true
        engine.townOffsetX = 0
        engine.town.resize(to: CGSize(width: worldW, height: screenH))

        let dt: CGFloat = 1.0 / 60.0
        func snap() -> WeatherSettingsSnapshot {
            WeatherSettingsSnapshot(
                weather: state.weather,
                intensity: CGFloat(state.intensity),
                wind: CGFloat(state.wind),
                opacity: CGFloat(state.opacity),
                windowInteractionEnabled: false,
                mouseInteractionEnabled: false,
                umbrellaEnabled: false,
                glassDropsEnabled: false,
                townEnabled: true,
                townTheme: state.townTheme,
                townTimeMode: state.townTimeMode,
                snowAccumulationEnabled: true,
                lite: false,
                celestialEnabled: true
            )
        }

        func saveStrip(name: String, focusX: CGFloat, zoom: CGFloat = 2.0, bg: NSColor) {
            let outW = 1920
            let outH = 420
            let cs = CGColorSpaceCreateDeviceRGB()
            let bi = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            guard let ctx = CGContext(data: nil, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: bi) else { return }
            ctx.setFillColor(bg.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: outW, height: outH))

            ctx.saveGState()
            let scale = zoom
            let viewW = CGFloat(outW) / scale
            let clampedOffset = max(0, min(worldW - viewW, focusX - viewW * 0.5))
            ctx.scaleBy(x: scale, y: scale)
            engine.town.draw(
                in: ctx,
                globalOpacity: 0.92,
                weather: state.weather,
                timeMode: state.townTimeMode,
                viewportOffsetX: clampedOffset,
                viewportWidth: viewW,
                groundSnowHeight: { _ in 0 }
            )
            ctx.restoreGState()

            if let img = ctx.makeImage() {
                let rep = NSBitmapImageRep(cgImage: img)
                if let png = rep.representation(using: .png, properties: [:]) {
                    let url = URL(fileURLWithPath: outputDir).appendingPathComponent(name)
                    try? png.write(to: url)
                }
            }
        }

        func checkClusterAndStats(label: String, seconds: Int) {
            var maxCluster = 0
            var maxClusterX: CGFloat = 0
            var hailStarts = 0
            var taxiBoardings = 0
            var prevHailers = Set<UUID>()
            var prevBoarders = Set<UUID>()
            var maxBrakingCars = 0
            var shelterMax = 0
            var overlapWarnings: [String] = []

            let t = engine.town
            // Static prop overlap check
            for sig in t.trafficLights {
                for l in t.lamps where abs(l.x - sig.x) < 12 {
                    overlapWarnings.append("Signal@\(Int(sig.x)) overlaps Lamp@\(Int(l.x))")
                }
                for st in t.ramenStalls where abs(st.x - sig.x) < 22 {
                    overlapWarnings.append("Signal@\(Int(sig.x)) overlaps Ramen@\(Int(st.x))")
                }
            }
            for st in t.ramenStalls {
                for l in t.lamps where abs(l.x - st.x) < 18 {
                    overlapWarnings.append("Ramen@\(Int(st.x)) overlaps Lamp@\(Int(l.x))")
                }
            }
            for vm in t.vendingMachines {
                for l in t.lamps where abs(l.x - vm.x) < 14 {
                    overlapWarnings.append("VM@\(Int(vm.x)) overlaps Lamp@\(Int(l.x))")
                }
                for bn in t.benches where abs(bn.x - vm.x) < 16 {
                    overlapWarnings.append("VM@\(Int(vm.x)) overlaps Bench@\(Int(bn.x))")
                }
            }
            for cr in t.railCrossings {
                for sig in t.trafficLights where abs(sig.x - cr.x) < 30 {
                    overlapWarnings.append("Crossing@\(Int(cr.x)) overlaps Signal@\(Int(sig.x))")
                }
                for st in t.stops where abs(st.x - cr.x) < 30 {
                    overlapWarnings.append("Crossing@\(Int(cr.x)) overlaps Stop@\(Int(st.x))")
                }
            }

            for frame in 0..<(seconds * 60) {
                engine.step(dt: dt, settings: snap())
                if frame % 30 == 0 {
                    let visible = t.people.filter { !$0.isOffDuty && !$0.isMergedIntoCouple && !$0.isInShop && !$0.isRiding && $0.fade > 0.5 }
                    for p in visible {
                        let near = visible.filter { abs($0.x - p.x) < 16 }.count
                        if near > maxCluster {
                            maxCluster = near
                            maxClusterX = p.x
                        }
                    }
                    let curHailers = Set(t.people.filter { $0.isHailingTaxi }.map { $0.id })
                    hailStarts += curHailers.subtracting(prevHailers).count
                    prevHailers = curHailers

                    let curBoarders = Set(t.people.filter { $0.isBoardingTaxi }.map { $0.id })
                    taxiBoardings += curBoarders.subtracting(prevBoarders).count
                    prevBoarders = curBoarders

                    maxBrakingCars = max(maxBrakingCars, t.cars.filter { !$0.isOffDuty && $0.isBraking }.count)
                    shelterMax = max(shelterMax, t.people.filter { $0.isShelteringRain }.count)
                }
            }

            print("=== AUDIT: \(label) (\(seconds)s) ===")
            print("  people=\(t.people.count) cars=\(t.cars.count) signals=\(t.trafficLights.count) ramen=\(t.ramenStalls.count) lamps=\(t.lamps.count)")
            print("  maxCluster(within 16pt)=\(maxCluster) @x=\(Int(maxClusterX)) | shelterMax=\(shelterMax)")
            print("  hailStarts=\(hailStarts) taxiBoardings=\(taxiBoardings) maxBrakingCars=\(maxBrakingCars)")
            print("  overlaps=\(overlapWarnings.isEmpty ? "none" : overlapWarnings.joined(separator: "; "))")
        }

        // 1. Residential: Rain + Night (checks wet road reflections, family house dinner/shower/study, rain shelter, traffic light)
        state.townTheme = .residential
        state.weather = .rain
        state.townTimeMode = .night
        checkClusterAndStats(label: "Residential Rain Night", seconds: 35)
        let famX = engine.town.buildings.first(where: { $0.isFamilyHouse }).map { $0.x + $0.width * 0.5 } ?? 720
        saveStrip(name: "01_res_rain_night_family.png", focusX: famX, zoom: 2.2, bg: NSColor(calibratedRed: 0.05, green: 0.07, blue: 0.13, alpha: 1))

        // 2. Residential: Morning + Clear (checks apartment house, utility poles/birds, crossing, morning trash & garbage truck)
        state.weather = .off
        state.townTimeMode = .morning
        checkClusterAndStats(label: "Residential Morning Rush", seconds: 25)
        let aptX = engine.town.buildings.first(where: { $0.isApartmentHouse }).map { $0.x + $0.width * 0.5 } ?? famX + 260
        saveStrip(name: "06_res_morning_apt_crossing.png", focusX: aptX, zoom: 2.2, bg: NSColor(calibratedRed: 0.90, green: 0.92, blue: 0.96, alpha: 1))

        // 2b. Residential: Day + Clear (checks visibility on bright/white window background!)
        state.weather = .off
        state.townTimeMode = .day
        for _ in 0..<180 { engine.step(dt: dt, settings: snap()) }
        saveStrip(name: "02_res_day_bright_bg.png", focusX: famX, zoom: 2.0, bg: NSColor(calibratedRed: 0.94, green: 0.95, blue: 0.97, alpha: 1))

        // 3. Neon District: Rain + Night (checks neon reflections, ramen stall, patrol car, taxi hailing, hotel, signals, lounge)
        state.townTheme = .neon
        state.weather = .rain
        state.townTimeMode = .night
        checkClusterAndStats(label: "Neon Rain Night", seconds: 50)
        let ramenX = engine.town.ramenStalls.first?.x ?? 620
        saveStrip(name: "03_neon_rain_night_ramen.png", focusX: ramenX, zoom: 2.2, bg: NSColor(calibratedRed: 0.04, green: 0.04, blue: 0.10, alpha: 1))

        let hotelX = engine.town.buildings.first(where: { $0.hasShop && $0.shopKind == .hotel }).map { $0.x + $0.width * 0.5 } ?? 900
        saveStrip(name: "04_neon_rain_night_hotel.png", focusX: hotelX, zoom: 2.2, bg: NSColor(calibratedRed: 0.04, green: 0.04, blue: 0.10, alpha: 1))

        let loungeX = engine.town.buildings.first(where: { $0.isNeonLoungeBuilding }).map { $0.x + $0.width * 0.5 } ?? hotelX + 260
        saveStrip(name: "07_neon_night_lounge.png", focusX: loungeX, zoom: 2.2, bg: NSColor(calibratedRed: 0.04, green: 0.04, blue: 0.10, alpha: 1))

        // 4. Neon District: Clear + Late Night (checks touts, flirter, patrol car, ramen stall)
        state.weather = .off
        state.townTimeMode = .lateNight
        checkClusterAndStats(label: "Neon Clear LateNight", seconds: 40)
        saveStrip(name: "05_neon_clear_latenight.png", focusX: ramenX + 180, zoom: 2.2, bg: NSColor(calibratedRed: 0.03, green: 0.03, blue: 0.08, alpha: 1))
    }
}
