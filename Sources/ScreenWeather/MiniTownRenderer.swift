import AppKit
import CoreGraphics

extension MiniTownEngine {
    /// 毎フレーム CGColorSpace を作り直さないための共有色空間
    private static let sharedRGB = CGColorSpaceCreateDeviceRGB()

    func draw(
        in ctx: CGContext,
        globalOpacity: CGFloat,
        weather: WeatherType,
        timeMode: TownTimeMode,
        viewportOffsetX: CGFloat = 0,
        viewportWidth: CGFloat? = nil,
        groundSnowHeight: (CGFloat) -> CGFloat
    ) {
        let alpha = min(1.0, globalOpacity)
        guard alpha > 0.01 else { return }

        let viewW = viewportWidth ?? size.width
        guard viewW > 1 else { return }
        let visMinX = viewportOffsetX - 90
        let visMaxX = viewportOffsetX + viewW + 90

        let displayHour = currentDisplayHour(for: timeMode)
        let lighting = smoothedLighting ?? sampleLighting(hour: displayHour, weather: weather)
        let profile = dayCycleProfile(for: timeMode)

        ctx.saveGState()
        // ワールド座標からこのモニターのローカル座標へ平行移動
        ctx.translateBy(x: -viewportOffsetX, y: 0)

        // 0. 時間連動の地平線グロー・太陽・月（現在の画面ビューポート幅に合わせて描画）
        drawSkyAndCelestial(hour: displayHour, weather: weather, viewportOffsetX: viewportOffsetX, viewportWidth: viewW, in: ctx, alpha: alpha)

        // 0.2. 雨上がりのうっすら虹 & 遠くの高空を横切る飛行機（点滅灯）
        if rainbowAlpha > 0.005 {
            drawPostRainRainbow(viewportOffsetX: viewportOffsetX, viewportWidth: viewW, in: ctx, alpha: alpha * rainbowAlpha)
        }
        if airplane.active && airplane.x >= visMinX - 40 && airplane.x <= visMaxX + 40 {
            drawAirplane(airplane, in: ctx, alpha: alpha, lighting: lighting)
        }

        // 0.5. 3層目の遠景シルエット＆ゆっくり点滅する赤い航空障害灯
        if !distantLandmarks.isEmpty {
            drawDistantSkyline(visMinX: visMinX, visMaxX: visMaxX, in: ctx, alpha: alpha, lighting: lighting)
        }

        // 1〜4. 建物・煙突・木・街灯(静的レイヤー。モニターごとに自分のビューポート幅だけキャッシュ)
        var hasher = Hasher()
        hasher.combine(staticVersion)
        hasher.combine(Int(alpha * 100))
        hasher.combine(Int(viewportOffsetX))
        hasher.combine(Int(viewW))
        for v in [lighting.buildingTintR, lighting.buildingTintG, lighting.buildingTintB,
                  lighting.windowLightAlpha, lighting.litWindowFraction, lighting.lampGlowAlpha] {
            hasher.combine(Int(v * 18))
        }
        for b in buildings where b.x + b.width >= visMinX && b.x <= visMaxX { hasher.combine(Int(b.snowDepth * 4)) }
        for t in trees where t.x >= visMinX && t.x <= visMaxX { hasher.combine(Int(t.snowDepth * 4)) }
        let key = hasher.finalize()
        let cacheSlot = Int(viewportOffsetX)

        if staticCache[cacheSlot]?.key != key {
            let scale = max(1, ctx.convertToDeviceSpace(CGSize(width: 1, height: 1)).width)
            let pxW = Int(viewW * scale)
            let pxH = Int(150 * scale)
            if let lctx = CGContext(
                data: nil, width: pxW, height: pxH, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? MiniTownEngine.sharedRGB,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
            ) {
                lctx.scaleBy(x: scale, y: scale)
                lctx.translateBy(x: -viewportOffsetX, y: 0)
                for b in buildings where b.depthLayer == 0 && b.x + b.width >= visMinX && b.x <= visMaxX {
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
                    colorsSpace: MiniTownEngine.sharedRGB,
                    colors: [hazeColor.cgColor, hazeColor.withAlphaComponent(0).cgColor] as CFArray,
                    locations: [0, 1]
                ) {
                    lctx.drawLinearGradient(hGrad, start: CGPoint(x: viewportOffsetX + viewW * 0.5, y: 0), end: CGPoint(x: viewportOffsetX + viewW * 0.5, y: 115), options: [])
                }
                for b in buildings where b.depthLayer == 1 && b.x + b.width >= visMinX && b.x <= visMaxX {
                    drawBuilding(b, in: lctx, alpha: alpha * 0.86, lighting: lighting)
                    if b.hasChimney { drawChimney(b, in: lctx, alpha: alpha * 0.86, lighting: lighting) }
                }
                for tree in trees where tree.x >= visMinX && tree.x <= visMaxX {
                    drawTree(tree, in: lctx, alpha: alpha * 0.85)
                }
                for lamp in lamps where lamp.x >= visMinX && lamp.x <= visMaxX {
                    drawStreetLamp(lamp, in: lctx, alpha: alpha, glowStrength: lighting.lampGlowAlpha)
                }
                // 電柱＆電線（防犯灯つき）・カーブミラー・路面の縁石＆白線を静的キャッシュへ焼き込む（毎フレームCPU負荷ゼロ）
                drawUtilityPolesAndWires(visMinX: visMinX, visMaxX: visMaxX, in: lctx, alpha: alpha, lighting: lighting)
                for cm in curveMirrors where cm.x >= visMinX && cm.x <= visMaxX {
                    drawCurveMirror(cm, in: lctx, alpha: alpha)
                }
                drawRoadSurfaceBase(viewportOffsetX: viewportOffsetX, viewportWidth: viewW, in: lctx, alpha: alpha, lighting: lighting)
                if let img = lctx.makeImage() {
                    staticCache[cacheSlot] = (key: key, image: img)
                }
            }
        }
        if let img = staticCache[cacheSlot]?.image {
            ctx.draw(img, in: CGRect(x: viewportOffsetX, y: 0, width: viewW, height: 150))
        }

        // 2.1. ネオン街の看板（夕方〜深夜に点灯、かすかな明滅つき・文字なし）
        if currentTheme == .neon && !neonSigns.isEmpty {
            drawNeonSigns(visMinX: visMinX, visMaxX: visMaxX, in: ctx, alpha: alpha, lighting: lighting)
        }

        // 2.2. 物干し・煙・カフェ店先(ドア開閉＆窓越しのお客さん) — ビューポート内のみ描画
        for idx in buildings.indices where buildings[idx].depthLayer == 1 {
            let b = buildings[idx]
            guard b.x + b.width >= visMinX && b.x <= visMaxX else { continue }
            if b.hasClothesline {
                drawClothesline(b, in: ctx, alpha: alpha * 0.86)
            }
            if b.hasShop {
                var inShopCount = 0
                for p in people where p.isInShop && p.shopBuildingIndex == idx { inShopCount += 1 }
                let isOpen: Bool = {
                    switch b.shopKind {
                    case .izakaya: return profile.izakayaOpen
                    case .laundromat, .hotel, .convenience: return true
                    case .cafe, .bookstore: return profile.cafeOpen
                    }
                }()
                drawShopfront(b, inShopCount: inShopCount, isOpen: isOpen, weather: weather, in: ctx, alpha: alpha * 0.92, lighting: lighting)
            }
            if b.isFamilyHouse {
                drawFamilyHouseWindows(b, hour: displayHour, in: ctx, alpha: alpha * 0.94, lighting: lighting)
            }
            if b.isApartmentHouse {
                drawApartmentHouseWindows(b, hour: displayHour, in: ctx, alpha: alpha * 0.94, lighting: lighting)
            }
            if b.isNeonLoungeBuilding {
                drawNeonLoungeWindows(b, hour: displayHour, in: ctx, alpha: alpha * 0.94, lighting: lighting)
            }
        }
        let birdDayAlpha = max(0, min(1, (0.86 - lighting.lampGlowAlpha) / 0.36))
        if birdDayAlpha > 0.02 {
            drawWireBirds(visMinX: visMinX, visMaxX: visMaxX, in: ctx, alpha: alpha * birdDayAlpha)
        }
        drawSmoke(visMinX: visMinX, visMaxX: visMaxX, in: ctx, alpha: alpha)
        ctx.setAlpha(1)

        // 3.5. お花見のレジャーシート・落ち葉の山・雨の水たまり＆波紋（ビューポート内のみ）
        for spot in picnics where spot.x >= visMinX && spot.x <= visMaxX {
            drawPicnicSheet(spot, in: ctx, alpha: alpha)
        }
        for pile in leafPiles where pile.x >= visMinX && pile.x <= visMaxX {
            drawLeafPile(pile, in: ctx, alpha: alpha)
        }
        if puddleAmount > 0.03 {
            drawWetRoadReflections(
                viewportOffsetX: viewportOffsetX,
                viewportWidth: viewW,
                visMinX: visMinX,
                visMaxX: visMaxX,
                in: ctx,
                alpha: alpha,
                lighting: lighting
            )
            drawPuddlesAndRipples(visMinX: visMinX, visMaxX: visMaxX, in: ctx, alpha: alpha, lighting: lighting)
        }

        // 4.5. 路面電車の電停 & 街角のポール時計 & 小さな信号機 & 自販機 & ベンチ & 朝のゴミ出し & 深夜のラーメン屋台
        for stop in stops where stop.x >= visMinX && stop.x <= visMaxX {
            drawTramStop(stop, in: ctx, alpha: alpha, lighting: lighting)
        }
        if streetClockX > 20 && streetClockX >= visMinX && streetClockX <= visMaxX {
            drawStreetClock(at: streetClockX, timeMode: timeMode, in: ctx, alpha: alpha, lighting: lighting)
        }
        for signal in trafficLights where signal.x >= visMinX && signal.x <= visMaxX {
            drawTrafficLight(signal, in: ctx, alpha: alpha, lighting: lighting)
        }
        for cr in railCrossings where cr.x >= visMinX && cr.x <= visMaxX {
            drawRailCrossing(cr, in: ctx, alpha: alpha, lighting: lighting)
        }
        for vm in vendingMachines where vm.x >= visMinX && vm.x <= visMaxX {
            drawVendingMachine(vm, in: ctx, alpha: alpha, lighting: lighting)
        }
        for bench in benches where bench.x >= visMinX && bench.x <= visMaxX {
            drawBench(bench, in: ctx, alpha: alpha)
        }
        for mb in mailboxes where mb.x >= visMinX && mb.x <= visMaxX {
            drawMailbox(mb, in: ctx, alpha: alpha)
        }
        for trash in trashSpots where trash.amount > 0.03 && trash.x >= visMinX && trash.x <= visMaxX {
            drawTrashSpot(trash, in: ctx, alpha: alpha * trash.amount)
        }
        if roadwork.active && roadwork.fade > 0.02 && roadwork.x >= visMinX && roadwork.x <= visMaxX {
            drawRoadwork(roadwork, in: ctx, alpha: alpha * roadwork.fade, lighting: lighting)
        }
        for stall in ramenStalls where stall.fade > 0.02 && stall.x >= visMinX && stall.x <= visMaxX {
            drawRamenStall(stall, in: ctx, alpha: alpha * stall.fade, lighting: lighting)
        }

        // 5. Occasional tram
        if tram.active && tram.x >= visMinX - 60 && tram.x <= visMaxX + 60 {
            drawTram(tram, in: ctx, alpha: alpha, lighting: lighting)
        }

        // 6. Miniature cars & cyclists with headlights (ビューポート内のみ)
        for car in cars where !car.isOffDuty && car.x >= visMinX - 50 && car.x <= visMaxX + 50 {
            drawCar(car, in: ctx, alpha: alpha, lighting: lighting)
        }
        for cyclist in cyclists where cyclist.active && cyclist.x >= visMinX - 30 && cyclist.x <= visMaxX + 30 {
            let cycGround = min(14, groundSnowHeight(cyclist.x) * 0.55)
            drawCyclist(cyclist, groundY: cycGround, in: ctx, alpha: alpha, lighting: lighting, weather: weather)
        }

        // 6.5. Mini snowmen built by townspeople
        for sm in snowmen where sm.x >= visMinX && sm.x <= visMaxX {
            let groundY = min(14, groundSnowHeight(sm.x) * 0.55)
            drawSnowman(sm, groundY: groundY, in: ctx, alpha: alpha)
        }

        // 7. Walking people (bright-time & moonlight subtle rim + rainy couple sharing an umbrella)
        let daylightRim = smoothedDaylightRim
        for person in people where !person.isOffDuty && !person.isMergedIntoCouple && !person.isRiding && !person.isInShop && person.fade > 0.01 && person.x >= visMinX - 24 && person.x <= visMaxX + 24 {
            let groundY = min(14, groundSnowHeight(person.x) * 0.65)
            let personAlpha = alpha * person.fade
            if person.hasDog {
                let dogGround = min(14, groundSnowHeight(person.dogX) * 0.65)
                drawDog(person, groundY: dogGround, in: ctx, alpha: personAlpha, weather: weather)
            }
            drawPerson(person, groundY: groundY, in: ctx, alpha: personAlpha, weather: weather, daylightRim: daylightRim, nightGlow: lighting.lampGlowAlpha)
            if person.hasDog {
                let dogGround = min(14, groundSnowHeight(person.dogX) * 0.65)
                drawLeash(person, personGroundY: groundY, dogGroundY: dogGround, in: ctx, alpha: personAlpha, weather: weather)
            }
        }

        // 7.1. 宅配バンの配達員（段ボールを抱えて玄関へ届ける）
        if deliveryCourier.active && deliveryCourier.fade > 0.02 && deliveryCourier.x >= visMinX - 24 && deliveryCourier.x <= visMaxX + 24 {
            let gy = min(14, groundSnowHeight(deliveryCourier.x) * 0.65)
            drawDeliveryCourier(deliveryCourier, groundY: gy, in: ctx, alpha: alpha * deliveryCourier.fade)
        }

        // 7.2. 足元の野良猫・歩道のハト
        for cat in strayCats where cat.x >= visMinX && cat.x <= visMaxX {
            drawStrayCat(cat, in: ctx, alpha: alpha)
        }
        let pigeonDayVis = (currentTheme != .neon) && !weather.isRainy && !weather.isSnowy && lighting.lampGlowAlpha < 0.45
        if pigeonDayVis {
            for pg in pigeons where pg.x >= visMinX && pg.x <= visMaxX {
                drawPigeon(pg, in: ctx, alpha: alpha)
            }
        }

        // 7.5. ネオン街のキャッチ（呼び込み）
        for tout in touts where tout.fade > 0.02 && tout.x >= visMinX && tout.x <= visMaxX {
            let gy = min(14, groundSnowHeight(tout.x) * 0.65)
            drawTout(tout, groundY: gy, in: ctx, alpha: alpha * tout.fade, daylightRim: daylightRim)
        }

        // 7.6. レア事件イベント（尾行者 & 怪盗vsおまわりさん）
        if stalker.active && stalker.fade > 0.02 {
            let gy = min(14, groundSnowHeight(stalker.x) * 0.65)
            drawStalker(stalker, groundY: gy, in: ctx, alpha: alpha * stalker.fade, daylightRim: daylightRim)
        }
        if chase.active {
            let thiefY = min(14, groundSnowHeight(chase.thiefX) * 0.65)
            let copY = min(14, groundSnowHeight(chase.copX) * 0.65)
            drawChaseEvent(chase, thiefGroundY: thiefY, copGroundY: copY, in: ctx, alpha: alpha, daylightRim: daylightRim)
        }

        ctx.restoreGState()
    }

    private func drawBuilding(_ b: TownBuilding, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let bodyRect = CGRect(x: b.x, y: 0, width: b.width, height: b.height)
        let shadeFactor = 0.7 + b.shade * 2.5
        ctx.setFillColor(NSColor(
            calibratedRed: min(0.70, lighting.buildingTintR * shadeFactor),
            green: min(0.72, lighting.buildingTintG * shadeFactor),
            blue: min(0.78, lighting.buildingTintB * shadeFactor),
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

        // 建物の上辺・側面に極細の月明かり・空リムを入れて暗い画面でもシルエットを見やすくする
        ctx.setStrokeColor(NSColor(calibratedRed: 0.64, green: 0.74, blue: 0.90, alpha: alpha * 0.22).cgColor)
        ctx.setLineWidth(0.75)
        ctx.stroke(bodyRect)
        if b.roofStyle != .flat {
            ctx.addPath(roofPath)
            ctx.strokePath()
        }

        // Lit windows (家族の家・アパート・ネオン雑居ビルは動的レイヤーで室内を描くのでスキップ)
        if !b.isFamilyHouse && !b.isApartmentHouse && !b.isNeonLoungeBuilding && b.cols > 0 && b.rows > 0 {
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

        // 静的キャッシュに焼く日本建築の微細ディテール（給水タンク・TVアンテナ・非常階段・室外機）
        let detailDark = NSColor(
            calibratedRed: min(0.56, lighting.buildingTintR * shadeFactor * 0.80),
            green: min(0.60, lighting.buildingTintG * shadeFactor * 0.82),
            blue: min(0.66, lighting.buildingTintB * shadeFactor * 0.88),
            alpha: alpha * 0.92
        ).cgColor
        let detailRim = NSColor(calibratedRed: 0.78, green: 0.84, blue: 0.94, alpha: alpha * 0.28).cgColor

        if b.hasWaterTank {
            let tx = b.x + b.waterTankOffset
            let ty = b.height
            // 脚
            ctx.setStrokeColor(detailDark)
            ctx.setLineWidth(0.9)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: tx - 2.2, y: ty))
            ctx.addLine(to: CGPoint(x: tx - 2.2, y: ty + 2.2))
            ctx.move(to: CGPoint(x: tx + 2.2, y: ty))
            ctx.addLine(to: CGPoint(x: tx + 2.2, y: ty + 2.2))
            ctx.strokePath()
            // タンク本体
            let tankRect = CGRect(x: tx - 3.6, y: ty + 2.0, width: 7.2, height: 5.4)
            ctx.setFillColor(detailDark)
            ctx.addPath(CGPath(roundedRect: tankRect, cornerWidth: 1.4, cornerHeight: 1.4, transform: nil))
            ctx.fillPath()
            ctx.setStrokeColor(detailRim)
            ctx.setLineWidth(0.55)
            ctx.stroke(tankRect)
        }

        if b.hasAntenna {
            let ax = b.x + b.antennaOffset
            let ay = buildingRoofY(b, at: ax)
            ctx.setStrokeColor(detailDark)
            ctx.setLineWidth(0.75)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: ax, y: ay))
            ctx.addLine(to: CGPoint(x: ax, y: ay + 8.5))
            // 八木・UHFアンテナの横バー
            ctx.move(to: CGPoint(x: ax - 3.2, y: ay + 7.2))
            ctx.addLine(to: CGPoint(x: ax + 3.2, y: ay + 7.2))
            ctx.move(to: CGPoint(x: ax - 2.0, y: ay + 5.6))
            ctx.addLine(to: CGPoint(x: ax + 2.0, y: ay + 5.6))
            ctx.strokePath()
        }

        if b.hasFireEscape {
            let fx = b.fireEscapeRight ? (b.x + b.width + 0.5) : (b.x - 5.2)
            let fw: CGFloat = 4.7
            ctx.setStrokeColor(detailDark)
            ctx.setLineWidth(0.7)
            ctx.beginPath()
            var fy: CGFloat = 12.0
            var flip = false
            while fy < b.height - 6.0 {
                let nextY = min(b.height - 4.0, fy + 11.0)
                // 踊り場＋斜め階段
                ctx.move(to: CGPoint(x: fx, y: fy))
                ctx.addLine(to: CGPoint(x: fx + fw, y: fy))
                if flip {
                    ctx.move(to: CGPoint(x: fx, y: fy))
                    ctx.addLine(to: CGPoint(x: fx + fw, y: nextY))
                } else {
                    ctx.move(to: CGPoint(x: fx + fw, y: fy))
                    ctx.addLine(to: CGPoint(x: fx, y: nextY))
                }
                flip.toggle()
                fy = nextY
            }
            ctx.strokePath()
        }

        if !b.acUnitYs.isEmpty {
            let ux = b.acUnitsOnRight ? (b.x + b.width - 4.8) : (b.x + 0.8)
            for uy in b.acUnitYs {
                let r = CGRect(x: ux, y: uy, width: 4.0, height: 2.8)
                ctx.setFillColor(NSColor(
                    calibratedRed: min(0.74, lighting.buildingTintR * 1.12 + 0.16),
                    green: min(0.76, lighting.buildingTintG * 1.12 + 0.16),
                    blue: min(0.80, lighting.buildingTintB * 1.12 + 0.16),
                    alpha: alpha * 0.82
                ).cgColor)
                ctx.fill(r)
                // 室外機の丸いファン口
                ctx.setFillColor(NSColor(calibratedWhite: 0.14, alpha: alpha * 0.55).cgColor)
                ctx.fillEllipse(in: CGRect(x: r.minX + 0.7, y: r.minY + 0.55, width: 1.7, height: 1.7))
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
            let colorSpace = MiniTownEngine.sharedRGB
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
            let cs = MiniTownEngine.sharedRGB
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

        // Car body (パトカーは白黒ツートンカラー)
        let lowerRect = CGRect(x: left, y: baseY, width: w, height: h * 0.58)
        let cabinW = w * 0.54
        let cabinX = car.x - cabinW * 0.5 - car.direction * 1.2
        let cabinRect = CGRect(x: cabinX, y: baseY + h * 0.48, width: cabinW, height: h * 0.48)

        if car.isAmbulance {
            // 日本の救急車（白いワンボックス＋赤いライン＋点滅赤色灯）
            ctx.setFillColor(NSColor(calibratedWhite: 0.96, alpha: alpha * 0.98).cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: left, y: baseY, width: w, height: h), cornerWidth: 2.2, cornerHeight: 2.2, transform: nil))
            ctx.fillPath()
            // サイドの赤い緊急ライン
            ctx.setFillColor(NSColor(calibratedRed: 0.92, green: 0.14, blue: 0.16, alpha: alpha * 0.96).cgColor)
            ctx.fill(CGRect(x: left + 1.0, y: baseY + h * 0.34, width: w - 2.0, height: 2.0))
            // フロントガラス
            let winW = w * 0.24
            let winX = car.direction > 0 ? (left + w - winW - 1.2) : (left + 1.2)
            ctx.setFillColor(NSColor(calibratedRed: 0.30, green: 0.42, blue: 0.56, alpha: alpha * 0.80).cgColor)
            ctx.fill(CGRect(x: winX, y: baseY + h * 0.54, width: winW, height: h * 0.32))
            // 屋根の赤色灯（速めの交互点滅＋赤光暈）
            let barX = car.x + car.direction * (w * 0.16)
            let barY = baseY + h
            let pulse = 0.28 + 0.72 * abs(sin(clock * 11.5))
            if let rGrad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 1.0, green: 0.12, blue: 0.16, alpha: 0.70 * pulse * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.08, blue: 0.12, alpha: 0.20 * pulse * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.08, blue: 0.12, alpha: 0).cgColor
                ] as CFArray,
                locations: [0.0, 0.45, 1.0]
            ) {
                let c = CGPoint(x: barX, y: barY + 1.4)
                ctx.drawRadialGradient(rGrad, startCenter: c, startRadius: 0.5, endCenter: c, endRadius: 17.0, options: [])
            }
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.16, blue: 0.18, alpha: (0.78 + 0.22 * pulse) * alpha).cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: barX - 2.8, y: barY, width: 5.6, height: 2.2), cornerWidth: 0.8, cornerHeight: 0.8, transform: nil))
            ctx.fillPath()
        } else if car.isGarbageTruck {
            // 日本のパッカー車（前キャビン＋後ろの水色＆白の荷台）
            let cabW = w * 0.30
            let boxW = w - cabW - 1.0
            let cabX = car.direction > 0 ? (left + w - cabW) : left
            let boxX = car.direction > 0 ? left : (left + cabW + 1.0)
            // 後ろのゴミ収集荷台（爽やかな水色＆白ライン）
            ctx.setFillColor(NSColor(calibratedRed: 0.34, green: 0.66, blue: 0.88, alpha: alpha * 0.96).cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: boxX, y: baseY + 1.2, width: boxW, height: h - 1.2), cornerWidth: 1.8, cornerHeight: 1.8, transform: nil))
            ctx.fillPath()
            ctx.setFillColor(NSColor(calibratedWhite: 0.94, alpha: alpha * 0.90).cgColor)
            ctx.fill(CGRect(x: boxX + 1.2, y: baseY + h * 0.48, width: boxW - 2.4, height: 2.0))
            // 前キャビン
            ctx.setFillColor(NSColor(calibratedWhite: 0.92, alpha: alpha * 0.96).cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: cabX, y: baseY, width: cabW, height: h * 0.84), cornerWidth: 1.8, cornerHeight: 1.8, transform: nil))
            ctx.fillPath()
            ctx.setFillColor(NSColor(calibratedRed: 0.72, green: 0.86, blue: 0.96, alpha: alpha * 0.68).cgColor)
            ctx.fill(CGRect(x: cabX + (car.direction > 0 ? cabW * 0.32 : 1.0), y: baseY + h * 0.44, width: cabW * 0.56, height: h * 0.30))
            // キャビン屋根のオレンジ回転灯
            let beaconX = cabX + cabW * 0.5
            let beaconY = baseY + h * 0.86
            let pulse = 0.35 + 0.65 * abs(sin(clock * 7.8))
            if let oGrad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 1.0, green: 0.66, blue: 0.14, alpha: 0.55 * pulse * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.58, blue: 0.10, alpha: 0).cgColor
                ] as CFArray,
                locations: [0, 1]
            ) {
                ctx.drawRadialGradient(oGrad, startCenter: CGPoint(x: beaconX, y: beaconY + 1.0), startRadius: 0.5, endCenter: CGPoint(x: beaconX, y: beaconY + 1.0), endRadius: 11.0, options: [])
            }
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.18, alpha: (0.72 + 0.28 * pulse) * alpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: beaconX - 1.5, y: beaconY, width: 3.0, height: 2.2))
        } else if car.isDeliveryVan {
            // 白い宅配・コンビニ納品バン
            ctx.setFillColor(NSColor(calibratedRed: 0.92, green: 0.94, blue: 0.96, alpha: alpha * 0.95).cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: left, y: baseY, width: w, height: h), cornerWidth: 2.0, cornerHeight: 2.0, transform: nil))
            ctx.fillPath()
            // サイドの淡い緑＆青ストライプ（文字なし宅配バン風）
            ctx.setFillColor(NSColor(calibratedRed: 0.22, green: 0.58, blue: 0.46, alpha: alpha * 0.78).cgColor)
            ctx.fill(CGRect(x: left + 1.4, y: baseY + h * 0.36, width: w - 2.8, height: 1.6))
            // フロントガラス
            let winW = w * 0.22
            let winX = car.direction > 0 ? (left + w - winW - 1.2) : (left + 1.2)
            ctx.setFillColor(NSColor(calibratedRed: 0.34, green: 0.44, blue: 0.56, alpha: alpha * 0.75).cgColor)
            ctx.fill(CGRect(x: winX, y: baseY + h * 0.54, width: winW, height: h * 0.32))
        } else if car.isPatrolCar {
            // 白黒ツートンの日本のパトカーシルエット
            ctx.setFillColor(NSColor(calibratedWhite: 0.14, alpha: alpha * 0.96).cgColor)
            ctx.addPath(CGPath(roundedRect: lowerRect, cornerWidth: 2.2, cornerHeight: 2.2, transform: nil))
            ctx.fillPath()

            ctx.setFillColor(NSColor(calibratedWhite: 0.92, alpha: alpha * 0.94).cgColor)
            ctx.fill(CGRect(x: left + 1.5, y: baseY + h * 0.30, width: w - 3.0, height: h * 0.28))
            ctx.addPath(CGPath(roundedRect: cabinRect, cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
            ctx.fillPath()
        } else {
            let bodyColor = NSColor(calibratedHue: car.colorHue, saturation: 0.35, brightness: 0.28, alpha: alpha * 0.94)
            ctx.setFillColor(bodyColor.cgColor)
            ctx.addPath(CGPath(roundedRect: lowerRect, cornerWidth: 2.2, cornerHeight: 2.2, transform: nil))
            ctx.fillPath()

            ctx.addPath(CGPath(roundedRect: cabinRect, cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
            ctx.fillPath()
        }

        // Cabin window glow (乗用車・タクシー・パトカーのみ)
        if !car.isGarbageTruck && !car.isDeliveryVan && !car.isAmbulance {
            ctx.setFillColor(NSColor(calibratedRed: 0.85, green: 0.92, blue: 1.0, alpha: (car.isPatrolCar ? 0.55 : 0.35) * alpha).cgColor)
            ctx.fill(CGRect(x: cabinX + 2.0, y: baseY + h * 0.56, width: cabinW - 4.0, height: h * 0.3))
        }

        // パトカーの赤色灯（くるくる点滅する赤い光暈）
        if car.isPatrolCar {
            let barX = cabinX + cabinW * 0.5
            let barY = baseY + h * 0.96
            let pulse = 0.35 + 0.65 * abs(sin(clock * 8.5))
            if let rGrad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 1.0, green: 0.14, blue: 0.18, alpha: 0.62 * pulse * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.10, blue: 0.14, alpha: 0.18 * pulse * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.10, blue: 0.14, alpha: 0).cgColor
                ] as CFArray,
                locations: [0.0, 0.45, 1.0]
            ) {
                let c = CGPoint(x: barX, y: barY + 1.2)
                ctx.drawRadialGradient(rGrad, startCenter: c, startRadius: 0.5, endCenter: c, endRadius: 15.0, options: [])
            }
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.18, blue: 0.22, alpha: (0.75 + 0.25 * pulse) * alpha).cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: barX - 2.6, y: barY, width: 5.2, height: 2.1), cornerWidth: 0.8, cornerHeight: 0.8, transform: nil))
            ctx.fillPath()
        } else if car.isTaxi {
            // タクシーの行灯（屋根の上の小さな光るサイン）
            let lanternX = cabinX + cabinW * 0.5
            let lanternY = baseY + h * 0.96
            let glow = max(0.35, lighting.headlightAlpha)
            if glow > 0.2, let lGrad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.42, alpha: 0.42 * glow * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.32, alpha: 0).cgColor
                ] as CFArray,
                locations: [0, 1]
            ) {
                let c = CGPoint(x: lanternX, y: lanternY + 1.0)
                ctx.drawRadialGradient(lGrad, startCenter: c, startRadius: 0.5, endCenter: c, endRadius: 7.5, options: [])
            }
            let lanternRect = CGRect(x: lanternX - 2.1, y: lanternY, width: 4.2, height: 2.1)
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.92, blue: 0.52, alpha: (0.55 + 0.42 * glow) * alpha).cgColor)
            ctx.addPath(CGPath(roundedRect: lanternRect, cornerWidth: 0.8, cornerHeight: 0.8, transform: nil))
            ctx.fillPath()
        }

        // Wheels
        ctx.setFillColor(NSColor(calibratedWhite: 0.08, alpha: alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: left + 3.5, y: baseY - 2.0, width: 4.5, height: 4.5))
        ctx.fillEllipse(in: CGRect(x: left + w - 8.0, y: baseY - 2.0, width: 4.5, height: 4.5))

        // Headlight & tail / brake light dots (赤信号や乗降停車中はブレーキランプがくっきり赤く光る！)
        if lighting.headlightAlpha > 0.05 {
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.98, blue: 0.82, alpha: 0.95 * alpha * lighting.headlightAlpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: frontX - 1.5, y: baseY + h * 0.32, width: 3.0, height: 2.4))
        }
        if car.isBraking {
            let brakeCenter = CGPoint(x: rearX, y: baseY + h * 0.42)
            if let bGrad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 1.0, green: 0.14, blue: 0.14, alpha: 0.55 * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.10, blue: 0.10, alpha: 0).cgColor
                ] as CFArray,
                locations: [0, 1]
            ) {
                ctx.drawRadialGradient(bGrad, startCenter: brakeCenter, startRadius: 0.5, endCenter: brakeCenter, endRadius: 8.5, options: [])
            }
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.18, blue: 0.16, alpha: 0.98 * alpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: rearX - 1.7, y: baseY + h * 0.30, width: 3.4, height: 2.8))
        } else if lighting.headlightAlpha > 0.05 {
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.22, blue: 0.18, alpha: 0.9 * alpha * lighting.headlightAlpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: rearX - 1.3, y: baseY + h * 0.32, width: 2.6, height: 2.2))
        }

        // 一時停車時のハザードランプ（前後オレンジ点滅）
        if car.hazardTimer > 0 && sin(clock * 8.5) > 0 {
            let hY = baseY + h * 0.28
            for hx in [frontX, rearX] {
                if let hGrad = CGGradient(
                    colorsSpace: MiniTownEngine.sharedRGB,
                    colors: [
                        NSColor(calibratedRed: 1.0, green: 0.64, blue: 0.10, alpha: 0.62 * alpha).cgColor,
                        NSColor(calibratedRed: 1.0, green: 0.56, blue: 0.08, alpha: 0).cgColor
                    ] as CFArray,
                    locations: [0, 1]
                ) {
                    ctx.drawRadialGradient(hGrad, startCenter: CGPoint(x: hx, y: hY), startRadius: 0.4, endCenter: CGPoint(x: hx, y: hY), endRadius: 7.5, options: [])
                }
                ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.16, alpha: 0.98 * alpha).cgColor)
                ctx.fillEllipse(in: CGRect(x: hx - 1.4, y: hY - 1.2, width: 2.8, height: 2.4))
            }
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
            let cs = MiniTownEngine.sharedRGB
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

    private func drawPerson(_ p: TownPerson, groundY: CGFloat, in ctx: CGContext, alpha: CGFloat, weather: WeatherType, daylightRim: CGFloat = 0, nightGlow: CGFloat = 0) {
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
        let dogGreetBow: CGFloat = (p.dogGreetPartnerID != nil && p.dogGreetTimer > 2.6 && p.dogGreetTimer < 3.6)
            ? sin(.pi * (p.dogGreetTimer - 2.6)) * 0.65 : 0
        let bowT: CGFloat = max(
            (chatting && p.chatTimer < 0.9) ? sin(.pi * (1 - max(0, p.chatTimer) / 0.9)) : 0,
            dogGreetBow
        )

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let onBench = p.benchIndex != nil && sit > 0.2
        let usingPhone = p.phoneTimer > 0 && !p.isShoveling && !p.isSweeping && p.buildingSnowmanID == nil && !chatting && (sit < 0.1 || onBench)
        let flirting = p.flirtTargetID != nil
        let stargazing = p.stargazeTimer > 0
        // Slight lean forward in snow/blizzard or when shoveling
        let shovelLean: CGFloat = p.isShoveling ? p.direction * (1.8 + cos(p.shovelPhase) * 1.4) : 0
        var leanX: CGFloat = p.isShoveling ? shovelLean : (weather.isSnowy ? p.direction * 1.6 : 0)
        if usingPhone { leanX += p.direction * 0.85 }
        if flirting { leanX += p.direction * (0.9 + max(0, sin(clock * 6.0)) * 0.9) }
        if p.isSprintingForTram { leanX += p.direction * 2.4 }
        if stargazing { leanX -= p.direction * 0.85 }
        if p.isShelteringRain { leanX += p.direction * 0.45 }
        if p.isSweeping { leanX = p.direction * (1.3 + sin(p.sweepPhase) * 1.0) }
        if p.trashDropPause > 0 { leanX += p.direction * 2.2 }
        if p.tipsyTimer > 0 && !still { leanX += sin(p.walkPhase * 0.65) * 2.0 }
        leanX += p.direction * (nod * 0.9 + bowT * 2.4)
        if still && !chatting && !p.isShoveling && !stargazing { leanX += sin(p.idlePhase) * 0.3 }
        leanX += sit * sin(p.idlePhase) * 0.5

        let seatLift: CGFloat = onBench ? 2.4 * sit : 0
        let hipY = baseY + h * 0.40 * (1 - 0.55 * sit) + seatLift + bob
        let shoulderY = baseY + h * (0.76 - 0.20 * sit) + seatLift + bob - bowT * 0.8 - (p.isShelteringRain ? 0.5 : 0)
        let headY = baseY + h * (0.90 - 0.22 * sit) + seatLift + bob - nod * 0.9 - bowT * 1.6 - (usingPhone ? 0.65 : 0) + (stargazing ? 0.55 : 0) - (p.isShelteringRain ? 0.5 : 0)

        // Legs (slightly lifted shade so dark backgrounds don't swallow silhouettes at night)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.25, blue: 0.34, alpha: alpha * 0.95).cgColor)
        ctx.setLineWidth(1.6)
        ctx.beginPath()
        if onBench {
            // Seated on a street bench with knees bent cleanly and feet on the ground
            let kneeX = baseX + p.direction * 3.1 * sit
            let kneeY = hipY - 0.4
            let footX = baseX + p.direction * 3.5 * sit
            ctx.move(to: CGPoint(x: baseX, y: hipY))
            ctx.addLine(to: CGPoint(x: kneeX, y: kneeY))
            ctx.addLine(to: CGPoint(x: footX, y: baseY + 0.3))
        } else if sit > 0.5 {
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

        // Coat / Torso (small tapered silhouette — ナンパ専任キャラはワインレッド系ジャケットでチャラく見分けやすく)
        let torsoColor = p.canFlirt
            ? NSColor(calibratedRed: 0.42, green: 0.16, blue: 0.28, alpha: alpha * 0.97).cgColor
            : NSColor(calibratedRed: 0.21, green: 0.24, blue: 0.34, alpha: alpha * 0.96).cgColor
        ctx.setFillColor(torsoColor)
        let coat = CGMutablePath()
        coat.move(to: CGPoint(x: baseX + leanX - 2.4, y: shoulderY))
        coat.addLine(to: CGPoint(x: baseX + leanX + 2.4, y: shoulderY))
        coat.addLine(to: CGPoint(x: baseX + 3.4, y: hipY - 1))
        coat.addLine(to: CGPoint(x: baseX - 3.4, y: hipY - 1))
        coat.closeSubpath()
        ctx.addPath(coat)
        ctx.fillPath()

        // チャラいナンパ師の胸元（開いた白T＋小さなゴールドのネックレス風アクセント）
        if p.canFlirt {
            let vNeck = CGMutablePath()
            vNeck.move(to: CGPoint(x: baseX + leanX - 1.0 + p.direction * 0.4, y: shoulderY))
            vNeck.addLine(to: CGPoint(x: baseX + leanX + 1.0 + p.direction * 0.4, y: shoulderY))
            vNeck.addLine(to: CGPoint(x: baseX + leanX + p.direction * 0.5, y: shoulderY - 2.6))
            vNeck.closeSubpath()
            ctx.setFillColor(NSColor(calibratedWhite: 0.95, alpha: alpha * 0.92).cgColor)
            ctx.addPath(vNeck)
            ctx.fillPath()

            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.32, alpha: alpha * 0.95).cgColor)
            ctx.fillEllipse(in: CGRect(x: baseX + leanX + p.direction * 0.5 - 0.55, y: shoulderY - 1.8, width: 1.1, height: 1.1))
        }

        // Head
        let headR: CGFloat = 2.5
        let headRect = CGRect(x: baseX + leanX - headR, y: headY - headR, width: headR * 2, height: headR * 2)
        ctx.setFillColor(NSColor(calibratedRed: 0.23, green: 0.26, blue: 0.35, alpha: alpha * 0.96).cgColor)
        ctx.fillEllipse(in: headRect)

        // ナンパ師の金髪ツンツンヘア＆サングラス
        if p.canFlirt {
            let hx = baseX + leanX
            let hair = CGMutablePath()
            hair.move(to: CGPoint(x: hx - 2.5, y: headY + 0.6))
            hair.addLine(to: CGPoint(x: hx - 1.7, y: headY + 3.4))
            hair.addLine(to: CGPoint(x: hx - 0.4, y: headY + 2.3))
            hair.addLine(to: CGPoint(x: hx + 0.6, y: headY + 3.8))
            hair.addLine(to: CGPoint(x: hx + 1.7, y: headY + 2.5))
            hair.addLine(to: CGPoint(x: hx + 2.8 * p.direction, y: headY + 2.8))
            hair.addLine(to: CGPoint(x: hx + 2.4, y: headY + 0.5))
            hair.closeSubpath()
            ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.80, blue: 0.34, alpha: alpha * 0.96).cgColor)
            ctx.addPath(hair)
            ctx.fillPath()

            // 小さな黒サングラス
            ctx.setFillColor(NSColor(calibratedWhite: 0.06, alpha: alpha * 0.95).cgColor)
            ctx.fill(CGRect(x: hx + (p.direction > 0 ? 0.1 : -2.2), y: headY - 0.4, width: 2.1, height: 1.0))
        }

        // 自販機のボタンを押す／下の取り出し口から缶を取る仕草
        if p.vendingIndex != nil {
            let reachLow = p.vendingTimer < 1.2
            let armY = reachLow ? (hipY - 1.2) : (shoulderY - 0.6)
            ctx.setStrokeColor(NSColor(calibratedRed: 0.23, green: 0.26, blue: 0.36, alpha: alpha * 0.96).cgColor)
            ctx.setLineWidth(1.25)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: baseX + leanX + p.direction * 1.0, y: shoulderY - 0.6))
            ctx.addLine(to: CGPoint(x: baseX + leanX + p.direction * 3.8, y: armY))
            ctx.strokePath()
        }

        // 自販機で買った缶コーヒーを手に持つ／ベンチでひと口飲む仕草
        if p.holdingDrinkTimer > 0 && p.vendingIndex == nil && !usingPhone {
            let sipping = onBench && sin(clock * 1.35 + p.idlePhase) > 0.45
            let canX = baseX + leanX + p.direction * (sipping ? 2.4 : 3.2)
            let canY = sipping ? (headY - 1.4) : (hipY + (onBench ? 0.6 : -0.6))
            if sipping {
                ctx.setStrokeColor(NSColor(calibratedRed: 0.23, green: 0.26, blue: 0.36, alpha: alpha * 0.96).cgColor)
                ctx.setLineWidth(1.2)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: baseX + leanX + p.direction * 0.8, y: shoulderY - 0.6))
                ctx.addLine(to: CGPoint(x: canX, y: canY))
                ctx.strokePath()
            }
            ctx.setFillColor(NSColor(calibratedRed: 0.88, green: 0.72, blue: 0.46, alpha: alpha * 0.95).cgColor)
            ctx.fill(CGRect(x: canX - 0.8, y: canY - 0.8, width: 1.6, height: 2.4))
        }

        // 朝のゴミ出し（白い縛りゴミ袋を下げて運ぶ）
        if p.trashDropSpotIndex != nil {
            let bagX = baseX + leanX + p.direction * (p.trashDropPause > 0 ? 4.2 : 3.2)
            let bagY = p.trashDropPause > 0 ? (baseY + 0.4) : (hipY - 4.0)
            ctx.setFillColor(NSColor(calibratedRed: 0.95, green: 0.97, blue: 0.99, alpha: alpha * 0.90).cgColor)
            ctx.fillEllipse(in: CGRect(x: bagX - 2.1, y: bagY, width: 4.2, height: 4.2))
            ctx.setStrokeColor(NSColor(calibratedWhite: 0.74, alpha: alpha * 0.65).cgColor)
            ctx.setLineWidth(0.55)
            ctx.strokeEllipse(in: CGRect(x: bagX - 2.1, y: bagY, width: 4.2, height: 4.2))
        }

        // リアルな日常属性の持ち物（会社員の白シャツ＆革ブリーフケース、学生のリュック、旅行者のキャリーケース）
        if p.groupSize == 1 && !p.isCouple && !p.canFlirt && !p.isShoveling && !p.isSweeping && sit < 0.3 {
            switch p.archetype {
            case .salaryman:
                // 胸元の控えめな白シャツVネック
                let vCollar = CGMutablePath()
                vCollar.move(to: CGPoint(x: baseX + leanX - 0.75 + p.direction * 0.35, y: shoulderY))
                vCollar.addLine(to: CGPoint(x: baseX + leanX + 0.75 + p.direction * 0.35, y: shoulderY))
                vCollar.addLine(to: CGPoint(x: baseX + leanX + p.direction * 0.4, y: shoulderY - 2.0))
                vCollar.closeSubpath()
                ctx.setFillColor(NSColor(calibratedWhite: 0.90, alpha: alpha * 0.85).cgColor)
                ctx.addPath(vCollar)
                ctx.fillPath()

                // 手に提げたダークブラウンの革ブリーフケース
                if p.bagTimer <= 0 {
                    let swing = still ? 0 : stride * 0.45
                    let bx = baseX + p.direction * 2.6 + swing
                    let by = hipY - 3.6
                    ctx.setFillColor(NSColor(calibratedRed: 0.24, green: 0.16, blue: 0.13, alpha: alpha * 0.95).cgColor)
                    ctx.addPath(CGPath(roundedRect: CGRect(x: bx - 2.2, y: by, width: 4.4, height: 3.1), cornerWidth: 0.6, cornerHeight: 0.6, transform: nil))
                    ctx.fillPath()
                    ctx.setStrokeColor(NSColor(calibratedWhite: 0.68, alpha: alpha * 0.35).cgColor)
                    ctx.setLineWidth(0.5)
                    ctx.stroke(CGRect(x: bx - 2.2, y: by, width: 4.4, height: 3.1))
                }
            case .student:
                // 背中のリュックサック
                let rx = baseX + leanX - p.direction * 2.7
                let ry = hipY + 0.4
                ctx.setFillColor(NSColor(calibratedRed: 0.16, green: 0.22, blue: 0.32, alpha: alpha * 0.96).cgColor)
                ctx.addPath(CGPath(roundedRect: CGRect(x: rx - 1.5, y: ry, width: 3.0, height: 4.8), cornerWidth: 1.0, cornerHeight: 1.0, transform: nil))
                ctx.fillPath()
                ctx.setStrokeColor(NSColor(calibratedRed: 0.82, green: 0.86, blue: 0.94, alpha: alpha * 0.32).cgColor)
                ctx.setLineWidth(0.5)
                ctx.stroke(CGRect(x: rx - 1.5, y: ry, width: 3.0, height: 4.8))
            case .traveler:
                // 後ろに引いて転がすキャリーケース
                let cx = baseX - p.direction * 6.8
                let cy = baseY + 1.0
                // 伸縮ハンドル
                ctx.setStrokeColor(NSColor(calibratedWhite: 0.72, alpha: alpha * 0.85).cgColor)
                ctx.setLineWidth(0.8)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: baseX - p.direction * 2.0, y: hipY - 0.5))
                ctx.addLine(to: CGPoint(x: cx + p.direction * 0.8, y: cy + 5.6))
                ctx.strokePath()
                // スーツケース本体
                ctx.setFillColor(NSColor(calibratedRed: 0.28, green: 0.32, blue: 0.40, alpha: alpha * 0.96).cgColor)
                ctx.addPath(CGPath(roundedRect: CGRect(x: cx - 2.2, y: cy, width: 4.4, height: 5.8), cornerWidth: 0.9, cornerHeight: 0.9, transform: nil))
                ctx.fillPath()
                ctx.setStrokeColor(NSColor(calibratedWhite: 0.84, alpha: alpha * 0.40).cgColor)
                ctx.setLineWidth(0.55)
                ctx.stroke(CGRect(x: cx - 2.2, y: cy, width: 4.4, height: 5.8))
                // 小さなキャスター
                ctx.setFillColor(NSColor(calibratedWhite: 0.10, alpha: alpha).cgColor)
                ctx.fillEllipse(in: CGRect(x: cx - 1.7, y: baseY, width: 1.3, height: 1.3))
                ctx.fillEllipse(in: CGRect(x: cx + 0.5, y: baseY, width: 1.3, height: 1.3))
            case .parentStroller:
                // 前方をゆっくり押すベビーカー（フード＆ハンドル＆2輪）
                let sx = baseX + p.direction * 7.6
                let sy = baseY + 1.4
                // 押す腕＆ハンドルフレーム
                ctx.setStrokeColor(NSColor(calibratedRed: 0.23, green: 0.26, blue: 0.35, alpha: alpha * 0.94).cgColor)
                ctx.setLineWidth(1.1)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: baseX + leanX + p.direction * 1.2, y: shoulderY - 0.8))
                ctx.addLine(to: CGPoint(x: sx - p.direction * 2.6, y: sy + 5.8))
                ctx.addLine(to: CGPoint(x: sx - p.direction * 0.8, y: sy + 1.0))
                ctx.move(to: CGPoint(x: sx - p.direction * 1.8, y: sy + 1.2))
                ctx.addLine(to: CGPoint(x: sx + p.direction * 2.2, y: sy + 1.2))
                ctx.strokePath()
                // シート＆丸い日よけフード
                ctx.setFillColor(NSColor(calibratedRed: 0.24, green: 0.28, blue: 0.38, alpha: alpha * 0.96).cgColor)
                ctx.addPath(CGPath(roundedRect: CGRect(x: sx - 2.6, y: sy + 1.6, width: 5.2, height: 3.4), cornerWidth: 1.2, cornerHeight: 1.2, transform: nil))
                ctx.fillPath()
                let hood = CGMutablePath()
                hood.addArc(center: CGPoint(x: sx - p.direction * 0.4, y: sy + 4.4), radius: 2.5, startAngle: 0, endAngle: .pi, clockwise: false)
                hood.closeSubpath()
                ctx.addPath(hood)
                ctx.setFillColor(NSColor(calibratedRed: 0.32, green: 0.36, blue: 0.48, alpha: alpha * 0.95).cgColor)
                ctx.fillPath()
                // 車輪
                ctx.setFillColor(NSColor(calibratedWhite: 0.10, alpha: alpha).cgColor)
                ctx.fillEllipse(in: CGRect(x: sx - 2.4, y: baseY, width: 1.8, height: 1.8))
                ctx.fillEllipse(in: CGRect(x: sx + 0.8, y: baseY, width: 1.8, height: 1.8))
            case .elderly:
                // 杖をついてマイペースに歩くお年寄り
                let caneTop = CGPoint(x: baseX + p.direction * 2.8, y: hipY + 0.8)
                let caneTip = CGPoint(x: baseX + p.direction * (4.6 + (still ? 0 : stride * 0.25)), y: baseY)
                ctx.setStrokeColor(NSColor(calibratedRed: 0.44, green: 0.30, blue: 0.18, alpha: alpha * 0.94).cgColor)
                ctx.setLineWidth(1.0)
                ctx.beginPath()
                ctx.move(to: caneTop)
                ctx.addLine(to: caneTip)
                ctx.strokePath()
            case .casual:
                break
            }
        }

        // タクシーを呼ぶために片手を高く挙げる仕草
        if p.isHailingTaxi {
            let wave = sin(clock * 6.5) * 0.8
            ctx.setStrokeColor(NSColor(calibratedRed: 0.23, green: 0.26, blue: 0.36, alpha: alpha * 0.96).cgColor)
            ctx.setLineWidth(1.35)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: baseX + leanX + p.direction * 1.0, y: shoulderY - 0.5))
            ctx.addLine(to: CGPoint(x: baseX + leanX + p.direction * (3.2 + wave * 0.5), y: headY + 4.4 + wave * 0.4))
            ctx.strokePath()
        }

        // 明るい時間〜夜まで、背景に埋もれない繊細な輪郭リムを入れる
        if daylightRim > 0.05 {
            let rimColor = NSColor(calibratedRed: 0.86, green: 0.91, blue: 0.98, alpha: alpha * 0.42 * daylightRim).cgColor
            ctx.setStrokeColor(rimColor)
            ctx.setLineWidth(0.7)
            ctx.addPath(coat)
            ctx.strokePath()
            ctx.strokeEllipse(in: headRect)
        }

        // 歩きスマホ（手元の小さな光る画面＋顔まわりを照らす淡い青白い光）
        if usingPhone {
            let phoneX = baseX + leanX + p.direction * 3.8
            let phoneY = shoulderY - 1.4

            // 画面から顔へ伸びる淡い青白い光（夜〜深夜ほどくっきり）
            let glowStrength = 0.35 + 0.65 * nightGlow
            let glowCenter = CGPoint(x: phoneX - p.direction * 0.8, y: phoneY + 1.4)
            if let grad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 0.70, green: 0.88, blue: 1.0, alpha: 0.46 * glowStrength * alpha).cgColor,
                    NSColor(calibratedRed: 0.62, green: 0.84, blue: 1.0, alpha: 0.14 * glowStrength * alpha).cgColor,
                    NSColor(calibratedRed: 0.55, green: 0.80, blue: 1.0, alpha: 0.0).cgColor
                ] as CFArray,
                locations: [0.0, 0.45, 1.0]
            ) {
                ctx.drawRadialGradient(grad, startCenter: glowCenter, startRadius: 0.4, endCenter: glowCenter, endRadius: 7.5, options: [])
            }

            // スマホを持つ腕
            ctx.setStrokeColor(NSColor(calibratedRed: 0.21, green: 0.24, blue: 0.34, alpha: alpha * 0.95).cgColor)
            ctx.setLineWidth(1.2)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: baseX + leanX + p.direction * 0.8, y: shoulderY - 0.8))
            ctx.addLine(to: CGPoint(x: phoneX - p.direction * 0.4, y: phoneY - 0.4))
            ctx.strokePath()

            // 小さな光るスマホ画面（少し傾けて持つ）
            ctx.saveGState()
            ctx.translateBy(x: phoneX, y: phoneY)
            ctx.rotate(by: -p.direction * 0.45)
            ctx.setFillColor(NSColor(calibratedRed: 0.84, green: 0.95, blue: 1.0, alpha: (0.78 + 0.20 * nightGlow) * alpha).cgColor)
            ctx.fill(CGRect(x: -0.65, y: -1.15, width: 1.3, height: 2.3))
            ctx.restoreGState()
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

        // 3〜4人グループ移動：先頭の後ろに仲間たちが歩調・身長・傘の色を少しずつずらしてワイワイ並んで歩く
        if p.groupSize >= 3 {
            let heightScales: [CGFloat] = [0.95, 1.03, 0.91]
            let phaseOffsets: [CGFloat] = [1.3, 2.5, 0.7]
            let coatShades: [(CGFloat, CGFloat, CGFloat)] = [
                (0.24, 0.22, 0.32),
                (0.19, 0.25, 0.31),
                (0.26, 0.21, 0.28)
            ]
            let hueShifts: [CGFloat] = [0.22, 0.48, 0.74]

            for k in 0..<(p.groupSize - 1) {
                let spacing: CGFloat = p.umbrellaOpen > 0.2 ? 9.5 : 6.6
                let gx = baseX - p.direction * (CGFloat(k + 1) * spacing)
                let gh = h * heightScales[k % heightScales.count]
                let gPhase = p.walkPhase + phaseOffsets[k % phaseOffsets.count]
                let gStride = still ? 0 : sin(gPhase) * 2.9
                let gBob = still ? 0 : abs(cos(gPhase)) * 0.95
                let chatNod = still ? 0 : max(0, sin(gPhase * 0.55 + CGFloat(k))) * 0.45
                let gHipY = baseY + gh * 0.40 + gBob
                let gShoulderY = baseY + gh * 0.76 + gBob
                let gHeadY = baseY + gh * 0.90 + gBob - chatNod

                // 脚
                ctx.setStrokeColor(NSColor(calibratedRed: 0.20, green: 0.23, blue: 0.32, alpha: alpha * 0.94).cgColor)
                ctx.setLineWidth(1.5)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: gx, y: gHipY))
                ctx.addLine(to: CGPoint(x: gx - gStride, y: baseY))
                ctx.move(to: CGPoint(x: gx, y: gHipY))
                ctx.addLine(to: CGPoint(x: gx + gStride, y: baseY))
                ctx.strokePath()

                // 胴体
                let cs = coatShades[k % coatShades.count]
                let gCoat = CGMutablePath()
                gCoat.move(to: CGPoint(x: gx + leanX - 2.2, y: gShoulderY))
                gCoat.addLine(to: CGPoint(x: gx + leanX + 2.2, y: gShoulderY))
                gCoat.addLine(to: CGPoint(x: gx + 3.2, y: gHipY - 1.0))
                gCoat.addLine(to: CGPoint(x: gx - 3.2, y: gHipY - 1.0))
                gCoat.closeSubpath()
                ctx.setFillColor(NSColor(calibratedRed: cs.0, green: cs.1, blue: cs.2, alpha: alpha * 0.95).cgColor)
                ctx.addPath(gCoat)
                ctx.fillPath()

                // 頭
                let ghr: CGFloat = 2.35
                let gHeadRect = CGRect(x: gx + leanX - ghr, y: gHeadY - ghr, width: ghr * 2, height: ghr * 2)
                ctx.setFillColor(NSColor(calibratedRed: 0.22, green: 0.25, blue: 0.34, alpha: alpha * 0.96).cgColor)
                ctx.fillEllipse(in: gHeadRect)

                if daylightRim > 0.05 {
                    let rimColor = NSColor(calibratedRed: 0.86, green: 0.91, blue: 0.98, alpha: alpha * 0.38 * daylightRim).cgColor
                    ctx.setStrokeColor(rimColor)
                    ctx.setLineWidth(0.65)
                    ctx.addPath(gCoat)
                    ctx.strokePath()
                    ctx.strokeEllipse(in: gHeadRect)
                }

                // 雨の日は仲間も各自カラフルな傘をさしてゾロゾロ歩く
                if p.umbrellaOpen > 0.05 {
                    let ur = 8.8 * p.umbrellaOpen
                    let uhX = gx + leanX + p.direction * 1.8
                    let uhY = gShoulderY - 1.0
                    let uDome = CGPoint(x: uhX, y: gHeadY + 6.2)
                    let uHue = (p.umbrellaHue + hueShifts[k % hueShifts.count]).truncatingRemainder(dividingBy: 1.0)

                    ctx.saveGState()
                    ctx.translateBy(x: uDome.x, y: uDome.y)
                    ctx.rotate(by: p.umbrellaTilt)

                    ctx.setStrokeColor(NSColor(calibratedWhite: 0.85, alpha: alpha * 0.78 * p.umbrellaOpen).cgColor)
                    ctx.setLineWidth(0.95)
                    ctx.beginPath()
                    ctx.move(to: CGPoint(x: 0, y: ur + 1.3))
                    ctx.addLine(to: CGPoint(x: 0, y: uhY - uDome.y))
                    ctx.strokePath()

                    ctx.setFillColor(NSColor(calibratedHue: uHue, saturation: 0.62, brightness: 0.86, alpha: alpha * 0.90 * p.umbrellaOpen).cgColor)
                    ctx.beginPath()
                    ctx.addArc(center: .zero, radius: ur, startAngle: 0, endAngle: .pi, clockwise: false)
                    ctx.closePath()
                    ctx.fillPath()
                    ctx.restoreGState()
                }
            }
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

        // 買い物帰りの小さな袋（コンビニ帰りは白いレジ袋、カフェ/本屋は茶色い紙袋）
        if p.bagTimer > 0 && !p.isShoveling && !p.isSweeping && p.buildingSnowmanID == nil {
            let bagSide: CGFloat = -p.direction
            let swingX = still ? 0 : -stride * 0.35
            let bx = baseX + bagSide * 3.6 + swingX
            let by = hipY - 3.0
            if p.bagIsWhiteKonbini {
                ctx.setFillColor(NSColor(calibratedRed: 0.94, green: 0.96, blue: 0.98, alpha: alpha * 0.88).cgColor)
                ctx.addPath(CGPath(roundedRect: CGRect(x: bx - 1.7, y: by, width: 3.4, height: 3.8), cornerWidth: 0.9, cornerHeight: 0.9, transform: nil))
                ctx.fillPath()
                ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: alpha * 0.75).cgColor)
                ctx.setLineWidth(0.65)
                ctx.beginPath()
                ctx.addArc(center: CGPoint(x: bx, y: by + 3.8), radius: 1.0, startAngle: 0, endAngle: .pi, clockwise: false)
                ctx.strokePath()
            } else {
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
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? MiniTownEngine.sharedRGB,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else { return nil }
        let col = { (a: CGFloat) in CGColor(red: 0.86, green: 0.87, blue: 0.92, alpha: a) }
        guard let g = CGGradient(
            colorsSpace: MiniTownEngine.sharedRGB,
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
            colorsSpace: MiniTownEngine.sharedRGB,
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

    private func drawSmoke(visMinX: CGFloat, visMaxX: CGFloat, in ctx: CGContext, alpha: CGFloat) {
        guard !smoke.isEmpty, let sprite = MiniTownEngine.smokeSprite else { return }
        for sp in smoke where sp.x >= visMinX && sp.x <= visMaxX {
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
            colorsSpace: MiniTownEngine.sharedRGB,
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
            colorsSpace: MiniTownEngine.sharedRGB,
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

    private func drawShopfront(_ b: TownBuilding, inShopCount: Int, isOpen: Bool, weather: WeatherType, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let shopLeft = b.x + 4
        let shopRight = b.x + b.width - 4
        let shopW = shopRight - shopLeft
        guard shopW >= 32 else { return }

        if b.shopKind == .izakaya {
            drawIzakayaFront(b, inShopCount: inShopCount, isOpen: isOpen, shopLeft: shopLeft, shopW: shopW, in: ctx, alpha: alpha, lighting: lighting)
            return
        }
        if b.shopKind == .laundromat {
            drawLaundromatFront(b, inShopCount: inShopCount, weather: weather, shopLeft: shopLeft, shopW: shopW, in: ctx, alpha: alpha, lighting: lighting)
            return
        }
        if b.shopKind == .convenience {
            drawConvenienceFront(b, inShopCount: inShopCount, shopLeft: shopLeft, shopW: shopW, in: ctx, alpha: alpha, lighting: lighting)
            return
        }
        if b.shopKind == .hotel {
            drawHotelFront(b, inShopCount: inShopCount, shopLeft: shopLeft, shopW: shopW, in: ctx, alpha: alpha, lighting: lighting)
            return
        }

        let cafeOpen = isOpen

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
                colorsSpace: MiniTownEngine.sharedRGB,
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

    /// 居酒屋（和風ひさし・赤ちょうちん・紺色の暖簾・格子窓越しのカウンター客）
    private func drawIzakayaFront(
        _ b: TownBuilding,
        inShopCount: Int,
        isOpen: Bool,
        shopLeft: CGFloat,
        shopW: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let doorCenterX = b.x + b.shopDoorOffset
        let doorW: CGFloat = 7.4
        let doorH: CGFloat = 13.5
        let winLeft = shopLeft + 0.8
        let winW = max(16, (doorCenterX - doorW * 0.5) - winLeft - 2.6)
        let winH: CGFloat = 11.8
        let winY: CGFloat = 2.2
        let winRect = CGRect(x: winLeft, y: winY, width: winW, height: winH)

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        if isOpen {
            // 温かい琥珀色の灯りが店先に漏れる
            let warmGlow = max(0.55, lighting.windowLightAlpha)
            if let grad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 1.0, green: 0.74, blue: 0.36, alpha: 0.28 * warmGlow * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.66, blue: 0.28, alpha: 0).cgColor
                ] as CFArray,
                locations: [0, 1]
            ) {
                let glowC = CGPoint(x: winLeft + winW * 0.5, y: winY + winH * 0.5)
                ctx.drawRadialGradient(grad, startCenter: glowC, startRadius: 2, endCenter: glowC, endRadius: winW * 0.95, options: [])
            }

            // すりガラス風の温かい格子窓ベース
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.42, alpha: (0.56 + 0.38 * warmGlow) * alpha).cgColor)
            ctx.fill(winRect)

            // 窓の中のカウンター＋グラスを傾けるシルエット
            ctx.saveGState()
            ctx.clip(to: winRect)
            let counterY = winY + 3.6
            ctx.setFillColor(NSColor(calibratedRed: 0.32, green: 0.19, blue: 0.11, alpha: alpha * 0.86).cgColor)
            ctx.fill(CGRect(x: winLeft, y: counterY - 1.0, width: winW, height: 1.1))

            let totalGuests = min(2, b.shopResidentGuests + inShopCount)
            let silColor = NSColor(calibratedRed: 0.20, green: 0.12, blue: 0.09, alpha: alpha * 0.86).cgColor
            let mugColor = NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.42, alpha: alpha * 0.95).cgColor
            let phase = b.shopCafePhase

            if totalGuests >= 1 {
                let gx = winLeft + winW * (totalGuests >= 2 ? 0.30 : 0.48)
                let drink = max(0, sin(phase * 0.78) - 0.50) / 0.50
                let nod = totalGuests >= 2 ? max(0, sin(phase * 3.1)) * 0.55 : 0
                drawCafeGuest(
                    seatX: gx, tableTopY: counterY, winBottomY: winY,
                    facing: 1, sip: drink, nod: nod,
                    phase: phase, silColor: silColor, cupColor: mugColor, alpha: alpha, in: ctx
                )
            }
            if totalGuests >= 2 && winW >= 20 {
                let gx = winLeft + winW * 0.72
                let drink = max(0, sin(phase * 0.74 + 2.4) - 0.54) / 0.46
                let nod = max(0, sin(phase * 3.1 + .pi)) * 0.55
                drawCafeGuest(
                    seatX: gx, tableTopY: counterY, winBottomY: winY,
                    facing: -1, sip: drink, nod: nod,
                    phase: phase + 1.5, silColor: silColor, cupColor: mugColor, alpha: alpha, in: ctx
                )
            }

            // 居酒屋らしい細い木製縦格子
            ctx.setStrokeColor(NSColor(calibratedRed: 0.26, green: 0.16, blue: 0.10, alpha: alpha * 0.62).cgColor)
            ctx.setLineWidth(0.7)
            var gx = winLeft + 3.5
            while gx < winLeft + winW - 2.0 {
                ctx.beginPath()
                ctx.move(to: CGPoint(x: gx, y: winY))
                ctx.addLine(to: CGPoint(x: gx, y: winY + winH))
                ctx.strokePath()
                gx += 4.2
            }
            ctx.restoreGState()
        } else {
            // 昼・朝は休業中（暗い格子戸）
            ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.18, alpha: alpha * 0.88).cgColor)
            ctx.fill(winRect)
            ctx.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.18, blue: 0.15, alpha: alpha * 0.7).cgColor)
            ctx.setLineWidth(0.65)
            var gx = winLeft + 3.5
            while gx < winLeft + winW - 2.0 {
                ctx.beginPath()
                ctx.move(to: CGPoint(x: gx, y: winY))
                ctx.addLine(to: CGPoint(x: gx, y: winY + winH))
                ctx.strokePath()
                gx += 4.2
            }
        }

        // 木枠
        ctx.setStrokeColor(NSColor(calibratedRed: 0.24, green: 0.15, blue: 0.10, alpha: alpha * 0.92).cgColor)
        ctx.setLineWidth(0.95)
        ctx.stroke(winRect)

        // 引き戸（営業中の出入り時に温かい光が漏れる）
        let doorRect = CGRect(x: doorCenterX - doorW * 0.5, y: 0.5, width: doorW, height: doorH)
        ctx.setFillColor(NSColor(calibratedRed: 0.22, green: 0.15, blue: 0.10, alpha: alpha * 0.95).cgColor)
        ctx.fill(doorRect)
        if isOpen && b.shopDoorOpen > 0.04 {
            let openW = (doorW - 1.2) * b.shopDoorOpen
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.80, blue: 0.44, alpha: (0.68 + 0.28 * b.shopDoorOpen) * alpha).cgColor)
            ctx.fill(CGRect(x: doorRect.minX + 0.6, y: 1.0, width: openW, height: doorH - 1.2))
        } else {
            let paneColor = isOpen
                ? NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.42, alpha: 0.55 * alpha)
                : NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.18, alpha: 0.82 * alpha)
            ctx.setFillColor(paneColor.cgColor)
            ctx.fill(CGRect(x: doorCenterX - 2.0, y: 6.5, width: 4.0, height: 5.5))
        }

        // 営業中のみ：入口に紺色の3分割暖簾（風でわずかに揺れる）
        if isOpen {
            let norenTop = doorH + 0.2
            let norenH: CGFloat = 4.6 * (1.0 - b.shopDoorOpen * 0.35)
            let sway = sin(clock * 2.4 + b.shopCafePhase) * 0.6 + windNow * 1.4
            let flaps = 3
            let flapW = (doorW + 0.6) / CGFloat(flaps)
            ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.20, blue: 0.38, alpha: alpha * 0.94).cgColor)
            for f in 0..<flaps {
                let fx = doorRect.minX - 0.3 + CGFloat(f) * flapW + 0.3
                let w = flapW - 0.6
                let p = CGMutablePath()
                p.move(to: CGPoint(x: fx, y: norenTop))
                p.addLine(to: CGPoint(x: fx + w, y: norenTop))
                p.addLine(to: CGPoint(x: fx + w + sway, y: norenTop - norenH))
                p.addLine(to: CGPoint(x: fx + sway, y: norenTop - norenH))
                p.closeSubpath()
                ctx.addPath(p)
                ctx.fillPath()
            }
        }

        // 和風のシンプルな濃い木目ひさし
        let eave = CGMutablePath()
        eave.move(to: CGPoint(x: shopLeft - 1.2, y: 14.5))
        eave.addLine(to: CGPoint(x: shopLeft + shopW + 1.2, y: 14.5))
        eave.addLine(to: CGPoint(x: shopLeft + shopW + 0.4, y: 17.8))
        eave.addLine(to: CGPoint(x: shopLeft - 0.4, y: 17.8))
        eave.closeSubpath()
        ctx.addPath(eave)
        ctx.setFillColor(NSColor(calibratedRed: 0.18, green: 0.13, blue: 0.11, alpha: alpha * 0.96).cgColor)
        ctx.fillPath()

        // 軒先の赤ちょうちん（営業中は温かい赤い光暈をまとって風で揺れる！）
        let lanternAnchor = CGPoint(x: shopLeft + 1.2, y: 14.4)
        let lSway = sin(clock * 2.1 + b.shopCafePhase) * 0.55 + windNow * 1.2
        let lanternCenter = CGPoint(x: lanternAnchor.x + lSway, y: lanternAnchor.y - 3.0)

        if isOpen {
            if let lGrad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 1.0, green: 0.28, blue: 0.18, alpha: 0.42 * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.24, blue: 0.14, alpha: 0.12 * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.20, blue: 0.10, alpha: 0.0).cgColor
                ] as CFArray,
                locations: [0.0, 0.45, 1.0]
            ) {
                ctx.drawRadialGradient(lGrad, startCenter: lanternCenter, startRadius: 1.0, endCenter: lanternCenter, endRadius: 15.0, options: [])
            }
        }

        // 提灯の吊り紐
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.18, alpha: alpha * 0.85).cgColor)
        ctx.setLineWidth(0.6)
        ctx.beginPath()
        ctx.move(to: lanternAnchor)
        ctx.addLine(to: CGPoint(x: lanternCenter.x, y: lanternCenter.y + 2.2))
        ctx.strokePath()

        // 提灯本体（縦長楕円）
        let lanternRect = CGRect(x: lanternCenter.x - 1.9, y: lanternCenter.y - 2.5, width: 3.8, height: 5.0)
        let lanternFill = isOpen
            ? NSColor(calibratedRed: 0.96, green: 0.22, blue: 0.16, alpha: alpha * 0.96)
            : NSColor(calibratedRed: 0.46, green: 0.16, blue: 0.14, alpha: alpha * 0.80)
        ctx.setFillColor(lanternFill.cgColor)
        ctx.fillEllipse(in: lanternRect)

        // 上下の黒いキャップ
        ctx.setFillColor(NSColor(calibratedWhite: 0.10, alpha: alpha * 0.92).cgColor)
        ctx.fill(CGRect(x: lanternCenter.x - 1.1, y: lanternCenter.y + 2.1, width: 2.2, height: 0.8))
        ctx.fill(CGRect(x: lanternCenter.x - 1.1, y: lanternCenter.y - 2.9, width: 2.2, height: 0.8))

        ctx.restoreGState()
    }

    /// 24時間コインランドリー（淡い青白い蛍光灯・くるくる回るドラム式洗濯機・待ち客）
    private func drawLaundromatFront(
        _ b: TownBuilding,
        inShopCount: Int,
        weather: WeatherType,
        shopLeft: CGFloat,
        shopW: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let doorCenterX = b.x + b.shopDoorOffset
        let doorW: CGFloat = 7.0
        let doorH: CGFloat = 13.5
        let winLeft = shopLeft + 0.8
        let winW = max(18, (doorCenterX - doorW * 0.5) - winLeft - 2.4)
        let winH: CGFloat = 12.2
        let winY: CGFloat = 2.0
        let winRect = CGRect(x: winLeft, y: winY, width: winW, height: winH)

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 24時間灯る涼しげな青白い蛍光灯の光（夜や深夜に歩道へうっすら漏れる）
        let glowStrength = max(0.42, lighting.lampGlowAlpha)
        if let grad = CGGradient(
            colorsSpace: MiniTownEngine.sharedRGB,
            colors: [
                NSColor(calibratedRed: 0.72, green: 0.90, blue: 1.0, alpha: 0.25 * glowStrength * alpha).cgColor,
                NSColor(calibratedRed: 0.68, green: 0.86, blue: 1.0, alpha: 0).cgColor
            ] as CFArray,
            locations: [0, 1]
        ) {
            let glowC = CGPoint(x: winLeft + winW * 0.5, y: winY + winH * 0.5)
            ctx.drawRadialGradient(grad, startCenter: glowC, startRadius: 2, endCenter: glowC, endRadius: winW * 0.95, options: [])
        }

        // クールホワイトの室内背景
        ctx.setFillColor(NSColor(calibratedRed: 0.84, green: 0.94, blue: 1.0, alpha: (0.48 + 0.44 * glowStrength) * alpha).cgColor)
        ctx.fill(winRect)

        // 窓の中をクリップしてドラム式洗濯機＋待ち客を描画
        ctx.saveGState()
        ctx.clip(to: winRect)

        // 天井の白い蛍光灯バー
        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.92 * alpha).cgColor)
        ctx.fill(CGRect(x: winLeft + 3.0, y: winY + winH - 1.4, width: winW - 6.0, height: 0.9))

        // ドラム式洗濯機（3〜4台）
        let machineW: CGFloat = 5.6
        let machineH: CGFloat = 7.4
        let gap: CGFloat = 1.1
        let machineCount = max(2, min(4, Int((winW - 2.0) / (machineW + gap))))
        let totalMW = CGFloat(machineCount) * machineW + CGFloat(machineCount - 1) * gap
        let startX = winLeft + (winW - totalMW) * 0.5
        let isWetWeather = weather.isRainy || weather.isSnowy
        let clothHues: [CGFloat] = [0.04, 0.58, 0.14, 0.86]

        for m in 0..<machineCount {
            let mx = startX + CGFloat(m) * (machineW + gap)
            let my = winY + 0.6

            // 白い洗濯機本体
            ctx.setFillColor(NSColor(calibratedRed: 0.94, green: 0.96, blue: 0.98, alpha: alpha * 0.95).cgColor)
            ctx.fill(CGRect(x: mx, y: my, width: machineW, height: machineH))
            ctx.setStrokeColor(NSColor(calibratedRed: 0.55, green: 0.66, blue: 0.76, alpha: alpha * 0.75).cgColor)
            ctx.setLineWidth(0.55)
            ctx.stroke(CGRect(x: mx, y: my, width: machineW, height: machineH))

            // 運転中かどうか（雨・雪の日はフル稼働、晴れは1〜2台が回る）
            let spinning = isWetWeather || (m % 2 == 0) || (inShopCount > 0 && m == 1)

            // 小さな運転LEDドット
            let ledColor = spinning
                ? NSColor(calibratedRed: 0.22, green: 0.85, blue: 0.52, alpha: alpha * 0.95)
                : NSColor(calibratedWhite: 0.62, alpha: alpha * 0.6)
            ctx.setFillColor(ledColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: mx + machineW - 1.5, y: my + machineH - 1.4, width: 0.9, height: 0.9))

            // 丸いドラム窓
            let drumC = CGPoint(x: mx + machineW * 0.5, y: my + 3.2)
            let drumR: CGFloat = 1.9
            ctx.setFillColor(NSColor(calibratedRed: 0.22, green: 0.30, blue: 0.40, alpha: alpha * 0.85).cgColor)
            ctx.fillEllipse(in: CGRect(x: drumC.x - drumR, y: drumC.y - drumR, width: drumR * 2, height: drumR * 2))

            // くるくる回るカラフルな洗濯物のかたまり
            if spinning {
                let spinSpeed: CGFloat = (m % 2 == 0 ? 4.8 : -3.8)
                let ang = clock * spinSpeed + CGFloat(m) * 1.7
                let cx = drumC.x + cos(ang) * 0.75
                let cy = drumC.y + sin(ang) * 0.75
                ctx.setFillColor(NSColor(
                    calibratedHue: clothHues[m % clothHues.count],
                    saturation: 0.55,
                    brightness: 0.90,
                    alpha: alpha * 0.92
                ).cgColor)
                ctx.fillEllipse(in: CGRect(x: cx - 0.85, y: cy - 0.75, width: 1.7, height: 1.5))

                // 白い泡のきらめき
                let bx = drumC.x - cos(ang) * 0.65
                let by = drumC.y - sin(ang) * 0.65
                ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: alpha * 0.75).cgColor)
                ctx.fillEllipse(in: CGRect(x: bx - 0.5, y: by - 0.5, width: 1.0, height: 1.0))
            }

            // ドラム窓のシルバー枠
            ctx.setStrokeColor(NSColor(calibratedWhite: 0.78, alpha: alpha * 0.9).cgColor)
            ctx.setLineWidth(0.55)
            ctx.strokeEllipse(in: CGRect(x: drumC.x - drumR, y: drumC.y - drumR, width: drumR * 2, height: drumR * 2))
        }

        // 洗濯が終わるのを待つシルエット（誰か利用中のとき）
        let waitingGuests = min(1, (isWetWeather ? 1 : b.shopResidentGuests) + inShopCount)
        if waitingGuests >= 1 {
            let wx = winLeft + 3.2
            let silColor = NSColor(calibratedRed: 0.16, green: 0.22, blue: 0.30, alpha: alpha * 0.82).cgColor
            let sway = sin(b.shopCafePhase * 1.1) * 0.25
            ctx.setFillColor(silColor)
            ctx.fill(CGRect(x: wx - 1.5, y: winY, width: 3.0, height: 6.2))
            ctx.fillEllipse(in: CGRect(x: wx - 1.6 + sway, y: winY + 6.4, width: 3.2, height: 3.2))
        }

        // ガラス窓の淡い斜め反射
        ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.28 * alpha).cgColor)
        ctx.setLineWidth(1.2)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: winLeft + 2.5, y: winY + winH - 1.0))
        ctx.addLine(to: CGPoint(x: winLeft + 6.5, y: winY + winH - 5.0))
        ctx.strokePath()
        ctx.restoreGState()

        // シルバーのアルミ窓枠
        ctx.setStrokeColor(NSColor(calibratedRed: 0.42, green: 0.52, blue: 0.62, alpha: alpha * 0.90).cgColor)
        ctx.setLineWidth(0.9)
        ctx.stroke(winRect)

        // 自動ドア風のガラスドア
        let doorRect = CGRect(x: doorCenterX - doorW * 0.5, y: 0.5, width: doorW, height: doorH)
        ctx.setFillColor(NSColor(calibratedRed: 0.78, green: 0.92, blue: 1.0, alpha: (0.45 + 0.38 * max(glowStrength, b.shopDoorOpen)) * alpha).cgColor)
        ctx.fill(doorRect)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.42, green: 0.52, blue: 0.62, alpha: alpha * 0.92).cgColor)
        ctx.setLineWidth(0.9)
        ctx.stroke(doorRect)

        // 清潔感のある淡い水色＆白のフラット看板バー（文字なし・丸いドラムモチーフ）
        let signRect = CGRect(x: shopLeft, y: 14.6, width: shopW, height: 3.4)
        ctx.setFillColor(NSColor(calibratedRed: 0.32, green: 0.62, blue: 0.84, alpha: alpha * 0.92).cgColor)
        ctx.addPath(CGPath(roundedRect: signRect, cornerWidth: 1.0, cornerHeight: 1.0, transform: nil))
        ctx.fillPath()

        // 看板上の白い丸モチーフ（洗濯機ドラムのピクト）
        let badgeC = CGPoint(x: shopLeft + 4.5, y: 16.3)
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.98, alpha: alpha * 0.9).cgColor)
        ctx.setLineWidth(0.85)
        ctx.strokeEllipse(in: CGRect(x: badgeC.x - 1.1, y: badgeC.y - 1.1, width: 2.2, height: 2.2))

        ctx.restoreGState()
    }

    /// 24時間営業コンビニ（日本の定番3色ライン看板・明るい白色蛍光灯・雑誌棚＆陳列棚・自動ドア）
    private func drawConvenienceFront(
        _ b: TownBuilding,
        inShopCount: Int,
        shopLeft: CGFloat,
        shopW: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let doorCenterX = b.x + b.shopDoorOffset
        let doorW: CGFloat = 7.4
        let doorH: CGFloat = 13.5
        let winLeft = shopLeft + 0.8
        let winW = max(18, (doorCenterX - doorW * 0.5) - winLeft - 2.2)
        let winH: CGFloat = 12.2
        let winY: CGFloat = 2.0
        let winRect = CGRect(x: winLeft, y: winY, width: winW, height: winH)

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 24時間明るく歩道を照らすコンビニの白い蛍光灯ハロー
        let glowStrength = max(0.55, lighting.lampGlowAlpha)
        if let grad = CGGradient(
            colorsSpace: MiniTownEngine.sharedRGB,
            colors: [
                NSColor(calibratedRed: 0.96, green: 0.98, blue: 1.0, alpha: 0.30 * glowStrength * alpha).cgColor,
                NSColor(calibratedRed: 0.90, green: 0.96, blue: 1.0, alpha: 0).cgColor
            ] as CFArray,
            locations: [0, 1]
        ) {
            let glowC = CGPoint(x: winLeft + winW * 0.5, y: winY + winH * 0.5)
            ctx.drawRadialGradient(grad, startCenter: glowC, startRadius: 2, endCenter: glowC, endRadius: winW * 1.05, options: [])
        }

        // 明るい清潔感のある店内背景
        ctx.setFillColor(NSColor(calibratedRed: 0.95, green: 0.98, blue: 1.0, alpha: (0.62 + 0.34 * glowStrength) * alpha).cgColor)
        ctx.fill(winRect)

        ctx.saveGState()
        ctx.clip(to: winRect)

        // 天井の明るい蛍光灯バー
        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.96 * alpha).cgColor)
        ctx.fill(CGRect(x: winLeft + 2.0, y: winY + winH - 1.3, width: winW - 4.0, height: 1.0))

        // 窓際の低い雑誌ラック＆カラフルな表紙ドット
        ctx.setFillColor(NSColor(calibratedRed: 0.72, green: 0.76, blue: 0.80, alpha: 0.9 * alpha).cgColor)
        ctx.fill(CGRect(x: winLeft + 1.0, y: winY, width: winW * 0.52, height: 4.0))
        let magColors: [NSColor] = [
            NSColor(calibratedRed: 0.92, green: 0.34, blue: 0.32, alpha: 0.85 * alpha),
            NSColor(calibratedRed: 0.28, green: 0.66, blue: 0.92, alpha: 0.85 * alpha),
            NSColor(calibratedRed: 0.96, green: 0.78, blue: 0.24, alpha: 0.85 * alpha),
            NSColor(calibratedRed: 0.32, green: 0.78, blue: 0.46, alpha: 0.85 * alpha)
        ]
        var mx = winLeft + 2.0
        var mIdx = 0
        while mx < winLeft + winW * 0.52 - 2.2 {
            ctx.setFillColor(magColors[mIdx % magColors.count].cgColor)
            ctx.fill(CGRect(x: mx, y: winY + 1.6, width: 1.8, height: 2.2))
            mx += 2.5
            mIdx += 1
        }

        // 奥の陳列棚シルエット
        ctx.setFillColor(NSColor(calibratedRed: 0.54, green: 0.60, blue: 0.68, alpha: 0.55 * alpha).cgColor)
        ctx.fill(CGRect(x: winLeft + winW * 0.58, y: winY, width: winW * 0.36, height: 7.4))

        // 雑誌コーナーや棚の前で商品を見る客シルエット
        let guests = min(1, b.shopResidentGuests + inShopCount)
        if guests >= 1 {
            let gx = winLeft + winW * 0.36 + sin(b.shopCafePhase * 0.7) * 1.4
            ctx.setFillColor(NSColor(calibratedRed: 0.16, green: 0.20, blue: 0.28, alpha: 0.80 * alpha).cgColor)
            ctx.fill(CGRect(x: gx - 1.5, y: winY, width: 3.0, height: 6.4))
            ctx.fillEllipse(in: CGRect(x: gx - 1.5, y: winY + 6.6, width: 3.0, height: 3.0))
        }

        ctx.restoreGState()

        // アルミ窓枠
        ctx.setStrokeColor(NSColor(calibratedRed: 0.44, green: 0.48, blue: 0.54, alpha: alpha * 0.92).cgColor)
        ctx.setLineWidth(0.9)
        ctx.stroke(winRect)

        // 自動ドア（開閉時に明るい白い光）
        let doorRect = CGRect(x: doorCenterX - doorW * 0.5, y: 0.5, width: doorW, height: doorH)
        ctx.setFillColor(NSColor(calibratedRed: 0.92, green: 0.97, blue: 1.0, alpha: (0.56 + 0.38 * max(glowStrength, b.shopDoorOpen)) * alpha).cgColor)
        ctx.fill(doorRect)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.44, green: 0.48, blue: 0.54, alpha: alpha * 0.92).cgColor)
        ctx.setLineWidth(0.9)
        ctx.stroke(doorRect)

        // 看板バー（白地＋日本のコンビニらしい3色水平ストライプ・文字なし）
        let signRect = CGRect(x: shopLeft - 0.5, y: 14.5, width: shopW + 1.0, height: 3.8)
        ctx.setFillColor(NSColor(calibratedWhite: 0.97, alpha: alpha * 0.95).cgColor)
        ctx.fill(signRect)
        // 緑・オレンジ・赤の極細3色ライン
        ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.66, blue: 0.38, alpha: alpha * 0.94).cgColor)
        ctx.fill(CGRect(x: signRect.minX, y: signRect.maxY - 1.1, width: signRect.width, height: 1.1))
        ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.54, blue: 0.16, alpha: alpha * 0.94).cgColor)
        ctx.fill(CGRect(x: signRect.minX, y: signRect.minY + 1.3, width: signRect.width, height: 0.95))
        ctx.setFillColor(NSColor(calibratedRed: 0.88, green: 0.22, blue: 0.22, alpha: alpha * 0.94).cgColor)
        ctx.fill(CGRect(x: signRect.minX, y: signRect.minY, width: signRect.width, height: 0.95))

        ctx.restoreGState()
    }

    /// ネオン街のホテル入口（ピンク/パープルのネオンアーチ・空室/満室ランプ・入店時の上階カーテン越しシルエット）
    private func drawHotelFront(
        _ b: TownBuilding,
        inShopCount: Int,
        shopLeft: CGFloat,
        shopW: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let doorCenterX = b.x + b.shopDoorOffset
        let doorW: CGFloat = 11.2
        let doorH: CGFloat = 13.8
        let neonStrength = max(0, min(1, (lighting.lampGlowAlpha - 0.15) / 0.65))
        let neonHue = b.shopAwningHue
        let isOccupied = inShopCount > 0

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 入口まわりのやわらかなネオン光暈（夜〜深夜にふわっと灯る）
        if neonStrength > 0.04, let grad = CGGradient(
            colorsSpace: MiniTownEngine.sharedRGB,
            colors: [
                NSColor(calibratedHue: neonHue, saturation: 0.85, brightness: 1.0, alpha: 0.30 * neonStrength * alpha).cgColor,
                NSColor(calibratedHue: neonHue, saturation: 0.80, brightness: 0.95, alpha: 0.08 * neonStrength * alpha).cgColor,
                NSColor(calibratedHue: neonHue, saturation: 0.80, brightness: 0.95, alpha: 0.0).cgColor
            ] as CFArray,
            locations: [0.0, 0.45, 1.0]
        ) {
            let glowC = CGPoint(x: doorCenterX, y: 11.0)
            ctx.drawRadialGradient(grad, startCenter: glowC, startRadius: 2.0, endCenter: glowC, endRadius: 24.0, options: [])
        }

        // 少し奥まったエントランス枠
        let frameRect = CGRect(x: doorCenterX - doorW * 0.5 - 2.0, y: 0.5, width: doorW + 4.0, height: doorH + 2.5)
        ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.10, blue: 0.16, alpha: alpha * 0.94).cgColor)
        ctx.addPath(CGPath(roundedRect: frameRect, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil))
        ctx.fillPath()

        // 入口ドア（カップルが出入りするとき温かなローズピンクの光が漏れる）
        let doorRect = CGRect(x: doorCenterX - doorW * 0.5, y: 0.5, width: doorW, height: doorH)
        let interiorAlpha = (0.28 + 0.42 * neonStrength + 0.25 * b.shopDoorOpen) * alpha
        ctx.setFillColor(NSColor(calibratedHue: neonHue, saturation: 0.55, brightness: 0.42 + 0.45 * b.shopDoorOpen, alpha: interiorAlpha).cgColor)
        ctx.addPath(CGPath(roundedRect: doorRect, cornerWidth: 2.6, cornerHeight: 2.6, transform: nil))
        ctx.fillPath()

        // のれん風の控えめなパーテーションライン（ドアが閉まっているとき）
        if b.shopDoorOpen < 0.7 {
            ctx.setStrokeColor(NSColor(calibratedWhite: 0.16, alpha: alpha * 0.7 * (1 - b.shopDoorOpen)).cgColor)
            ctx.setLineWidth(0.75)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: doorCenterX, y: 1.0))
            ctx.addLine(to: CGPoint(x: doorCenterX, y: doorH))
            ctx.strokePath()
        }

        // エントランス上のネオンアーチ
        let archR = doorW * 0.5 + 2.4
        let archCenter = CGPoint(x: doorCenterX, y: doorH - 2.0)
        if neonStrength > 0.04 {
            // 外側ネオンチューブ
            ctx.setStrokeColor(NSColor(calibratedHue: neonHue, saturation: 0.88, brightness: 1.0, alpha: 0.88 * neonStrength * alpha).cgColor)
            ctx.setLineWidth(1.9)
            ctx.beginPath()
            ctx.addArc(center: archCenter, radius: archR, startAngle: 0, endAngle: .pi, clockwise: false)
            ctx.strokePath()

            // 内側ホワイト芯
            ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.65 * neonStrength * alpha).cgColor)
            ctx.setLineWidth(0.7)
            ctx.beginPath()
            ctx.addArc(center: archCenter, radius: archR, startAngle: 0, endAngle: .pi, clockwise: false)
            ctx.strokePath()
        } else {
            ctx.setStrokeColor(NSColor(calibratedWhite: 0.32, alpha: alpha * 0.6).cgColor)
            ctx.setLineWidth(1.1)
            ctx.beginPath()
            ctx.addArc(center: archCenter, radius: archR, startAngle: 0, endAngle: .pi, clockwise: false)
            ctx.strokePath()
        }

        // 左脇の小さなウォールライト
        let leftLightX = doorCenterX - (doorW * 0.5 + 4.4)
        ctx.setFillColor(NSColor(
            calibratedHue: neonHue,
            saturation: neonStrength > 0.1 ? 0.65 : 0.15,
            brightness: neonStrength > 0.1 ? 1.0 : 0.45,
            alpha: (0.45 + 0.50 * neonStrength) * alpha
        ).cgColor)
        ctx.fillEllipse(in: CGRect(x: leftLightX - 1.1, y: 8.4, width: 2.2, height: 2.2))

        // 右脇の空室／満室カラーランプパネル（文字なし：上＝満室ピンク赤、下＝空室シアン青）
        let panelX = doorCenterX + (doorW * 0.5 + 3.2)
        let panelRect = CGRect(x: panelX, y: 5.2, width: 3.2, height: 6.4)
        ctx.setFillColor(NSColor(calibratedRed: 0.10, green: 0.10, blue: 0.14, alpha: alpha * 0.94).cgColor)
        ctx.addPath(CGPath(roundedRect: panelRect, cornerWidth: 0.8, cornerHeight: 0.8, transform: nil))
        ctx.fillPath()

        let busyCenter = CGPoint(x: panelRect.midX, y: panelRect.maxY - 1.7)
        let freeCenter = CGPoint(x: panelRect.midX, y: panelRect.minY + 1.7)
        let activeLampC = isOccupied ? busyCenter : freeCenter
        let activeLampColor = isOccupied
            ? NSColor(calibratedRed: 1.0, green: 0.26, blue: 0.48, alpha: alpha)
            : NSColor(calibratedRed: 0.24, green: 0.86, blue: 1.0, alpha: alpha)

        // 点灯側ランプの小さな光暈
        if let lampGrad = CGGradient(
            colorsSpace: MiniTownEngine.sharedRGB,
            colors: [
                activeLampColor.withAlphaComponent(0.55 * (0.45 + 0.55 * neonStrength) * alpha).cgColor,
                activeLampColor.withAlphaComponent(0).cgColor
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawRadialGradient(lampGrad, startCenter: activeLampC, startRadius: 0.4, endCenter: activeLampC, endRadius: 5.2, options: [])
        }

        // 上ドット（満室：ピンク赤）
        ctx.setFillColor(
            isOccupied
                ? NSColor(calibratedRed: 1.0, green: 0.30, blue: 0.52, alpha: 0.98 * alpha).cgColor
                : NSColor(calibratedRed: 0.32, green: 0.14, blue: 0.20, alpha: 0.55 * alpha).cgColor
        )
        ctx.fillEllipse(in: CGRect(x: busyCenter.x - 0.95, y: busyCenter.y - 0.95, width: 1.9, height: 1.9))

        // 下ドット（空室：シアン青）
        ctx.setFillColor(
            !isOccupied
                ? NSColor(calibratedRed: 0.28, green: 0.90, blue: 1.0, alpha: 0.96 * alpha).cgColor
                : NSColor(calibratedRed: 0.12, green: 0.24, blue: 0.30, alpha: 0.55 * alpha).cgColor
        )
        ctx.fillEllipse(in: CGRect(x: freeCenter.x - 0.95, y: freeCenter.y - 0.95, width: 1.9, height: 1.9))

        // カップル入店中：上の階の窓で時間経過とともにミニストーリーが展開（乾杯・カーテン閉め・寄り添い＆ハート・消灯・夜景見物）
        if isOccupied && b.height >= 38 {
            drawHotelWindowStory(b, neonStrength: neonStrength, in: ctx, alpha: alpha)
        }

        ctx.restoreGState()
    }

    /// ホテル上階の窓ミニストーリー（入店からの経過時間 b.shopCafePhase と hotelSceneVariant で演出変化）
    private func drawHotelWindowStory(
        _ b: TownBuilding,
        neonStrength: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat
    ) {
        let winW = min(14.5, max(11.0, b.width * 0.28))
        let winH: CGFloat = 11.0
        let winX = b.x + b.width * 0.5 - winW * 0.5
        let winY = max(23.0, min(b.height - 23.0, b.height * 0.48))
        let winRect = CGRect(x: winX, y: winY, width: winW, height: winH)

        let t = b.shopCafePhase
        let variant = b.hotelSceneVariant % 3

        enum HotelStage {
            case toast          // 乾杯
            case windowView     // 窓辺で夜景見物
            case closingCurtain // カーテンをすっと閉める
            case cuddle         // 寄り添い＆ハート
            case lightsOut      // パッと消灯（ベッドサイドランプのみ）
        }

        let stage: HotelStage
        let curtainProgress: CGFloat // 0 = 開, 1 = ほぼ閉
        let moodPink: CGFloat        // 0 = 温かなアンバー, 1 = ローズピンク
        let isDark: Bool

        switch variant {
        case 0:
            // パターン0: 乾杯 → カーテン＆寄り添い → パッと消灯 → 退室前に点灯
            if t < 4.0 {
                stage = .toast
                curtainProgress = 0.15
                moodPink = 0.15
                isDark = false
            } else if t < 8.5 {
                stage = .cuddle
                curtainProgress = min(0.82, 0.15 + (t - 4.0) * 0.45)
                moodPink = min(1.0, 0.15 + (t - 4.0) * 0.6)
                isDark = false
            } else if t < 12.2 {
                stage = .lightsOut
                curtainProgress = 0.85
                moodPink = 1.0
                isDark = true
            } else {
                stage = .cuddle
                curtainProgress = 0.35
                moodPink = 0.3
                isDark = false
            }
        case 1:
            // パターン1: カーテンをすっと閉める → 寄り添い → 消灯
            if t < 3.2 {
                stage = .closingCurtain
                curtainProgress = min(0.88, max(0.05, (t - 0.8) / 2.2))
                moodPink = min(1.0, t / 3.0)
                isDark = false
            } else if t < 8.5 {
                stage = .cuddle
                curtainProgress = 0.88
                moodPink = 1.0
                isDark = false
            } else {
                stage = .lightsOut
                curtainProgress = 0.90
                moodPink = 1.0
                isDark = true
            }
        default:
            // パターン2: 窓辺で夜景を眺める → 乾杯 → 寄り添い
            if t < 4.2 {
                stage = .windowView
                curtainProgress = 0.08
                moodPink = 0.25
                isDark = false
            } else if t < 8.2 {
                stage = .toast
                curtainProgress = 0.20
                moodPink = 0.55
                isDark = false
            } else {
                stage = .cuddle
                curtainProgress = min(0.75, 0.20 + (t - 8.2) * 0.35)
                moodPink = 1.0
                isDark = false
            }
        }

        // 1. 窓の外への光暈（消灯中はぐっと控えめ）
        let glowR: CGFloat = 1.0
        let glowG: CGFloat = 0.82 - 0.34 * moodPink
        let glowB: CGFloat = 0.54 + 0.20 * moodPink
        if !isDark, let winGrad = CGGradient(
            colorsSpace: MiniTownEngine.sharedRGB,
            colors: [
                NSColor(calibratedRed: glowR, green: glowG, blue: glowB, alpha: 0.34 * (0.45 + 0.55 * neonStrength) * alpha).cgColor,
                NSColor(calibratedRed: glowR, green: glowG, blue: glowB, alpha: 0).cgColor
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            let wc = CGPoint(x: winRect.midX, y: winRect.midY)
            ctx.drawRadialGradient(winGrad, startCenter: wc, startRadius: 1.5, endCenter: wc, endRadius: 14.5, options: [])
        }

        // 2. 室内背景（アンバー ⇔ ローズピンク ⇔ 消灯時のダークバイオレット）
        if isDark {
            ctx.setFillColor(NSColor(calibratedRed: 0.14, green: 0.10, blue: 0.20, alpha: 0.92 * alpha).cgColor)
            ctx.fill(winRect)
        } else {
            let bgR: CGFloat = 1.0
            let bgG: CGFloat = 0.84 - 0.22 * moodPink
            let bgB: CGFloat = 0.56 + 0.24 * moodPink
            ctx.setFillColor(NSColor(calibratedRed: bgR, green: bgG, blue: bgB, alpha: (0.66 + 0.30 * neonStrength) * alpha).cgColor)
            ctx.fill(winRect)
        }

        // 3. 窓の中をクリップしてアクションシルエット＋カーテンを描画
        ctx.saveGState()
        ctx.clip(to: winRect)

        let silColor = NSColor(calibratedRed: 0.22, green: 0.12, blue: 0.20, alpha: 0.78 * alpha).cgColor

        switch stage {
        case .toast:
            // 向かい合って小さなグラスを掲げて乾杯！
            let clinkCycle = sin(t * 2.4)
            let lift = max(0, clinkCycle) // 0...1 グラスを持ち上げる
            let p1X = winRect.midX - 3.0
            let p2X = winRect.midX + 3.0

            ctx.setFillColor(silColor)
            // 左の人
            ctx.fill(CGRect(x: p1X - 1.6, y: winY, width: 3.2, height: 5.5))
            ctx.fillEllipse(in: CGRect(x: p1X - 1.4, y: winY + 5.7, width: 2.8, height: 2.8))
            // 右の人
            ctx.fill(CGRect(x: p2X - 1.6, y: winY, width: 3.2, height: 5.1))
            ctx.fillEllipse(in: CGRect(x: p2X - 1.35, y: winY + 5.3, width: 2.7, height: 2.7))

            // 乾杯する腕
            let glassY = winY + 4.8 + lift * 1.4
            let g1X = p1X + 1.8 + lift * 0.7
            let g2X = p2X - 1.8 - lift * 0.7
            ctx.setStrokeColor(silColor)
            ctx.setLineWidth(0.95)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: p1X + 0.8, y: winY + 4.4))
            ctx.addLine(to: CGPoint(x: g1X, y: glassY))
            ctx.move(to: CGPoint(x: p2X - 0.8, y: winY + 4.1))
            ctx.addLine(to: CGPoint(x: g2X, y: glassY))
            ctx.strokePath()

            // 小さなグラス＋乾杯の瞬間のキラッとした光
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.80, alpha: 0.92 * alpha).cgColor)
            ctx.fill(CGRect(x: g1X - 0.5, y: glassY, width: 1.0, height: 1.5))
            ctx.fill(CGRect(x: g2X - 0.5, y: glassY, width: 1.0, height: 1.5))
            if lift > 0.85 {
                let midG = CGPoint(x: winRect.midX, y: glassY + 1.5)
                ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.95 * alpha).cgColor)
                ctx.fillEllipse(in: CGRect(x: midG.x - 1.0, y: midG.y - 1.0, width: 2.0, height: 2.0))
            }

        case .windowView:
            // 2人並んで窓の外の夜景を眺める（ときどき顔を見合わせる）
            let lookTurn = sin(t * 1.5) * 0.35
            let p1X = winRect.midX - 2.3
            let p2X = winRect.midX + 2.3
            ctx.setFillColor(silColor)
            ctx.fill(CGRect(x: p1X - 1.6, y: winY, width: 3.2, height: 5.7))
            ctx.fillEllipse(in: CGRect(x: p1X - 1.45 + lookTurn, y: winY + 5.9, width: 2.9, height: 2.9))
            ctx.fill(CGRect(x: p2X - 1.5, y: winY, width: 3.0, height: 5.2))
            ctx.fillEllipse(in: CGRect(x: p2X - 1.35 - lookTurn, y: winY + 5.4, width: 2.7, height: 2.7))

        case .closingCurtain:
            // 1人が窓辺に手を伸ばしてカーテンをすっと閉める
            let p1X = winRect.midX - 2.2
            let p2X = winRect.midX + 2.2
            ctx.setFillColor(silColor)
            ctx.fill(CGRect(x: p1X - 1.6, y: winY, width: 3.2, height: 5.6))
            ctx.fillEllipse(in: CGRect(x: p1X - 1.4, y: winY + 5.8, width: 2.8, height: 2.8))
            // カーテンを引く腕
            ctx.setStrokeColor(silColor)
            ctx.setLineWidth(1.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: p1X + 0.8, y: winY + 4.8))
            ctx.addLine(to: CGPoint(x: winX + winW * (0.2 + 0.25 * curtainProgress), y: winY + 7.4))
            ctx.strokePath()
            // もう1人もそばに立っている
            ctx.fill(CGRect(x: p2X - 1.5, y: winY, width: 3.0, height: 5.2))
            ctx.fillEllipse(in: CGRect(x: p2X - 1.35, y: winY + 5.4, width: 2.7, height: 2.7))

        case .cuddle:
            // 2人がそっと肩を寄せ合うシルエット
            let sway = sin(t * 0.95) * 0.45
            let cx = winRect.midX + sway
            ctx.setFillColor(silColor)

            let p1X = cx - 1.6
            let p1Body = CGMutablePath()
            p1Body.move(to: CGPoint(x: p1X - 1.9, y: winY + 5.6))
            p1Body.addLine(to: CGPoint(x: p1X + 1.8, y: winY + 5.6))
            p1Body.addLine(to: CGPoint(x: p1X + 2.2, y: winY))
            p1Body.addLine(to: CGPoint(x: p1X - 2.2, y: winY))
            p1Body.closeSubpath()
            ctx.addPath(p1Body)
            ctx.fillPath()
            ctx.fillEllipse(in: CGRect(x: p1X - 1.5 + 0.35, y: winY + 5.8, width: 3.0, height: 3.0))

            let p2X = cx + 1.5
            let p2Body = CGMutablePath()
            p2Body.move(to: CGPoint(x: p2X - 1.7, y: winY + 5.1))
            p2Body.addLine(to: CGPoint(x: p2X + 1.8, y: winY + 5.1))
            p2Body.addLine(to: CGPoint(x: p2X + 2.1, y: winY))
            p2Body.addLine(to: CGPoint(x: p2X - 2.1, y: winY))
            p2Body.closeSubpath()
            ctx.addPath(p2Body)
            ctx.fillPath()
            ctx.fillEllipse(in: CGRect(x: p2X - 1.4 - 0.45, y: winY + 5.3, width: 2.8, height: 2.8))

        case .lightsOut:
            // 消灯中：部屋の隅に小さなベッドサイドランプの淡い灯りだけ
            let lampC = CGPoint(x: winX + winW - 2.4, y: winY + 2.2)
            if let dimGrad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.50, alpha: 0.36 * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.60, blue: 0.44, alpha: 0).cgColor
                ] as CFArray,
                locations: [0.0, 1.0]
            ) {
                ctx.drawRadialGradient(dimGrad, startCenter: lampC, startRadius: 0.4, endCenter: lampC, endRadius: 5.5, options: [])
            }
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.82, blue: 0.62, alpha: 0.75 * alpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: lampC.x - 0.7, y: lampC.y - 0.7, width: 1.4, height: 1.4))
        }

        // 4. 薄手のレースカーテンヴェール＋開閉する両端ドレープ
        if !isDark {
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.94, alpha: (0.14 + 0.16 * curtainProgress) * alpha).cgColor)
            ctx.fill(winRect)
        }
        let drapeW = 1.4 + curtainProgress * (winW * 0.34)
        let drapeColor = isDark
            ? NSColor(calibratedRed: 0.18, green: 0.12, blue: 0.24, alpha: 0.65 * alpha).cgColor
            : NSColor(calibratedRed: 0.78, green: 0.44, blue: 0.62, alpha: 0.46 * alpha).cgColor
        ctx.setFillColor(drapeColor)
        ctx.fill(CGRect(x: winX, y: winY, width: drapeW, height: winH))
        ctx.fill(CGRect(x: winX + winW - drapeW, y: winY, width: drapeW, height: winH))

        ctx.restoreGState()

        // 5. 窓枠
        ctx.setStrokeColor(NSColor(calibratedRed: 0.20, green: 0.14, blue: 0.24, alpha: alpha * 0.9).cgColor)
        ctx.setLineWidth(0.8)
        ctx.stroke(winRect)
    }

    // MARK: - 家族の生活が見える2階建て住宅（4部屋のシルエット窓）

    private func drawFamilyHouseWindows(
        _ b: TownBuilding,
        hour rawHour: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let hMod = rawHour.truncatingRemainder(dividingBy: 24.0)
        let hour = hMod < 0 ? hMod + 24.0 : hMod
        let phase = b.familyPhase

        let padX: CGFloat = 4.0
        let midGapTop: CGFloat = 4.0
        let doorGapBottom: CGFloat = 8.4 // 1階中央に玄関ドアを綺麗に収めるスペース
        let totalTopW = b.width - padX * 2 - midGapTop
        let totalBotW = b.width - padX * 2 - doorGapBottom
        guard totalTopW >= 32, totalBotW >= 28, b.height >= 42 else { return }

        let wTopL = totalTopW * 0.52
        let wTopR = totalTopW * 0.48
        let wBotL = totalBotW * 0.50
        let wBotR = totalBotW * 0.50
        let y1: CGFloat = 4.5
        let h1 = min(16.5, max(12.0, (b.height - 15.0) * 0.48))
        let y2 = y1 + h1 + 5.5
        let h2 = min(16.5, max(11.5, b.height - y2 - 4.5))

        let kitchenRect = CGRect(x: b.x + padX, y: y1, width: wBotL, height: h1)
        let livingRect  = CGRect(x: b.x + padX + wBotL + doorGapBottom, y: y1, width: wBotR, height: h1)
        let bathRect    = CGRect(x: b.x + padX, y: y2, width: wTopL, height: h2)
        let studyRect   = CGRect(x: b.x + padX + wTopL + midGapTop, y: y2, width: wTopR, height: h2)

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        drawKitchenDiningRoom(rect: kitchenRect, hour: hour, phase: phase, in: ctx, alpha: alpha, lighting: lighting)
        drawLivingTVRoom(rect: livingRect, hour: hour, phase: phase, in: ctx, alpha: alpha, lighting: lighting)
        drawBathroomShowerRoom(rect: bathRect, hour: hour, phase: phase, in: ctx, alpha: alpha, lighting: lighting)
        drawStudyDeskRoom(rect: studyRect, hour: hour, phase: phase, in: ctx, alpha: alpha, lighting: lighting)

        // 1階中央の小さな玄関ドア（朝・夕方に住人が出入りするとき温かな光が漏れる）
        let doorX = b.x + b.familyDoorOffset
        let doorW: CGFloat = 5.2
        let doorH: CGFloat = 9.2
        let doorRect = CGRect(x: doorX - doorW * 0.5, y: 0.5, width: doorW, height: doorH)
        ctx.setFillColor(NSColor(calibratedRed: 0.22, green: 0.16, blue: 0.13, alpha: alpha * 0.94).cgColor)
        ctx.fill(doorRect)
        if b.familyDoorOpen > 0.04 {
            let openW = (doorW - 1.0) * b.familyDoorOpen
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.86, blue: 0.54, alpha: (0.65 + 0.30 * b.familyDoorOpen) * alpha).cgColor)
            ctx.fill(CGRect(x: doorRect.minX + 0.5, y: 0.8, width: openW, height: doorH - 0.8))
        }
        ctx.setStrokeColor(NSColor(calibratedRed: 0.34, green: 0.27, blue: 0.22, alpha: alpha * 0.7).cgColor)
        ctx.setLineWidth(0.6)
        ctx.stroke(doorRect)

        ctx.restoreGState()
    }

    private func drawHouseWindowFrame(_ rect: CGRect, isLit: Bool, in ctx: CGContext, alpha: CGFloat) {
        ctx.setStrokeColor(NSColor(calibratedRed: 0.24, green: 0.19, blue: 0.16, alpha: alpha * 0.92).cgColor)
        ctx.setLineWidth(0.9)
        ctx.stroke(rect)

        ctx.setStrokeColor(NSColor(calibratedRed: 0.24, green: 0.19, blue: 0.16, alpha: alpha * (isLit ? 0.45 : 0.65)).cgColor)
        ctx.setLineWidth(0.55)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: rect.midX, y: rect.minY))
        ctx.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        ctx.strokePath()

        ctx.setFillColor(NSColor(calibratedRed: 0.28, green: 0.23, blue: 0.20, alpha: alpha * 0.90).cgColor)
        ctx.fill(CGRect(x: rect.minX - 0.8, y: rect.minY - 1.1, width: rect.width + 1.6, height: 1.1))
    }

    /// 1階 左：キッチン＆ダイニング（朝・夕方は料理＆湯気、夜は家族3人で食卓＆談笑、昼はお茶、深夜は消灯）
    private func drawKitchenDiningRoom(
        rect: CGRect,
        hour: CGFloat,
        phase: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let isCooking = (hour >= 6.0 && hour < 8.8) || (hour >= 16.2 && hour < 19.2)
        let isDinner  = (hour >= 19.2 && hour < 22.8)
        let isDayTea  = (hour >= 8.8 && hour < 16.2)
        let isLit = isCooking || isDinner || isDayTea

        if isLit {
            let glow = max(0.38, lighting.windowLightAlpha)
            if lighting.lampGlowAlpha > 0.15, let g = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.50, alpha: 0.22 * glow * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.42, alpha: 0).cgColor
                ] as CFArray,
                locations: [0, 1]
            ) {
                let c = CGPoint(x: rect.midX, y: rect.midY)
                ctx.drawRadialGradient(g, startCenter: c, startRadius: 1, endCenter: c, endRadius: rect.width * 0.95, options: [])
            }
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.87, blue: 0.58, alpha: (0.56 + 0.36 * glow) * alpha).cgColor)
            ctx.fill(rect)
        } else {
            ctx.setFillColor(NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.18, alpha: alpha * 0.88).cgColor)
            ctx.fill(rect)
            drawHouseWindowFrame(rect, isLit: false, in: ctx, alpha: alpha)
            return
        }

        ctx.saveGState()
        ctx.clip(to: rect)
        let sil = NSColor(calibratedRed: 0.20, green: 0.14, blue: 0.11, alpha: 0.84 * alpha).cgColor

        if isCooking {
            let counterY = rect.minY + 5.0
            ctx.setFillColor(NSColor(calibratedRed: 0.34, green: 0.22, blue: 0.15, alpha: 0.85 * alpha).cgColor)
            ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width * 0.58, height: 5.0))

            let stoveX = rect.minX + rect.width * 0.28
            let flicker = 0.7 + 0.3 * sin(phase * 11.0)
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.52, blue: 0.16, alpha: 0.90 * flicker * alpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: stoveX - 1.4, y: counterY - 0.2, width: 2.8, height: 1.6))

            let toss = max(0, sin(phase * 3.8)) * 1.1
            let panY = counterY + 1.2 + toss
            ctx.setFillColor(NSColor(calibratedWhite: 0.14, alpha: 0.92 * alpha).cgColor)
            ctx.fill(CGRect(x: stoveX - 2.3, y: panY, width: 4.6, height: 1.2))

            ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.65 * alpha).cgColor)
            ctx.setLineWidth(0.75)
            for k in 0..<2 {
                let sx = stoveX - 1.0 + CGFloat(k) * 2.0
                let sway = sin(phase * 2.6 + CGFloat(k) * 2.1) * 1.0
                ctx.beginPath()
                ctx.move(to: CGPoint(x: sx, y: panY + 1.5))
                ctx.addQuadCurve(to: CGPoint(x: sx + sway, y: panY + 6.0), control: CGPoint(x: sx - sway, y: panY + 3.8))
                ctx.strokePath()
            }

            let chefX = rect.minX + rect.width * 0.70
            ctx.setFillColor(sil)
            ctx.fill(CGRect(x: chefX - 1.8, y: rect.minY, width: 3.6, height: 8.6))
            ctx.fillEllipse(in: CGRect(x: chefX - 1.7, y: rect.minY + 8.8, width: 3.4, height: 3.4))
            ctx.setStrokeColor(sil)
            ctx.setLineWidth(1.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: chefX - 1.2, y: rect.minY + 7.4))
            ctx.addLine(to: CGPoint(x: stoveX + 2.2, y: panY + 0.6))
            ctx.strokePath()

        } else if isDinner {
            let tableY = rect.minY + 4.2
            let tableW = rect.width * 0.56
            let tableX = rect.midX - tableW * 0.5
            ctx.setFillColor(NSColor(calibratedRed: 0.34, green: 0.21, blue: 0.13, alpha: 0.88 * alpha).cgColor)
            ctx.fill(CGRect(x: tableX, y: tableY - 1.0, width: tableW, height: 1.2))
            ctx.fill(CGRect(x: tableX + 1.5, y: rect.minY, width: 1.0, height: tableY - 1.0))
            ctx.fill(CGRect(x: tableX + tableW - 2.5, y: rect.minY, width: 1.0, height: tableY - 1.0))

            ctx.setFillColor(NSColor(calibratedWhite: 0.96, alpha: 0.90 * alpha).cgColor)
            ctx.fill(CGRect(x: rect.midX - 2.2, y: tableY + 0.2, width: 4.4, height: 1.1))
            let sSway = sin(phase * 2.5) * 0.7
            ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.55 * alpha).cgColor)
            ctx.setLineWidth(0.6)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: rect.midX, y: tableY + 1.5))
            ctx.addQuadCurve(to: CGPoint(x: rect.midX + sSway, y: tableY + 4.4), control: CGPoint(x: rect.midX - sSway, y: tableY + 3.0))
            ctx.strokePath()

            let p1X = tableX - 1.6
            let nod1 = max(0, sin(phase * 3.0)) * 0.55
            ctx.setFillColor(sil)
            ctx.fill(CGRect(x: p1X - 1.6, y: rect.minY, width: 3.2, height: 7.4))
            ctx.fillEllipse(in: CGRect(x: p1X - 1.45 + nod1 * 0.4, y: rect.minY + 7.6 - nod1 * 0.4, width: 2.9, height: 2.9))

            let p2X = tableX + tableW + 1.6
            let nod2 = max(0, sin(phase * 3.0 + 2.2)) * 0.55
            ctx.fill(CGRect(x: p2X - 1.6, y: rect.minY, width: 3.2, height: 7.1))
            ctx.fillEllipse(in: CGRect(x: p2X - 1.45 - nod2 * 0.4, y: rect.minY + 7.3 - nod2 * 0.4, width: 2.9, height: 2.9))

            let kidX = rect.midX
            let kidBob = abs(sin(phase * 2.2)) * 0.65
            ctx.fill(CGRect(x: kidX - 1.3, y: tableY + 0.8, width: 2.6, height: 4.0 + kidBob * 0.4))
            ctx.fillEllipse(in: CGRect(x: kidX - 1.25, y: tableY + 4.9 + kidBob, width: 2.5, height: 2.5))

        } else {
            let tableY = rect.minY + 4.2
            ctx.setFillColor(NSColor(calibratedRed: 0.34, green: 0.21, blue: 0.13, alpha: 0.78 * alpha).cgColor)
            ctx.fill(CGRect(x: rect.midX - 5.0, y: tableY - 1.0, width: 10.0, height: 1.1))
            let px = rect.midX - 3.6
            ctx.setFillColor(sil)
            ctx.fill(CGRect(x: px - 1.5, y: rect.minY, width: 3.0, height: 7.2))
            ctx.fillEllipse(in: CGRect(x: px - 1.4, y: rect.minY + 7.4, width: 2.8, height: 2.8))
            ctx.setFillColor(NSColor(calibratedWhite: 0.96, alpha: 0.9 * alpha).cgColor)
            ctx.fill(CGRect(x: rect.midX + 0.5, y: tableY + 0.2, width: 1.8, height: 1.6))
        }

        ctx.restoreGState()
        drawHouseWindowFrame(rect, isLit: true, in: ctx, alpha: alpha)
    }

    /// 1階 右：リビング（夕方〜夜は青白いテレビ画面のちらつき＋ソファで並ぶ家族）
    private func drawLivingTVRoom(
        rect: CGRect,
        hour: CGFloat,
        phase: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let isFamilyTV = (hour >= 17.2 && hour < 23.2)
        let isLateTV   = (hour >= 23.2 || hour < 0.8)
        let isDayIdle  = (hour >= 8.0 && hour < 17.2)
        let isLit = isFamilyTV || isLateTV || isDayIdle

        if isFamilyTV || isLateTV {
            let tvFlicker = 0.72 + 0.28 * sin(phase * 7.3) * cos(phase * 3.1)
            let baseR: CGFloat = isLateTV ? 0.34 : 0.78
            let baseG: CGFloat = isLateTV ? 0.52 : 0.82
            let baseB: CGFloat = isLateTV ? 0.82 : 0.86
            ctx.setFillColor(NSColor(
                calibratedRed: baseR + 0.08 * tvFlicker,
                green: baseG + 0.08 * tvFlicker,
                blue: min(1.0, baseB + 0.14 * tvFlicker),
                alpha: (isLateTV ? 0.72 : 0.86) * alpha
            ).cgColor)
            ctx.fill(rect)
        } else if isDayIdle {
            ctx.setFillColor(NSColor(calibratedRed: 0.92, green: 0.88, blue: 0.76, alpha: 0.45 * alpha).cgColor)
            ctx.fill(rect)
        } else {
            ctx.setFillColor(NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.18, alpha: alpha * 0.88).cgColor)
            ctx.fill(rect)
            drawHouseWindowFrame(rect, isLit: false, in: ctx, alpha: alpha)
            return
        }

        ctx.saveGState()
        ctx.clip(to: rect)
        let sil = NSColor(calibratedRed: 0.18, green: 0.16, blue: 0.24, alpha: 0.84 * alpha).cgColor

        let tvX = rect.minX + 1.5
        let tvY = rect.minY + 3.2
        ctx.setFillColor(NSColor(calibratedWhite: 0.14, alpha: 0.9 * alpha).cgColor)
        ctx.fill(CGRect(x: tvX, y: rect.minY, width: 4.5, height: 3.2))
        ctx.fill(CGRect(x: tvX + 0.6, y: tvY, width: 1.5, height: 4.6))

        if isFamilyTV || isLateTV {
            let flicker = 0.75 + 0.25 * sin(phase * 9.0)
            let tvGlow = CGPoint(x: tvX + 2.4, y: tvY + 2.3)
            if let grad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 0.72, green: 0.90, blue: 1.0, alpha: 0.52 * flicker * alpha).cgColor,
                    NSColor(calibratedRed: 0.62, green: 0.84, blue: 1.0, alpha: 0).cgColor
                ] as CFArray,
                locations: [0, 1]
            ) {
                ctx.drawRadialGradient(grad, startCenter: tvGlow, startRadius: 0.5, endCenter: tvGlow, endRadius: rect.width * 0.72, options: [])
            }
            ctx.setFillColor(NSColor(calibratedRed: 0.86, green: 0.96, blue: 1.0, alpha: 0.95 * flicker * alpha).cgColor)
            ctx.fill(CGRect(x: tvX + 1.8, y: tvY + 0.5, width: 0.9, height: 3.6))
        }

        let sofaX = rect.minX + rect.width * 0.44
        let sofaW = rect.width * 0.50
        ctx.setFillColor(NSColor(calibratedRed: 0.30, green: 0.22, blue: 0.24, alpha: 0.85 * alpha).cgColor)
        ctx.fill(CGRect(x: sofaX, y: rect.minY, width: sofaW, height: 4.8))
        ctx.fill(CGRect(x: sofaX + sofaW - 2.0, y: rect.minY, width: 2.0, height: 7.4))

        ctx.setFillColor(sil)
        if isFamilyTV {
            let p1X = sofaX + sofaW * 0.30
            let p2X = sofaX + sofaW * 0.68
            let laugh = sin(phase * 2.4) * 0.4
            ctx.fill(CGRect(x: p1X - 1.5, y: rect.minY + 3.0, width: 3.0, height: 4.8))
            ctx.fillEllipse(in: CGRect(x: p1X - 1.4, y: rect.minY + 7.9 + laugh * 0.5, width: 2.8, height: 2.8))
            ctx.fill(CGRect(x: p2X - 1.4, y: rect.minY + 3.0, width: 2.8, height: 4.4))
            ctx.fillEllipse(in: CGRect(x: p2X - 1.3, y: rect.minY + 7.5 - laugh * 0.5, width: 2.6, height: 2.6))
        } else if isLateTV {
            let p1X = sofaX + sofaW * 0.48
            ctx.fill(CGRect(x: p1X - 1.5, y: rect.minY + 3.0, width: 3.0, height: 4.8))
            ctx.fillEllipse(in: CGRect(x: p1X - 1.4, y: rect.minY + 7.9, width: 2.8, height: 2.8))
        }

        ctx.restoreGState()
        drawHouseWindowFrame(rect, isLit: isLit, in: ctx, alpha: alpha)
    }

    /// 2階 左：バスルーム（朝・夜にすりガラス越しでシャワーの水線＋湯気＋頭を洗うシルエット）
    private func drawBathroomShowerRoom(
        rect: CGRect,
        hour: CGFloat,
        phase: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let isShowerTime = (hour >= 6.4 && hour < 8.4) || (hour >= 20.0 && hour < 23.0)
        if !isShowerTime {
            ctx.setFillColor(NSColor(calibratedRed: 0.13, green: 0.16, blue: 0.22, alpha: alpha * 0.86).cgColor)
            ctx.fill(rect)
            drawHouseWindowFrame(rect, isLit: false, in: ctx, alpha: alpha)
            return
        }

        ctx.setFillColor(NSColor(calibratedRed: 0.90, green: 0.95, blue: 1.0, alpha: 0.86 * alpha).cgColor)
        ctx.fill(rect)

        ctx.saveGState()
        ctx.clip(to: rect)

        let headPt = CGPoint(x: rect.maxX - 2.6, y: rect.maxY - 2.0)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.48, green: 0.72, blue: 0.92, alpha: 0.55 * alpha).cgColor)
        ctx.setLineWidth(0.65)
        for k in 0..<4 {
            let spread = CGFloat(k) * 1.45
            let dashShift = (phase * 14.0 + CGFloat(k) * 1.7).truncatingRemainder(dividingBy: 3.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: headPt.x - 1.2 - spread * 0.25, y: headPt.y - 0.6 - dashShift * 0.5))
            ctx.addLine(to: CGPoint(x: headPt.x - 5.5 - spread, y: rect.minY + 1.5))
            ctx.strokePath()
        }

        let px = rect.midX - 1.2
        let wash = sin(phase * 6.5) * 0.7
        let sil = NSColor(calibratedRed: 0.34, green: 0.42, blue: 0.54, alpha: 0.52 * alpha).cgColor
        ctx.setFillColor(sil)
        ctx.fill(CGRect(x: px - 1.8, y: rect.minY, width: 3.6, height: 7.4))
        ctx.fillEllipse(in: CGRect(x: px - 1.55, y: rect.minY + 7.6, width: 3.1, height: 3.1))

        ctx.setStrokeColor(sil)
        ctx.setLineWidth(1.0)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: px - 1.4, y: rect.minY + 6.8))
        ctx.addLine(to: CGPoint(x: px - 2.5, y: rect.minY + 9.2 + wash * 0.5))
        ctx.addLine(to: CGPoint(x: px - 0.8, y: rect.minY + 10.2 + wash * 0.4))
        ctx.move(to: CGPoint(x: px + 1.4, y: rect.minY + 6.8))
        ctx.addLine(to: CGPoint(x: px + 2.5, y: rect.minY + 9.2 - wash * 0.5))
        ctx.addLine(to: CGPoint(x: px + 0.8, y: rect.minY + 10.2 - wash * 0.4))
        ctx.strokePath()

        let steamShift = sin(phase * 1.4) * 1.2
        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.32 * alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: rect.minX + 1.0 + steamShift, y: rect.minY + 1.0, width: rect.width * 0.65, height: 6.0))
        ctx.fillEllipse(in: CGRect(x: rect.midX - 2.0 - steamShift, y: rect.midY, width: rect.width * 0.55, height: 5.5))

        ctx.restoreGState()
        drawHouseWindowFrame(rect, isLit: true, in: ctx, alpha: alpha)
    }

    /// 2階 右：勉強部屋／書斎（夕方〜深夜に温かいデスクライトの下で勉強、ときどき大きく伸びをする！）
    private func drawStudyDeskRoom(
        rect: CGRect,
        hour: CGFloat,
        phase: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let isStudying = (hour >= 17.0 || hour < 1.5)
        if !isStudying {
            ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.20, alpha: alpha * 0.86).cgColor)
            ctx.fill(rect)
            drawHouseWindowFrame(rect, isLit: false, in: ctx, alpha: alpha)
            return
        }

        ctx.setFillColor(NSColor(calibratedRed: 0.26, green: 0.22, blue: 0.24, alpha: 0.90 * alpha).cgColor)
        ctx.fill(rect)

        ctx.saveGState()
        ctx.clip(to: rect)

        let lampPos = CGPoint(x: rect.maxX - 3.2, y: rect.minY + 7.2)
        if let deskGrad = CGGradient(
            colorsSpace: MiniTownEngine.sharedRGB,
            colors: [
                NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.54, alpha: 0.92 * alpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.80, blue: 0.44, alpha: 0.45 * alpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.76, blue: 0.38, alpha: 0.0).cgColor
            ] as CFArray,
            locations: [0.0, 0.55, 1.0]
        ) {
            ctx.drawRadialGradient(deskGrad, startCenter: lampPos, startRadius: 0.8, endCenter: CGPoint(x: rect.midX + 1.0, y: rect.minY + 4.0), endRadius: rect.width * 0.85, options: [])
        }

        let deskY = rect.minY + 4.0
        ctx.setFillColor(NSColor(calibratedRed: 0.28, green: 0.18, blue: 0.12, alpha: 0.92 * alpha).cgColor)
        ctx.fill(CGRect(x: rect.midX - 1.0, y: deskY - 1.0, width: rect.width * 0.55, height: 1.2))
        ctx.setFillColor(NSColor(calibratedWhite: 0.98, alpha: 0.92 * alpha).cgColor)
        ctx.fill(CGRect(x: rect.midX + 1.0, y: deskY + 0.2, width: 3.4, height: 0.9))

        ctx.setStrokeColor(NSColor(calibratedWhite: 0.22, alpha: 0.9 * alpha).cgColor)
        ctx.setLineWidth(0.75)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: rect.maxX - 1.8, y: deskY + 0.2))
        ctx.addLine(to: CGPoint(x: rect.maxX - 1.8, y: lampPos.y + 0.6))
        ctx.addLine(to: lampPos)
        ctx.strokePath()

        let cycle = phase.truncatingRemainder(dividingBy: 9.0)
        let stretch = (cycle > 7.2 && cycle < 8.6) ? sin(.pi * (cycle - 7.2) / 1.4) : 0
        let px = rect.minX + rect.width * 0.36
        let sil = NSColor(calibratedRed: 0.16, green: 0.13, blue: 0.16, alpha: 0.90 * alpha).cgColor
        ctx.setFillColor(sil)

        let lean: CGFloat = 1.1 * (1.0 - stretch) - 0.6 * stretch
        ctx.fill(CGRect(x: px - 1.6, y: rect.minY, width: 3.2, height: 7.0))
        ctx.fillEllipse(in: CGRect(x: px - 1.45 + lean, y: rect.minY + 7.2 + stretch * 0.6, width: 2.9, height: 2.9))

        ctx.setStrokeColor(sil)
        ctx.setLineWidth(1.0)
        ctx.beginPath()
        if stretch > 0.15 {
            ctx.move(to: CGPoint(x: px, y: rect.minY + 6.4))
            ctx.addLine(to: CGPoint(x: px - 1.8, y: rect.minY + 9.8 + stretch * 1.8))
            ctx.move(to: CGPoint(x: px + 0.6, y: rect.minY + 6.4))
            ctx.addLine(to: CGPoint(x: px + 2.4, y: rect.minY + 9.8 + stretch * 1.8))
        } else {
            let writeX = sin(phase * 7.5) * 0.7
            ctx.move(to: CGPoint(x: px + 1.0, y: rect.minY + 6.0))
            ctx.addLine(to: CGPoint(x: rect.midX + 2.4 + writeX, y: deskY + 0.8))
        }
        ctx.strokePath()

        ctx.restoreGState()
        drawHouseWindowFrame(rect, isLit: true, in: ctx, alpha: alpha)
    }

    /// ネオン街の看板（文字なし・縦型ネオン看板 & ハート型ネオン、夕方〜深夜に点灯＋かすかな明滅）
    private func drawNeonSigns(visMinX: CGFloat, visMaxX: CGFloat, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let neonIntensity = max(0, min(1, (lighting.lampGlowAlpha - 0.18) / 0.62))
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for sign in neonSigns where sign.x >= visMinX && sign.x <= visMaxX {
            // ときどき一瞬だけかすかに明滅するネオン管のゆらぎ
            let flickerWave = sin(clock * 16.0 + sign.flickerSeed * 9.0) * sin(clock * 2.9 + sign.flickerSeed)
            let flicker: CGFloat = flickerWave > 0.91 ? 0.52 : 1.0
            let glow = neonIntensity * flicker

            if glow > 0.04, let grad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedHue: sign.hue, saturation: 0.90, brightness: 1.0, alpha: 0.24 * glow * alpha).cgColor,
                    NSColor(calibratedHue: sign.hue, saturation: 0.85, brightness: 1.0, alpha: 0.0).cgColor
                ] as CFArray,
                locations: [0.0, 1.0]
            ) {
                let c = CGPoint(x: sign.x, y: sign.y)
                let radius = max(sign.width, sign.height) * 0.95 + 6.0
                ctx.drawRadialGradient(grad, startCenter: c, startRadius: 1.0, endCenter: c, endRadius: radius, options: [])
            }

            switch sign.kind {
            case .verticalBar:
                let rect = CGRect(x: sign.x - sign.width * 0.5, y: sign.y - sign.height * 0.5, width: sign.width, height: sign.height)
                // 看板のダークベース
                ctx.setFillColor(NSColor(calibratedRed: 0.10, green: 0.10, blue: 0.15, alpha: alpha * 0.88).cgColor)
                ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 1.4, cornerHeight: 1.4, transform: nil))
                ctx.fillPath()

                if glow > 0.04 {
                    // ネオン外枠
                    ctx.setStrokeColor(NSColor(calibratedHue: sign.hue, saturation: 0.90, brightness: 1.0, alpha: 0.92 * glow * alpha).cgColor)
                    ctx.setLineWidth(1.3)
                    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 1.4, cornerHeight: 1.4, transform: nil))
                    ctx.strokePath()

                    // 文字の代わりに抽象的な横ネオンバーを2〜3本
                    let barCount = sign.height >= 20 ? 3 : 2
                    ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.72 * glow * alpha).cgColor)
                    ctx.setLineWidth(0.95)
                    for k in 0..<barCount {
                        let t = (CGFloat(k) + 1.0) / CGFloat(barCount + 1)
                        let by = rect.minY + rect.height * t
                        ctx.beginPath()
                        ctx.move(to: CGPoint(x: rect.minX + 1.8, y: by))
                        ctx.addLine(to: CGPoint(x: rect.maxX - 1.8, y: by))
                        ctx.strokePath()
                    }
                } else {
                    ctx.setStrokeColor(NSColor(calibratedWhite: 0.34, alpha: alpha * 0.55).cgColor)
                    ctx.setLineWidth(0.75)
                    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 1.4, cornerHeight: 1.4, transform: nil))
                    ctx.strokePath()
                }

            case .heart:
                let s = sign.width * 0.42
                ctx.saveGState()
                ctx.translateBy(x: sign.x, y: sign.y)
                let path = CGMutablePath()
                path.move(to: CGPoint(x: 0, y: -s * 0.75))
                path.addCurve(to: CGPoint(x: -s, y: s * 0.25), control1: CGPoint(x: -s * 0.65, y: -s * 0.22), control2: CGPoint(x: -s, y: -s * 0.12))
                path.addArc(center: CGPoint(x: -s * 0.5, y: s * 0.25), radius: s * 0.5, startAngle: .pi, endAngle: 0, clockwise: true)
                path.addArc(center: CGPoint(x: s * 0.5, y: s * 0.25), radius: s * 0.5, startAngle: .pi, endAngle: 0, clockwise: true)
                path.addCurve(to: CGPoint(x: 0, y: -s * 0.75), control1: CGPoint(x: s, y: -s * 0.12), control2: CGPoint(x: s * 0.65, y: -s * 0.22))
                path.closeSubpath()

                if glow > 0.04 {
                    ctx.addPath(path)
                    ctx.setStrokeColor(NSColor(calibratedHue: sign.hue, saturation: 0.90, brightness: 1.0, alpha: 0.94 * glow * alpha).cgColor)
                    ctx.setLineWidth(1.8)
                    ctx.strokePath()

                    ctx.addPath(path)
                    ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.72 * glow * alpha).cgColor)
                    ctx.setLineWidth(0.7)
                    ctx.strokePath()
                } else {
                    ctx.addPath(path)
                    ctx.setStrokeColor(NSColor(calibratedWhite: 0.36, alpha: alpha * 0.55).cgColor)
                    ctx.setLineWidth(1.0)
                    ctx.strokePath()
                }
                ctx.restoreGState()
            }
        }
        ctx.restoreGState()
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

        // 赤い郵便配達カブ（郵便ボックス・赤い車体・白ヘルメットの配達員）
        if c.isPostalScooter {
            // 小さな前照灯（夕方〜夜）
            if lighting.headlightAlpha > 0.05 {
                let lo = CGPoint(x: 6.8, y: 8.2)
                ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.76, alpha: 0.26 * alpha * lighting.headlightAlpha).cgColor)
                let beam = CGMutablePath()
                beam.move(to: CGPoint(x: lo.x, y: lo.y + 0.8))
                beam.addLine(to: CGPoint(x: lo.x + 34, y: lo.y + 6.0))
                beam.addLine(to: CGPoint(x: lo.x + 34, y: max(0, lo.y - 6.0)))
                beam.addLine(to: CGPoint(x: lo.x, y: lo.y - 0.8))
                beam.closeSubpath()
                ctx.addPath(beam)
                ctx.fillPath()
            }
            // 前後タイヤ
            ctx.setFillColor(NSColor(calibratedWhite: 0.12, alpha: alpha * 0.96).cgColor)
            ctx.fillEllipse(in: CGRect(x: -8.6, y: 0, width: 5.2, height: 5.2))
            ctx.fillEllipse(in: CGRect(x: 3.6, y: 0, width: 5.2, height: 5.2))
            // 赤い車体＆白いレッグシールド
            ctx.setFillColor(NSColor(calibratedRed: 0.84, green: 0.16, blue: 0.16, alpha: alpha * 0.96).cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: -7.5, y: 3.4, width: 14.2, height: 3.2), cornerWidth: 1.2, cornerHeight: 1.2, transform: nil))
            ctx.fillPath()
            ctx.setFillColor(NSColor(calibratedWhite: 0.94, alpha: alpha * 0.92).cgColor)
            ctx.fill(CGRect(x: 2.2, y: 3.4, width: 2.6, height: 5.6))
            // 後部キャリアの赤い郵便ボックス
            ctx.setFillColor(NSColor(calibratedRed: 0.86, green: 0.18, blue: 0.18, alpha: alpha * 0.98).cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: -9.6, y: 6.4, width: 5.4, height: 5.0), cornerWidth: 0.8, cornerHeight: 0.8, transform: nil))
            ctx.fillPath()
            ctx.setFillColor(NSColor(calibratedWhite: 0.95, alpha: alpha * 0.85).cgColor)
            ctx.fill(CGRect(x: -9.0, y: 8.6, width: 4.2, height: 0.8))
            // 配達員シルエット（紺制服＋白いヘルメット）
            ctx.setFillColor(NSColor(calibratedRed: 0.16, green: 0.22, blue: 0.34, alpha: alpha * 0.96).cgColor)
            ctx.fill(CGRect(x: -2.6, y: 6.2, width: 3.6, height: 6.2))
            ctx.setStrokeColor(NSColor(calibratedRed: 0.16, green: 0.22, blue: 0.34, alpha: alpha * 0.96).cgColor)
            ctx.setLineWidth(1.3)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 0.4, y: 11.4))
            ctx.addLine(to: CGPoint(x: 4.0, y: 9.6))
            ctx.strokePath()
            ctx.setFillColor(NSColor(calibratedWhite: 0.95, alpha: alpha * 0.96).cgColor)
            ctx.fillEllipse(in: CGRect(x: -2.4, y: 12.2, width: 4.2, height: 4.0))
            ctx.restoreGState()
            return
        }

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
            let cs = MiniTownEngine.sharedRGB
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

        // フードデリバリー配達員の四角い保冷バッグ（背中にしっかり背負う）
        if c.isDelivery {
            let bagRect = CGRect(x: hip.x - 4.4, y: hip.y + 1.2, width: 5.2, height: 5.8)
            ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.15, blue: 0.18, alpha: alpha * 0.96).cgColor)
            ctx.addPath(CGPath(roundedRect: bagRect, cornerWidth: 1.0, cornerHeight: 1.0, transform: nil))
            ctx.fillPath()
            // さりげないグリーンの反射ライン（文字・ロゴなし）
            ctx.setFillColor(NSColor(calibratedRed: 0.22, green: 0.84, blue: 0.48, alpha: alpha * 0.92).cgColor)
            ctx.fill(CGRect(x: bagRect.minX + 0.6, y: bagRect.midY - 0.5, width: bagRect.width - 1.2, height: 1.1))
        }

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
            colorsSpace: MiniTownEngine.sharedRGB,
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

    func currentDisplayHour(for mode: TownTimeMode) -> CGFloat {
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
    private func drawSkyAndCelestial(
        hour: CGFloat,
        weather: WeatherType,
        viewportOffsetX: CGFloat,
        viewportWidth: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat
    ) {
        let cs = MiniTownEngine.sharedRGB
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
                start: CGPoint(x: viewportOffsetX + viewportWidth * 0.5, y: 0),
                end: CGPoint(x: viewportOffsetX + viewportWidth * 0.5, y: horizonH),
                options: []
            )
        }

        // 雨・雷雨・雪・吹雪、またはトグルオフのときは太陽・月を非表示
        guard !isOvercast && celestialVisible else { return }

        // 2. 太陽（5:30 〜 18:45）
        if hour >= 5.5 && hour <= 18.75 {
            let p = (hour - 5.5) / (18.75 - 5.5) // 0.0 (東) ... 0.5 (正午) ... 1.0 (西)
            let sunX = viewportOffsetX + viewportWidth * (0.08 + 0.84 * p)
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
                green: 0.86 - lowSun * 0.24,
                blue: 0.46 - lowSun * 0.24,
                alpha: 0.90 * sunVis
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
            let moonX = viewportOffsetX + viewportWidth * (0.12 + 0.76 * p)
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
    private func drawPuddlesAndRipples(visMinX: CGFloat, visMaxX: CGFloat, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let a = puddleAmount * alpha
        guard a > 0.02 else { return }

        ctx.saveGState()
        for p in puddles where p.x >= visMinX && p.x <= visMaxX {
            let w = p.width * (0.45 + 0.55 * puddleAmount)
            let h: CGFloat = 3.2
            let rect = CGRect(x: p.x - w * 0.5, y: 0.2, width: w, height: h)

            // 水面ベース（少し青みのある半透明の鏡面）
            ctx.setFillColor(NSColor(calibratedRed: 0.48, green: 0.64, blue: 0.84, alpha: 0.26 * a).cgColor)
            ctx.fillEllipse(in: rect)

            // 街灯・カフェの温かい光、またはネオン街のカラフルなネオン反射が水面に映る
            if let neonHue = p.neonHue, lighting.lampGlowAlpha > 0.2 {
                let refW = w * 0.58
                ctx.setFillColor(NSColor(
                    calibratedHue: neonHue,
                    saturation: 0.88,
                    brightness: 1.0,
                    alpha: 0.34 * lighting.lampGlowAlpha * a
                ).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x - refW * 0.5, y: 0.7, width: refW, height: 2.0))

                // 中心にわずかな白いネオン芯のきらめき
                let coreW = refW * 0.42
                ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.20 * lighting.lampGlowAlpha * a).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x - coreW * 0.5, y: 1.1, width: coreW, height: 1.1))
            } else if p.hasWarmReflection && lighting.lampGlowAlpha > 0.2 {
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

    // MARK: - ネオン街のキャッチ（呼び込み）

    private func drawTout(_ t: TownTout, groundY: CGFloat, in ctx: CGContext, alpha: CGFloat, daylightRim: CGFloat) {
        let baseX = t.x
        let baseY = groundY
        let h: CGFloat = 16.8
        let moving = (t.state == .pitching || t.state == .guiding || t.state == .returning)
        let stride = moving ? sin(t.walkPhase) * 2.8 : 0
        let bob = moving ? abs(cos(t.walkPhase)) * 0.9 : 0

        // 声かけ中はペコペコ軽くお辞儀、スルーされた直後はちょっとしょんぼりうつむく
        let bow: CGFloat = {
            switch t.state {
            case .pitching: return 0.7 + max(0, sin(clock * 6.5)) * 1.1
            case .rejected: return 0.9
            default: return 0
            }
        }()
        let leanX = t.direction * bow

        let hipY = baseY + h * 0.40 + bob
        let shoulderY = baseY + h * 0.76 + bob - bow * 0.35
        let headY = baseY + h * 0.90 + bob - bow * 0.65

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // スーツの脚
        ctx.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.24, blue: 0.34, alpha: alpha * 0.96).cgColor)
        ctx.setLineWidth(1.5)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: baseX, y: hipY))
        ctx.addLine(to: CGPoint(x: baseX - stride, y: baseY))
        ctx.move(to: CGPoint(x: baseX, y: hipY))
        ctx.addLine(to: CGPoint(x: baseX + stride, y: baseY))
        ctx.strokePath()

        // 細身のスーツジャケット胴体
        let suit = CGMutablePath()
        suit.move(to: CGPoint(x: baseX + leanX - 2.4, y: shoulderY))
        suit.addLine(to: CGPoint(x: baseX + leanX + 2.4, y: shoulderY))
        suit.addLine(to: CGPoint(x: baseX + 2.6, y: hipY - 0.6))
        suit.addLine(to: CGPoint(x: baseX - 2.6, y: hipY - 0.6))
        suit.closeSubpath()
        ctx.setFillColor(NSColor(calibratedRed: 0.20, green: 0.23, blue: 0.34, alpha: alpha * 0.96).cgColor)
        ctx.addPath(suit)
        ctx.fillPath()

        // 胸元の白いワイシャツ Vネック
        let shirt = CGMutablePath()
        shirt.move(to: CGPoint(x: baseX + leanX - 0.9 + t.direction * 0.4, y: shoulderY))
        shirt.addLine(to: CGPoint(x: baseX + leanX + 0.9 + t.direction * 0.4, y: shoulderY))
        shirt.addLine(to: CGPoint(x: baseX + leanX + t.direction * 0.5, y: shoulderY - 2.4))
        shirt.closeSubpath()
        ctx.setFillColor(NSColor(calibratedWhite: 0.92, alpha: alpha * 0.9).cgColor)
        ctx.addPath(shirt)
        ctx.fillPath()

        // 頭
        let hr: CGFloat = 2.35
        let headRect = CGRect(x: baseX + leanX - hr, y: headY - hr, width: hr * 2, height: hr * 2)
        ctx.setFillColor(NSColor(calibratedRed: 0.24, green: 0.27, blue: 0.36, alpha: alpha * 0.96).cgColor)
        ctx.fillEllipse(in: headRect)

        // 輪郭リム（夜でもくっきり）
        let rim = NSColor(calibratedRed: 0.86, green: 0.91, blue: 0.98, alpha: alpha * 0.44 * max(0.5, daylightRim)).cgColor
        ctx.setStrokeColor(rim)
        ctx.setLineWidth(0.65)
        ctx.addPath(suit)
        ctx.strokePath()
        ctx.strokeEllipse(in: headRect)

        // 手に持った小さなメニューボード（声かけ中は前に差し出す）
        let wave = (t.state == .pitching || t.state == .guiding) ? sin(clock * 7.5) * 0.7 : 0
        let boardX = baseX + leanX + t.direction * ((t.state == .pitching || t.state == .guiding) ? 4.0 : 2.8)
        let boardY = shoulderY - 2.0 + wave

        ctx.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.25, blue: 0.36, alpha: alpha * 0.95).cgColor)
        ctx.setLineWidth(1.1)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: baseX + leanX + t.direction * 1.2, y: shoulderY - 0.8))
        ctx.addLine(to: CGPoint(x: boardX, y: boardY))
        ctx.strokePath()

        // 小さな白いメニュー板
        ctx.saveGState()
        ctx.translateBy(x: boardX, y: boardY)
        ctx.rotate(by: -t.direction * 0.25)
        ctx.setFillColor(NSColor(calibratedRed: 0.92, green: 0.94, blue: 0.98, alpha: alpha * 0.90).cgColor)
        ctx.fill(CGRect(x: -1.1, y: -1.5, width: 2.2, height: 3.0))
        ctx.restoreGState()

        ctx.restoreGState()
    }

    // MARK: - 映画的ディテール（3層目遠景＆航空障害灯・濡れた路面の反射帯・信号機・深夜のラーメン屋台）

    /// 3層目の遠景シルエット（遠くの高層ビル・鉄塔と、夕方〜夜にゆっくり点滅する赤い航空障害灯）
    private func drawDistantSkyline(
        visMinX: CGFloat,
        visMaxX: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        ctx.saveGState()
        let silColor = NSColor(
            calibratedRed: min(0.56, lighting.buildingTintR * 0.85 + 0.08),
            green: min(0.58, lighting.buildingTintG * 0.85 + 0.09),
            blue: min(0.66, lighting.buildingTintB * 0.85 + 0.14),
            alpha: alpha * 0.24
        ).cgColor

        for lm in distantLandmarks where lm.x + lm.width >= visMinX && lm.x <= visMaxX {
            ctx.setFillColor(silColor)
            if lm.isTower {
                // 細身の遠景鉄塔シルエット
                let mid = lm.x + lm.width * 0.5
                let path = CGMutablePath()
                path.move(to: CGPoint(x: lm.x, y: 0))
                path.addLine(to: CGPoint(x: mid - 1.5, y: lm.height))
                path.addLine(to: CGPoint(x: mid + 1.5, y: lm.height))
                path.addLine(to: CGPoint(x: lm.x + lm.width, y: 0))
                path.closeSubpath()
                ctx.addPath(path)
                ctx.fillPath()
            } else {
                ctx.fill(CGRect(x: lm.x, y: 0, width: lm.width, height: lm.height))
            }

            // 夕方〜深夜にゆっくり明滅する赤い航空障害灯
            if lm.hasBeacon && lighting.lampGlowAlpha > 0.22 {
                let pulse = 0.20 + 0.80 * max(0, sin(clock * 1.45 + lm.blinkPhase))
                let bx = lm.x + lm.width * 0.5
                let by = lm.height + 1.0
                let beaconAlpha = pulse * lighting.lampGlowAlpha * alpha
                if let bGrad = CGGradient(
                    colorsSpace: MiniTownEngine.sharedRGB,
                    colors: [
                        NSColor(calibratedRed: 1.0, green: 0.18, blue: 0.22, alpha: 0.42 * beaconAlpha).cgColor,
                        NSColor(calibratedRed: 1.0, green: 0.14, blue: 0.18, alpha: 0).cgColor
                    ] as CFArray,
                    locations: [0, 1]
                ) {
                    ctx.drawRadialGradient(bGrad, startCenter: CGPoint(x: bx, y: by), startRadius: 0.3, endCenter: CGPoint(x: bx, y: by), endRadius: 5.5, options: [])
                }
                ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.26, blue: 0.28, alpha: 0.90 * beaconAlpha).cgColor)
                ctx.fillEllipse(in: CGRect(x: bx - 1.0, y: by - 1.0, width: 2.0, height: 2.0))
            }
        }
        ctx.restoreGState()
    }

    /// 雨の日の濡れたアスファルト反射帯（街灯・ネオン看板・店舗・信号・車の光を地面へ縦ににじませる）
    private func drawWetRoadReflections(
        viewportOffsetX: CGFloat,
        viewportWidth: CGFloat,
        visMinX: CGFloat,
        visMaxX: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let wet = puddleAmount * alpha
        guard wet > 0.03 else { return }

        ctx.saveGState()

        // 濡れた歩道・車道のほのかな鏡面ベース
        ctx.setFillColor(NSColor(calibratedRed: 0.10, green: 0.14, blue: 0.22, alpha: 0.24 * wet).cgColor)
        ctx.fill(CGRect(x: viewportOffsetX, y: 0, width: viewportWidth, height: 4.6))

        let glowFactor = max(0.20, lighting.lampGlowAlpha)
        func drawShimmer(x: CGFloat, width w: CGFloat, color: NSColor, strength: CGFloat) {
            let sAlpha = strength * wet
            guard sAlpha > 0.02 else { return }
            let shimmer = 0.85 + 0.15 * sin(clock * 3.8 + x * 0.15)
            ctx.setFillColor(color.withAlphaComponent(sAlpha * shimmer).cgColor)
            ctx.fillEllipse(in: CGRect(x: x - w * 0.5, y: 0.2, width: w, height: 4.0))
            ctx.setFillColor(color.withAlphaComponent(sAlpha * 0.55 * shimmer).cgColor)
            ctx.fill(CGRect(x: x - w * 0.30, y: 0.0, width: w * 0.60, height: 2.3))
        }

        // 街灯の温かい反射
        if lighting.lampGlowAlpha > 0.15 {
            let lampCol = NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.48, alpha: 1.0)
            for lamp in lamps where lamp.x >= visMinX && lamp.x <= visMaxX {
                drawShimmer(x: lamp.x, width: 16.0, color: lampCol, strength: 0.26 * glowFactor)
            }
        }

        // ネオン看板のカラフルな縦にじみ反射
        if currentTheme == .neon && lighting.lampGlowAlpha > 0.18 {
            for sign in neonSigns where sign.x >= visMinX && sign.x <= visMaxX {
                let col = NSColor(calibratedHue: sign.hue, saturation: 0.88, brightness: 1.0, alpha: 1.0)
                drawShimmer(x: sign.x, width: 18.0, color: col, strength: 0.28 * glowFactor)
            }
        }

        // お店＆家族の家の軒先反射
        for b in buildings where b.depthLayer == 1 && (b.hasShop || b.isFamilyHouse) && b.x + b.width >= visMinX && b.x <= visMaxX {
            let cx = b.x + b.width * 0.5
            if b.isFamilyHouse {
                if lighting.lampGlowAlpha > 0.18 {
                    drawShimmer(x: cx, width: b.width * 0.72, color: NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.52, alpha: 1.0), strength: 0.24 * glowFactor)
                }
                continue
            }
            switch b.shopKind {
            case .hotel:
                if lighting.lampGlowAlpha > 0.18 {
                    let col = NSColor(calibratedHue: b.shopAwningHue, saturation: 0.85, brightness: 1.0, alpha: 1.0)
                    drawShimmer(x: b.x + b.shopDoorOffset, width: 22.0, color: col, strength: 0.32 * glowFactor)
                }
            case .izakaya:
                if lighting.lampGlowAlpha > 0.2 {
                    drawShimmer(x: cx, width: 22.0, color: NSColor(calibratedRed: 1.0, green: 0.44, blue: 0.24, alpha: 1.0), strength: 0.26 * glowFactor)
                }
            case .laundromat:
                drawShimmer(x: cx, width: 24.0, color: NSColor(calibratedRed: 0.68, green: 0.90, blue: 1.0, alpha: 1.0), strength: 0.22 * max(0.4, glowFactor))
            case .convenience:
                drawShimmer(x: cx, width: 26.0, color: NSColor(calibratedRed: 0.92, green: 0.98, blue: 1.0, alpha: 1.0), strength: 0.28 * max(0.5, glowFactor))
            case .cafe, .bookstore:
                if lighting.lampGlowAlpha > 0.18 {
                    drawShimmer(x: cx, width: 22.0, color: NSColor(calibratedRed: 1.0, green: 0.82, blue: 0.46, alpha: 1.0), strength: 0.24 * glowFactor)
                }
            }
        }

        // 信号機の赤・青反射
        for sig in trafficLights where sig.x >= visMinX && sig.x <= visMaxX {
            let col: NSColor = {
                switch sig.phase {
                case .green:  return NSColor(calibratedRed: 0.18, green: 0.92, blue: 0.62, alpha: 1.0)
                case .yellow: return NSColor(calibratedRed: 1.0, green: 0.82, blue: 0.22, alpha: 1.0)
                case .red:    return NSColor(calibratedRed: 1.0, green: 0.22, blue: 0.24, alpha: 1.0)
                }
            }()
            drawShimmer(x: sig.x, width: 13.0, color: col, strength: 0.26 * max(0.45, glowFactor))
        }

        // ラーメン屋台の赤提灯反射
        for stall in ramenStalls where stall.fade > 0.05 && stall.x >= visMinX && stall.x <= visMaxX {
            drawShimmer(x: stall.x, width: 24.0, color: NSColor(calibratedRed: 1.0, green: 0.42, blue: 0.22, alpha: 1.0), strength: 0.28 * stall.fade)
        }

        // 光る自動販売機の白い反射
        for vm in vendingMachines where vm.x >= visMinX && vm.x <= visMaxX {
            drawShimmer(x: vm.x, width: 12.0, color: NSColor(calibratedRed: 0.88, green: 0.95, blue: 1.0, alpha: 1.0), strength: 0.24 * max(0.45, glowFactor))
        }

        // 車のブレーキランプ＆パトカー赤色灯の路面反射
        for car in cars where !car.isOffDuty && car.x >= visMinX && car.x <= visMaxX {
            if car.isPatrolCar {
                let pulse = 0.4 + 0.6 * abs(sin(clock * 8.5))
                drawShimmer(x: car.x, width: 28.0, color: NSColor(calibratedRed: 1.0, green: 0.16, blue: 0.20, alpha: 1.0), strength: 0.34 * pulse)
            }
            if car.isBraking {
                let rearX = car.direction > 0 ? (car.x - car.length * 0.5) : (car.x + car.length * 0.5)
                drawShimmer(x: rearX, width: 14.0, color: NSColor(calibratedRed: 1.0, green: 0.16, blue: 0.16, alpha: 1.0), strength: 0.32)
            }
        }

        ctx.restoreGState()
    }

    /// 街角の小さな信号機
    private func drawTrafficLight(_ sig: TownTrafficLight, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let x = sig.x
        let poleH: CGFloat = 29.0
        ctx.saveGState()
        ctx.setLineCap(.round)

        // ポール
        ctx.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.25, blue: 0.32, alpha: alpha * 0.92).cgColor)
        ctx.setLineWidth(1.5)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x, y: 0))
        ctx.addLine(to: CGPoint(x: x, y: poleH))
        ctx.strokePath()

        // 縦型信号灯器ボックス
        let boxRect = CGRect(x: x - 2.1, y: poleH - 1.0, width: 4.2, height: 9.6)
        ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.18, alpha: alpha * 0.96).cgColor)
        ctx.addPath(CGPath(roundedRect: boxRect, cornerWidth: 1.0, cornerHeight: 1.0, transform: nil))
        ctx.fillPath()

        let redC = CGPoint(x: x, y: boxRect.maxY - 2.0)
        let yelC = CGPoint(x: x, y: boxRect.midY)
        let grnC = CGPoint(x: x, y: boxRect.minY + 2.0)

        let activeC: CGPoint
        let activeCol: NSColor
        switch sig.phase {
        case .red:
            activeC = redC
            activeCol = NSColor(calibratedRed: 1.0, green: 0.24, blue: 0.24, alpha: 1.0)
        case .yellow:
            activeC = yelC
            activeCol = NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.22, alpha: 1.0)
        case .green:
            activeC = grnC
            activeCol = NSColor(calibratedRed: 0.18, green: 0.92, blue: 0.64, alpha: 1.0)
        }

        // 点灯レンズの小さな光暈
        let glowStrength = 0.45 + 0.55 * lighting.lampGlowAlpha
        if let grad = CGGradient(
            colorsSpace: MiniTownEngine.sharedRGB,
            colors: [
                activeCol.withAlphaComponent(0.45 * glowStrength * alpha).cgColor,
                activeCol.withAlphaComponent(0).cgColor
            ] as CFArray,
            locations: [0, 1]
        ) {
            ctx.drawRadialGradient(grad, startCenter: activeC, startRadius: 0.4, endCenter: activeC, endRadius: 9.0, options: [])
        }

        // 3つのレンズ
        let lenses: [(CGPoint, TrafficLightPhase, NSColor)] = [
            (redC, .red, NSColor(calibratedRed: 1.0, green: 0.28, blue: 0.28, alpha: 1.0)),
            (yelC, .yellow, NSColor(calibratedRed: 1.0, green: 0.86, blue: 0.26, alpha: 1.0)),
            (grnC, .green, NSColor(calibratedRed: 0.22, green: 0.94, blue: 0.66, alpha: 1.0))
        ]
        for (pt, ph, col) in lenses {
            let on = (sig.phase == ph)
            ctx.setFillColor(col.withAlphaComponent((on ? 0.98 : 0.18) * alpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: pt.x - 1.05, y: pt.y - 1.05, width: 2.1, height: 2.1))
        }

        // 信号機の下の白い横断歩道（ゼブラライン）
        ctx.setFillColor(NSColor(calibratedWhite: 0.94, alpha: alpha * 0.44).cgColor)
        for stripe in -2...2 {
            let sx = sig.x + CGFloat(stripe) * 4.2 - 1.3
            ctx.fill(CGRect(x: sx, y: 0.2, width: 2.6, height: 1.4))
        }

        ctx.restoreGState()
    }

    /// 路面電車の踏切（黄黒ストライプの警報柱・交互点滅する赤ランプ・上下する遮断機）
    private func drawRailCrossing(_ cr: TownRailCrossing, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let postX = cr.x + 13.0
        ctx.saveGState()
        ctx.setLineCap(.round)

        // 地面の踏切渡り板ライン
        ctx.setFillColor(NSColor(calibratedWhite: 0.32, alpha: alpha * 0.55).cgColor)
        ctx.fill(CGRect(x: cr.x - 12.0, y: 0.1, width: 24.0, height: 1.4))

        // 黄黒ストライプの警報柱
        let postH: CGFloat = 23.0
        ctx.setFillColor(NSColor(calibratedRed: 0.95, green: 0.80, blue: 0.16, alpha: alpha * 0.95).cgColor)
        ctx.fill(CGRect(x: postX - 1.0, y: 0, width: 2.0, height: postH))
        ctx.setFillColor(NSColor(calibratedWhite: 0.12, alpha: alpha * 0.95).cgColor)
        var sy: CGFloat = 2.0
        while sy < postH - 1.0 {
            ctx.fill(CGRect(x: postX - 1.0, y: sy, width: 2.0, height: 2.2))
            sy += 4.4
        }

        // 上部の小さな×クロスバック
        ctx.setStrokeColor(NSColor(calibratedRed: 0.96, green: 0.84, blue: 0.22, alpha: alpha * 0.94).cgColor)
        ctx.setLineWidth(1.2)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: postX - 3.6, y: postH - 3.8))
        ctx.addLine(to: CGPoint(x: postX + 3.6, y: postH + 1.6))
        ctx.move(to: CGPoint(x: postX + 3.6, y: postH - 3.8))
        ctx.addLine(to: CGPoint(x: postX - 3.6, y: postH + 1.6))
        ctx.strokePath()

        // 交互点滅する左右の赤い警報ランプ
        let leftLamp = CGPoint(x: postX - 2.6, y: 14.5)
        let rightLamp = CGPoint(x: postX + 2.6, y: 14.5)
        let flashing = cr.isActive || cr.gateProgress > 0.06
        let leftOn = flashing && sin(cr.flashPhase) >= 0
        let rightOn = flashing && sin(cr.flashPhase) < 0
        for (pt, isOn) in [(leftLamp, leftOn), (rightLamp, rightOn)] {
            if isOn, let grad = CGGradient(
                colorsSpace: MiniTownEngine.sharedRGB,
                colors: [
                    NSColor(calibratedRed: 1.0, green: 0.16, blue: 0.16, alpha: (0.62 + 0.30 * lighting.lampGlowAlpha) * alpha).cgColor,
                    NSColor(calibratedRed: 1.0, green: 0.12, blue: 0.12, alpha: 0).cgColor
                ] as CFArray,
                locations: [0, 1]
            ) {
                ctx.drawRadialGradient(grad, startCenter: pt, startRadius: 0.4, endCenter: pt, endRadius: 9.5, options: [])
            }
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.22, blue: 0.20, alpha: (isOn ? 0.98 : 0.22) * alpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: pt.x - 1.3, y: pt.y - 1.3, width: 2.6, height: 2.6))
        }

        // 上下する黄黒ストライプの遮断機ポール（gateProgress: 0=縦, 1=水平）
        let hinge = CGPoint(x: postX - 0.5, y: 6.4)
        let angle: CGFloat = (1.0 - cr.gateProgress) * (.pi * 0.46)
        let barLen: CGFloat = 25.0
        ctx.saveGState()
        ctx.translateBy(x: hinge.x, y: hinge.y)
        ctx.rotate(by: -angle)
        ctx.setLineWidth(1.7)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.96, green: 0.82, blue: 0.18, alpha: alpha * 0.96).cgColor)
        ctx.beginPath()
        ctx.move(to: .zero)
        ctx.addLine(to: CGPoint(x: -barLen, y: 0))
        ctx.strokePath()
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.12, alpha: alpha * 0.96).cgColor)
        ctx.setLineDash(phase: 0, lengths: [3.2, 3.2])
        ctx.beginPath()
        ctx.move(to: CGPoint(x: -2.0, y: 0))
        ctx.addLine(to: CGPoint(x: -barLen, y: 0))
        ctx.strokePath()
        ctx.restoreGState()

        // 遮断機の支点ボックス
        ctx.setFillColor(NSColor(calibratedWhite: 0.18, alpha: alpha * 0.95).cgColor)
        ctx.fill(CGRect(x: hinge.x - 1.6, y: hinge.y - 1.6, width: 3.2, height: 3.2))

        ctx.restoreGState()
    }

    /// 街の電柱＆ゆるく垂れる電線（控えめなシルエット）
    private func drawUtilityPolesAndWires(visMinX: CGFloat, visMaxX: CGFloat, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        guard !utilityPoles.isEmpty else { return }
        ctx.saveGState()
        ctx.setLineCap(.round)

        let poleColor = NSColor(
            calibratedRed: min(0.50, lighting.buildingTintR * 0.72),
            green: min(0.54, lighting.buildingTintG * 0.74),
            blue: min(0.60, lighting.buildingTintB * 0.80),
            alpha: alpha * 0.72
        ).cgColor

        // ゆるく垂れた2本の電線
        if utilityPoles.count >= 2 {
            ctx.setStrokeColor(NSColor(calibratedWhite: lighting.lampGlowAlpha > 0.5 ? 0.42 : 0.24, alpha: alpha * 0.34).cgColor)
            ctx.setLineWidth(0.55)
            for span in 0..<(utilityPoles.count - 1) {
                let p0 = utilityPoles[span]
                let p1 = utilityPoles[span + 1]
                if p1.x < visMinX - 40 || p0.x > visMaxX + 40 { continue }
                for wIdx in 0..<2 {
                    ctx.beginPath()
                    let steps = 10
                    for s in 0...steps {
                        let t = CGFloat(s) / CGFloat(steps)
                        let pt = wirePoint(spanIndex: span, t: t, wireIndex: wIdx)
                        if s == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
                    }
                    ctx.strokePath()
                }
            }
        }

        // 電柱本体・腕金・小さな変圧器
        for pole in utilityPoles where pole.x >= visMinX - 20 && pole.x <= visMaxX + 20 {
            ctx.setFillColor(poleColor)
            ctx.fill(CGRect(x: pole.x - 0.9, y: 0, width: 1.8, height: pole.height))
            // 上部の腕金（クロスアーム）
            ctx.setStrokeColor(poleColor)
            ctx.setLineWidth(1.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: pole.x - 4.8, y: pole.height - 2.4))
            ctx.addLine(to: CGPoint(x: pole.x + 4.8, y: pole.height - 2.4))
            ctx.move(to: CGPoint(x: pole.x - 3.8, y: pole.height - 5.4))
            ctx.addLine(to: CGPoint(x: pole.x + 3.8, y: pole.height - 5.4))
            ctx.strokePath()
            if pole.hasTransformer {
                ctx.fill(CGRect(x: pole.x + 0.9, y: pole.height - 11.2, width: 2.6, height: 4.8))
            }
            // 電柱の小さな防犯灯（夕方〜夜に青白いLED光で路地をほんのり照らす）
            if pole.hasSecurityLamp {
                let ly: CGFloat = 31.0
                let lx = pole.x + pole.lampSide * 4.2
                ctx.setStrokeColor(poleColor)
                ctx.setLineWidth(0.85)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: pole.x, y: ly - 0.8))
                ctx.addLine(to: CGPoint(x: lx, y: ly))
                ctx.strokePath()
                ctx.setFillColor(NSColor(calibratedRed: 0.84, green: 0.94, blue: 1.0, alpha: alpha * (0.45 + 0.52 * lighting.lampGlowAlpha)).cgColor)
                ctx.fill(CGRect(x: lx - 1.4, y: ly - 0.8, width: 2.8, height: 1.1))
                if lighting.lampGlowAlpha > 0.12, let sGrad = CGGradient(
                    colorsSpace: MiniTownEngine.sharedRGB,
                    colors: [
                        NSColor(calibratedRed: 0.76, green: 0.90, blue: 1.0, alpha: 0.24 * lighting.lampGlowAlpha * alpha).cgColor,
                        NSColor(calibratedRed: 0.70, green: 0.86, blue: 1.0, alpha: 0).cgColor
                    ] as CFArray,
                    locations: [0, 1]
                ) {
                    ctx.drawRadialGradient(sGrad, startCenter: CGPoint(x: lx, y: ly - 1.5), startRadius: 0.5, endCenter: CGPoint(x: lx, y: ly - 1.5), endRadius: 14.0, options: [])
                }
            }
        }

        ctx.restoreGState()
    }

    /// 街角のオレンジ枠カーブミラー（静的キャッシュ描画）
    private func drawCurveMirror(_ cm: TownCurveMirror, in ctx: CGContext, alpha: CGFloat) {
        let x = cm.x
        let h: CGFloat = 24.0
        ctx.saveGState()
        // 支柱
        ctx.setFillColor(NSColor(calibratedWhite: 0.22, alpha: alpha * 0.90).cgColor)
        ctx.fill(CGRect(x: x - 0.75, y: 0, width: 1.5, height: h))
        // オレンジ枠＋反射鏡面
        let mx = x + cm.facing * 1.4
        let my = h
        let outerR: CGFloat = 3.1
        ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.44, blue: 0.12, alpha: alpha * 0.94).cgColor)
        ctx.fillEllipse(in: CGRect(x: mx - outerR, y: my - outerR, width: outerR * 2, height: outerR * 2))
        let innerR: CGFloat = 2.2
        ctx.setFillColor(NSColor(calibratedRed: 0.76, green: 0.84, blue: 0.92, alpha: alpha * 0.88).cgColor)
        ctx.fillEllipse(in: CGRect(x: mx - innerR, y: my - innerR, width: innerR * 2, height: innerR * 2))
        // 鏡面の斜めハイライト
        ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: alpha * 0.65).cgColor)
        ctx.setLineWidth(0.7)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: mx - 1.1, y: my + 0.8))
        ctx.addLine(to: CGPoint(x: mx + 0.8, y: my - 1.0))
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// 地面のアスファルト歩道縁石ラインと控えめな白線（静的キャッシュ描画）
    private func drawRoadSurfaceBase(viewportOffsetX: CGFloat, viewportWidth: CGFloat, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        ctx.saveGState()
        // うっすら暗いアスファルト帯
        let asphaltBright = 0.08 + lighting.buildingTintR * 0.28
        ctx.setFillColor(NSColor(calibratedRed: asphaltBright, green: asphaltBright * 1.04, blue: asphaltBright * 1.18, alpha: alpha * 0.42).cgColor)
        ctx.fill(CGRect(x: viewportOffsetX, y: 0, width: viewportWidth, height: 3.4))
        // 歩道と車道の細い縁石ハイライト
        ctx.setFillColor(NSColor(calibratedWhite: 0.86, alpha: alpha * 0.22).cgColor)
        ctx.fill(CGRect(x: viewportOffsetX, y: 3.2, width: viewportWidth, height: 0.6))
        // 路肩の控えめな白破線
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.94, alpha: alpha * 0.20).cgColor)
        ctx.setLineWidth(0.75)
        ctx.setLineDash(phase: 0, lengths: [14, 18])
        ctx.beginPath()
        ctx.move(to: CGPoint(x: viewportOffsetX, y: 1.2))
        ctx.addLine(to: CGPoint(x: viewportOffsetX + viewportWidth, y: 1.2))
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// 電線に止まる／飛び立つスズメとカラス
    private func drawWireBirds(visMinX: CGFloat, visMaxX: CGFloat, in ctx: CGContext, alpha: CGFloat) {
        guard !wireBirds.isEmpty else { return }
        ctx.saveGState()
        ctx.setLineCap(.round)
        for bird in wireBirds where bird.x >= visMinX - 25 && bird.x <= visMaxX + 25 {
            let bodyColor = bird.isCrow
                ? NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.19, alpha: alpha * 0.92).cgColor
                : NSColor(calibratedRed: 0.42, green: 0.34, blue: 0.28, alpha: alpha * 0.90).cgColor
            if bird.isFlying {
                let flap = sin(bird.wingPhase) * (bird.isCrow ? 3.2 : 2.1)
                let span: CGFloat = bird.isCrow ? 4.2 : 2.6
                ctx.setStrokeColor(bodyColor)
                ctx.setLineWidth(bird.isCrow ? 1.25 : 0.95)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: bird.x - span, y: bird.y + flap))
                ctx.addQuadCurve(to: CGPoint(x: bird.x, y: bird.y), control: CGPoint(x: bird.x - span * 0.45, y: bird.y + flap * 0.7 + 1.0))
                ctx.addQuadCurve(to: CGPoint(x: bird.x + span, y: bird.y + flap), control: CGPoint(x: bird.x + span * 0.45, y: bird.y + flap * 0.7 + 1.0))
                ctx.strokePath()
            } else {
                let hop = max(0, sin(bird.hopPhase) - 0.85) * 3.5
                let bw: CGFloat = bird.isCrow ? 4.4 : 3.0
                let bh: CGFloat = bird.isCrow ? 2.8 : 2.1
                let bx = bird.x
                let by = bird.y + 0.6 + hop
                ctx.setFillColor(bodyColor)
                ctx.fillEllipse(in: CGRect(x: bx - bw * 0.5, y: by, width: bw, height: bh))
                // 小さな頭とくちばし
                let hx = bx + bird.facing * (bw * 0.38)
                let hy = by + bh * 0.72
                let hr: CGFloat = bird.isCrow ? 1.25 : 0.95
                ctx.fillEllipse(in: CGRect(x: hx - hr, y: hy - hr, width: hr * 2, height: hr * 2))
                // 尾羽
                ctx.setStrokeColor(bodyColor)
                ctx.setLineWidth(bird.isCrow ? 1.1 : 0.8)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: bx - bird.facing * (bw * 0.35), y: by + 0.8))
                ctx.addLine(to: CGPoint(x: bx - bird.facing * (bw * 0.85), y: by - 1.0))
                ctx.strokePath()
            }
        }
        ctx.restoreGState()
    }

    /// ひとり暮らしアパート（4部屋：PC作業／ベッドでスマホ・就寝／筋トレ・ストレッチ／TV・読書）
    private func drawApartmentHouseWindows(
        _ b: TownBuilding,
        hour: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let phase = b.apartmentPhase
        let padX: CGFloat = 5.0
        let gapX: CGFloat = 3.8
        let winW = max(14.0, (b.width - padX * 2 - gapX) * 0.5)
        let leftX = b.x + padX
        let rightX = leftX + winW + gapX
        let bottomY: CGFloat = 6.0
        let floor1H = max(13.0, min(17.5, (b.height - 13.0) * 0.44))
        let topY = bottomY + floor1H + 4.2
        let floor2H = max(13.0, min(17.5, b.height - topY - 4.0))
        guard floor2H >= 11.0 else { return }

        let pcLit = (hour >= 18.0 || hour < 2.5)
        let phoneBedLit = (hour >= 21.0 || hour < 1.5)
        let workoutLit = (hour >= 6.5 && hour < 9.5) || (hour >= 18.5 && hour < 23.0)
        let relaxLit = (hour >= 17.5 && hour < 24.0) || (hour >= 6.5 && hour < 8.5)

        let silColor = NSColor(calibratedRed: 0.14, green: 0.15, blue: 0.22, alpha: alpha * 0.90).cgColor
        let frameColor = NSColor(calibratedRed: 0.18, green: 0.21, blue: 0.30, alpha: alpha * 0.90).cgColor

        ctx.saveGState()
        ctx.setLineCap(.round)

        // 1) 2F左：深夜PC作業・ゲーム部屋（青白いモニターの微かな光＋タイピング）
        do {
            let r = CGRect(x: leftX, y: topY, width: winW, height: floor2H)
            let flicker = 0.88 + 0.12 * sin(phase * 5.2)
            let bg = pcLit
                ? NSColor(calibratedRed: 0.44 * flicker, green: 0.64 * flicker, blue: 0.92, alpha: (0.72 + 0.22 * lighting.windowLightAlpha) * alpha)
                : NSColor(calibratedRed: 0.14, green: 0.17, blue: 0.24, alpha: 0.72 * alpha)
            ctx.setFillColor(bg.cgColor)
            ctx.fill(r)
            if pcLit {
                ctx.saveGState()
                ctx.clip(to: r)
                // デスク＆光るモニター
                let deskY = r.minY + 4.6
                ctx.setFillColor(silColor)
                ctx.fill(CGRect(x: r.minX + 1.5, y: r.minY, width: r.width - 3.0, height: 1.0))
                ctx.fill(CGRect(x: r.minX + 2.0, y: deskY - 0.8, width: r.width * 0.55, height: 1.1))
                ctx.setFillColor(NSColor(calibratedRed: 0.86, green: 0.95, blue: 1.0, alpha: 0.92 * alpha).cgColor)
                ctx.fill(CGRect(x: r.minX + 3.0, y: deskY + 0.6, width: 1.8, height: 4.5))
                // 椅子に座ってキーボードを打つ住人
                let px = r.maxX - 5.5
                let sway = sin(phase * 2.4) * 0.5
                ctx.setFillColor(silColor)
                ctx.fill(CGRect(x: px - 1.6, y: r.minY + 1.5, width: 3.2, height: 5.0))
                ctx.fillEllipse(in: CGRect(x: px - 1.5 + sway, y: r.minY + 6.8, width: 3.0, height: 3.0))
                ctx.setStrokeColor(silColor)
                ctx.setLineWidth(1.1)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: px - 0.8, y: r.minY + 5.6))
                ctx.addLine(to: CGPoint(x: r.minX + 6.4, y: deskY + 0.8 + sin(phase * 9.0) * 0.4))
                ctx.strokePath()
                ctx.restoreGState()
            }
            ctx.setStrokeColor(frameColor)
            ctx.setLineWidth(0.85)
            ctx.stroke(r)
        }

        // 2) 2F右：ベッドでスマホを見ながら夜更かし（暗い部屋に小さな青い画面光）
        do {
            let r = CGRect(x: rightX, y: topY, width: winW, height: floor2H)
            let bg = phoneBedLit
                ? NSColor(calibratedRed: 0.16, green: 0.21, blue: 0.34, alpha: 0.86 * alpha)
                : NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.20, alpha: 0.74 * alpha)
            ctx.setFillColor(bg.cgColor)
            ctx.fill(r)
            if phoneBedLit {
                ctx.saveGState()
                ctx.clip(to: r)
                // ローベッド＋寝そべる住人
                ctx.setFillColor(silColor)
                ctx.fill(CGRect(x: r.minX + 1.5, y: r.minY, width: r.width - 3.0, height: 2.6))
                ctx.fillEllipse(in: CGRect(x: r.minX + 4.0, y: r.minY + 2.4, width: 7.2, height: 2.8))
                ctx.fillEllipse(in: CGRect(x: r.minX + 10.6, y: r.minY + 3.0, width: 2.8, height: 2.8))
                // 顔を照らす小さな青いスマホ光
                let phoneC = CGPoint(x: r.minX + 14.2, y: r.minY + 5.0)
                if let pGrad = CGGradient(
                    colorsSpace: MiniTownEngine.sharedRGB,
                    colors: [
                        NSColor(calibratedRed: 0.62, green: 0.86, blue: 1.0, alpha: 0.78 * alpha).cgColor,
                        NSColor(calibratedRed: 0.45, green: 0.72, blue: 1.0, alpha: 0).cgColor
                    ] as CFArray,
                    locations: [0, 1]
                ) {
                    ctx.drawRadialGradient(pGrad, startCenter: phoneC, startRadius: 0.3, endCenter: phoneC, endRadius: 5.5, options: [])
                }
                ctx.setFillColor(NSColor(calibratedRed: 0.86, green: 0.96, blue: 1.0, alpha: 0.95 * alpha).cgColor)
                ctx.fill(CGRect(x: phoneC.x - 0.6, y: phoneC.y - 0.8, width: 1.2, height: 1.8))
                ctx.restoreGState()
            }
            ctx.setStrokeColor(frameColor)
            ctx.setLineWidth(0.85)
            ctx.stroke(r)
        }

        // 3) 1F左：筋トレ・ストレッチ部屋（スクワット＆腕上げシルエット）
        do {
            let r = CGRect(x: leftX, y: bottomY, width: winW, height: floor1H)
            let bg = workoutLit
                ? NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.66, alpha: (0.76 + 0.20 * lighting.windowLightAlpha) * alpha)
                : NSColor(calibratedRed: 0.14, green: 0.16, blue: 0.23, alpha: 0.72 * alpha)
            ctx.setFillColor(bg.cgColor)
            ctx.fill(r)
            if workoutLit {
                ctx.saveGState()
                ctx.clip(to: r)
                let rep = (sin(phase * 2.2) + 1.0) * 0.5 // 0...1
                let cx = r.midX
                let hipY = r.minY + 3.4 + rep * 2.0
                let shY = hipY + 4.4
                let headY = shY + 2.2
                ctx.setStrokeColor(silColor)
                ctx.setLineWidth(1.3)
                ctx.beginPath()
                // 脚（スクワット屈伸）
                ctx.move(to: CGPoint(x: cx - 2.4, y: r.minY + 0.4))
                ctx.addLine(to: CGPoint(x: cx - 1.2, y: hipY))
                ctx.addLine(to: CGPoint(x: cx + 1.2, y: hipY))
                ctx.addLine(to: CGPoint(x: cx + 2.4, y: r.minY + 0.4))
                // 胴体と上げ下げする両腕
                ctx.move(to: CGPoint(x: cx, y: hipY))
                ctx.addLine(to: CGPoint(x: cx, y: shY))
                ctx.move(to: CGPoint(x: cx - 3.4, y: shY - 1.2 + rep * 3.0))
                ctx.addLine(to: CGPoint(x: cx, y: shY - 0.4))
                ctx.addLine(to: CGPoint(x: cx + 3.4, y: shY - 1.2 + rep * 3.0))
                ctx.strokePath()
                ctx.setFillColor(silColor)
                ctx.fillEllipse(in: CGRect(x: cx - 1.4, y: headY - 1.4, width: 2.8, height: 2.8))
                ctx.restoreGState()
            }
            ctx.setStrokeColor(frameColor)
            ctx.setLineWidth(0.85)
            ctx.stroke(r)
        }

        // 4) 1F右：テレビ＆くつろぎ部屋
        do {
            let r = CGRect(x: rightX, y: bottomY, width: winW, height: floor1H)
            let bg = relaxLit
                ? NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.54, alpha: (0.74 + 0.22 * lighting.windowLightAlpha) * alpha)
                : NSColor(calibratedRed: 0.13, green: 0.15, blue: 0.22, alpha: 0.72 * alpha)
            ctx.setFillColor(bg.cgColor)
            ctx.fill(r)
            if relaxLit {
                ctx.saveGState()
                ctx.clip(to: r)
                // 左端の小さなテレビ＆ほんのり点滅する画面光
                let tvFlicker = 0.75 + 0.25 * sin(phase * 4.3)
                ctx.setFillColor(NSColor(calibratedRed: 0.70, green: 0.86, blue: 1.0, alpha: 0.65 * tvFlicker * alpha).cgColor)
                ctx.fill(CGRect(x: r.minX + 1.4, y: r.minY + 2.2, width: 1.8, height: 4.2))
                // ちゃぶ台＆座ってくつろぐ住人
                ctx.setFillColor(silColor)
                ctx.fill(CGRect(x: r.midX - 3.0, y: r.minY + 1.8, width: 5.5, height: 1.2))
                let sx = r.maxX - 4.4
                let bob = sin(phase * 1.4) * 0.4
                ctx.fill(CGRect(x: sx - 1.6, y: r.minY + 0.6, width: 3.4, height: 4.4))
                ctx.fillEllipse(in: CGRect(x: sx - 1.4, y: r.minY + 5.2 + bob, width: 2.8, height: 2.8))
                ctx.restoreGState()
            }
            ctx.setStrokeColor(frameColor)
            ctx.setLineWidth(0.85)
            ctx.stroke(r)
        }

        ctx.restoreGState()
    }

    /// ネオン街のガラス張り雑居ビル（2Fバーカウンター＋3Fカラオケ/ラウンジシルエット）
    private func drawNeonLoungeWindows(
        _ b: TownBuilding,
        hour: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        lighting: TownLighting
    ) {
        let isOpen = (hour >= 17.5 || hour < 4.5)
        let phase = b.loungePhase
        let padX: CGFloat = 5.0
        let winW = max(24.0, b.width - padX * 2)
        let winX = b.x + padX
        let f2Y: CGFloat = 15.0
        let f2H: CGFloat = min(15.5, max(12.0, (b.height - 20.0) * 0.44))
        let f3Y = f2Y + f2H + 4.0
        let f3H = min(15.5, max(11.0, b.height - f3Y - 4.0))
        guard f3H >= 10.0 else { return }

        let silColor = NSColor(calibratedRed: 0.14, green: 0.11, blue: 0.18, alpha: alpha * 0.90).cgColor
        let frameColor = NSColor(calibratedRed: 0.24, green: 0.20, blue: 0.34, alpha: alpha * 0.92).cgColor

        ctx.saveGState()
        ctx.setLineCap(.round)

        // 2F：琥珀色のバーカウンター（バーテンダー＆スツールで飲む客）
        do {
            let r = CGRect(x: winX, y: f2Y, width: winW, height: f2H)
            if isOpen {
                ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.66, blue: 0.32, alpha: (0.72 + 0.22 * lighting.windowLightAlpha) * alpha).cgColor)
                ctx.fill(r)
                ctx.saveGState()
                ctx.clip(to: r)
                // ペンダントライト2灯
                for px in [r.minX + winW * 0.30, r.minX + winW * 0.70] {
                    ctx.setStrokeColor(silColor)
                    ctx.setLineWidth(0.7)
                    ctx.beginPath()
                    ctx.move(to: CGPoint(x: px, y: r.maxY))
                    ctx.addLine(to: CGPoint(x: px, y: r.maxY - 2.6))
                    ctx.strokePath()
                    ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.92, blue: 0.68, alpha: 0.92 * alpha).cgColor)
                    ctx.fillEllipse(in: CGRect(x: px - 1.4, y: r.maxY - 3.6, width: 2.8, height: 1.6))
                }
                // バーカウンター
                let barY = r.minY + 4.4
                ctx.setFillColor(silColor)
                ctx.fill(CGRect(x: r.minX + 2.0, y: r.minY, width: winW - 4.0, height: barY - r.minY))
                // 客2人＋バーテンダーのシルエット
                let guests: [(CGFloat, CGFloat)] = [
                    (r.minX + winW * 0.26, 0.0),
                    (r.minX + winW * 0.54, 1.8),
                    (r.minX + winW * 0.78, 3.4)
                ]
                for (gx, seed) in guests {
                    let nod = sin(phase * 1.9 + seed) * 0.45
                    ctx.fill(CGRect(x: gx - 1.5, y: barY, width: 3.0, height: 3.6))
                    ctx.fillEllipse(in: CGRect(x: gx - 1.4, y: barY + 3.8 + nod, width: 2.8, height: 2.8))
                }
                ctx.restoreGState()
            } else {
                ctx.setFillColor(NSColor(calibratedRed: 0.14, green: 0.16, blue: 0.24, alpha: 0.74 * alpha).cgColor)
                ctx.fill(r)
            }
            ctx.setStrokeColor(frameColor)
            ctx.setLineWidth(0.9)
            ctx.stroke(r)
        }

        // 3F：ピンク＆シアン照明のカラオケ／ラウンジ
        do {
            let r = CGRect(x: winX, y: f3Y, width: winW, height: f3H)
            if isOpen {
                let pulse = 0.5 + 0.5 * sin(phase * 2.8)
                let bgCol = NSColor(
                    calibratedRed: 0.56 + 0.28 * pulse,
                    green: 0.24 + 0.20 * (1 - pulse),
                    blue: 0.78 + 0.16 * (1 - pulse),
                    alpha: (0.72 + 0.22 * lighting.windowLightAlpha) * alpha
                )
                ctx.setFillColor(bgCol.cgColor)
                ctx.fill(r)
                ctx.saveGState()
                ctx.clip(to: r)
                // 左でマイクを持って揺れながら歌うシルエット
                let singerX = r.minX + winW * 0.28 + sin(phase * 2.4) * 1.2
                ctx.setFillColor(silColor)
                ctx.fill(CGRect(x: singerX - 1.5, y: r.minY, width: 3.0, height: 5.8))
                ctx.fillEllipse(in: CGRect(x: singerX - 1.4, y: r.minY + 6.0, width: 2.8, height: 2.8))
                ctx.setStrokeColor(silColor)
                ctx.setLineWidth(1.1)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: singerX + 1.0, y: r.minY + 4.8))
                ctx.addLine(to: CGPoint(x: singerX + 3.2, y: r.minY + 7.2 + sin(phase * 5.0) * 0.6))
                ctx.strokePath()
                // 右側のソファで盛り上がる仲間2人
                ctx.setFillColor(silColor)
                ctx.fill(CGRect(x: r.minX + winW * 0.52, y: r.minY, width: winW * 0.42, height: 3.2))
                for (ox, s) in [(winW * 0.64, CGFloat(0.4)), (winW * 0.82, CGFloat(2.2))] {
                    let sway = sin(phase * 3.4 + s) * 0.6
                    ctx.fill(CGRect(x: r.minX + ox - 1.4, y: r.minY + 2.8, width: 2.8, height: 3.4))
                    ctx.fillEllipse(in: CGRect(x: r.minX + ox - 1.3 + sway, y: r.minY + 6.2, width: 2.6, height: 2.6))
                }
                ctx.restoreGState()
            } else {
                ctx.setFillColor(NSColor(calibratedRed: 0.14, green: 0.16, blue: 0.24, alpha: 0.74 * alpha).cgColor)
                ctx.fill(r)
            }
            ctx.setStrokeColor(frameColor)
            ctx.setLineWidth(0.9)
            ctx.stroke(r)
        }

        ctx.restoreGState()
    }

    /// 深夜のラーメン屋台（木の屋台・揺れる赤のれん・赤提灯・店主＆丸椅子で麺をすする客）
    private func drawRamenStall(_ stall: TownRamenStall, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let cx = stall.x
        let w: CGFloat = 24.0
        let left = cx - w * 0.5
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 屋台まわりの温かいオレンジ色の灯り
        if let grad = CGGradient(
            colorsSpace: MiniTownEngine.sharedRGB,
            colors: [
                NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.34, alpha: 0.34 * alpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.60, blue: 0.24, alpha: 0.08 * alpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.56, blue: 0.20, alpha: 0).cgColor
            ] as CFArray,
            locations: [0.0, 0.5, 1.0]
        ) {
            ctx.drawRadialGradient(grad, startCenter: CGPoint(x: cx, y: 10.0), startRadius: 2.0, endCenter: CGPoint(x: cx, y: 10.0), endRadius: 24.0, options: [])
        }

        // 屋台内の温かい光背景
        ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.80, blue: 0.44, alpha: 0.62 * alpha).cgColor)
        ctx.fill(CGRect(x: left + 1.5, y: 6.5, width: w - 3.0, height: 8.5))

        // 店主シルエット（カウンター奥で湯切りっぽく動く）
        let chefBob = sin(stall.phase * 2.2) * 0.5
        ctx.setFillColor(NSColor(calibratedRed: 0.20, green: 0.13, blue: 0.10, alpha: 0.82 * alpha).cgColor)
        ctx.fill(CGRect(x: cx - 1.6, y: 6.5, width: 3.2, height: 4.5))
        ctx.fillEllipse(in: CGRect(x: cx - 1.45, y: 11.1 + chefBob * 0.4, width: 2.9, height: 2.9))
        // 店主の白い鉢巻
        ctx.setFillColor(NSColor(calibratedWhite: 0.96, alpha: 0.9 * alpha).cgColor)
        ctx.fill(CGRect(x: cx - 1.4, y: 12.6 + chefBob * 0.4, width: 2.8, height: 0.65))

        // 屋台の木製カウンター＆車輪
        ctx.setFillColor(NSColor(calibratedRed: 0.36, green: 0.22, blue: 0.14, alpha: 0.96 * alpha).cgColor)
        ctx.fill(CGRect(x: left + 1.0, y: 2.2, width: w - 2.0, height: 5.2))
        ctx.setFillColor(NSColor(calibratedRed: 0.48, green: 0.32, blue: 0.20, alpha: 0.96 * alpha).cgColor)
        ctx.fill(CGRect(x: left, y: 7.0, width: w, height: 1.2))
        // 屋台の車輪
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.16, alpha: 0.92 * alpha).cgColor)
        ctx.setLineWidth(1.0)
        ctx.strokeEllipse(in: CGRect(x: left + 2.5, y: 0.2, width: 4.2, height: 4.2))
        ctx.strokeEllipse(in: CGRect(x: left + w - 6.7, y: 0.2, width: 4.2, height: 4.2))

        // 左右の柱＆屋根
        ctx.setStrokeColor(NSColor(calibratedRed: 0.28, green: 0.18, blue: 0.12, alpha: 0.95 * alpha).cgColor)
        ctx.setLineWidth(1.2)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: left + 1.4, y: 7.4))
        ctx.addLine(to: CGPoint(x: left + 1.4, y: 15.6))
        ctx.move(to: CGPoint(x: left + w - 1.4, y: 7.4))
        ctx.addLine(to: CGPoint(x: left + w - 1.4, y: 15.6))
        ctx.strokePath()

        let roof = CGMutablePath()
        roof.move(to: CGPoint(x: left - 1.8, y: 15.2))
        roof.addLine(to: CGPoint(x: left + w + 1.8, y: 15.2))
        roof.addLine(to: CGPoint(x: left + w + 0.6, y: 17.8))
        roof.addLine(to: CGPoint(x: left - 0.6, y: 17.8))
        roof.closeSubpath()
        ctx.addPath(roof)
        ctx.setFillColor(NSColor(calibratedRed: 0.22, green: 0.15, blue: 0.12, alpha: 0.96 * alpha).cgColor)
        ctx.fillPath()

        // 風で揺れる赤い3分割のれん
        let sway = sin(clock * 2.5 + stall.phase) * 0.65 + windNow * 1.4
        let flaps = 3
        let flapW = (w - 3.6) / CGFloat(flaps)
        ctx.setFillColor(NSColor(calibratedRed: 0.78, green: 0.18, blue: 0.16, alpha: 0.94 * alpha).cgColor)
        for f in 0..<flaps {
            let fx = left + 1.8 + CGFloat(f) * flapW + 0.35
            let fw = flapW - 0.7
            let p = CGMutablePath()
            p.move(to: CGPoint(x: fx, y: 15.2))
            p.addLine(to: CGPoint(x: fx + fw, y: 15.2))
            p.addLine(to: CGPoint(x: fx + fw + sway, y: 11.4))
            p.addLine(to: CGPoint(x: fx + sway, y: 11.4))
            p.closeSubpath()
            ctx.addPath(p)
            ctx.fillPath()
        }

        // 軒先の小さな赤提灯
        let lc = CGPoint(x: left - 1.0 + sway * 0.5, y: 12.6)
        ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.24, blue: 0.18, alpha: 0.96 * alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: lc.x - 1.4, y: lc.y - 2.0, width: 2.8, height: 4.0))

        // 丸椅子に座ってラーメンをすするお客さん（1〜2人）
        let guestOffsets: [CGFloat] = stall.guestCount >= 2 ? [-5.2, 5.2] : [-4.5]
        for (idx, ox) in guestOffsets.enumerated() {
            let gx = cx + ox
            let slurp = max(0, sin(stall.phase * 1.8 + CGFloat(idx) * 2.3)) * 0.7
            // 丸椅子
            ctx.setStrokeColor(NSColor(calibratedRed: 0.34, green: 0.24, blue: 0.18, alpha: 0.88 * alpha).cgColor)
            ctx.setLineWidth(0.9)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: gx - 1.2, y: 0))
            ctx.addLine(to: CGPoint(x: gx - 1.0, y: 4.2))
            ctx.move(to: CGPoint(x: gx + 1.2, y: 0))
            ctx.addLine(to: CGPoint(x: gx + 1.0, y: 4.2))
            ctx.strokePath()
            // 客シルエット
            ctx.setFillColor(NSColor(calibratedRed: 0.18, green: 0.20, blue: 0.28, alpha: 0.94 * alpha).cgColor)
            ctx.fill(CGRect(x: gx - 1.6, y: 3.6, width: 3.2, height: 5.0))
            ctx.fillEllipse(in: CGRect(x: gx - 1.5, y: 8.6 - slurp, width: 3.0, height: 3.0))
        }

        ctx.restoreGState()
    }

    /// 街角の光る自動販売機（夜に白くぽつんと灯る日本の風景）
    private func drawVendingMachine(_ vm: TownVendingMachine, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let w: CGFloat = 8.4
        let h: CGFloat = 14.2
        let rect = CGRect(x: vm.x - w * 0.5, y: 0.5, width: w, height: h)
        let glow = max(0.35, lighting.lampGlowAlpha)

        ctx.saveGState()

        // 夜の歩道をそっと照らす白い光暈
        if glow > 0.2, let grad = CGGradient(
            colorsSpace: MiniTownEngine.sharedRGB,
            colors: [
                NSColor(calibratedRed: 0.88, green: 0.95, blue: 1.0, alpha: 0.30 * glow * alpha).cgColor,
                NSColor(calibratedRed: 0.82, green: 0.92, blue: 1.0, alpha: 0).cgColor
            ] as CFArray,
            locations: [0, 1]
        ) {
            let c = CGPoint(x: vm.x, y: 8.5)
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 1.0, endCenter: c, endRadius: 14.0, options: [])
        }

        // 本体ボディ
        ctx.setFillColor(NSColor(calibratedHue: vm.accentHue, saturation: 0.28, brightness: 0.88, alpha: alpha * 0.95).cgColor)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 1.0, cornerHeight: 1.0, transform: nil))
        ctx.fillPath()

        // 明るい商品ディスプレイ窓
        let dispRect = CGRect(x: rect.minX + 1.0, y: rect.minY + 5.6, width: w - 2.0, height: 6.8)
        ctx.setFillColor(NSColor(calibratedRed: 0.95, green: 0.98, blue: 1.0, alpha: (0.72 + 0.25 * glow) * alpha).cgColor)
        ctx.fill(dispRect)

        // 3段の小さなドリンク缶カラー列
        let rowCols: [NSColor] = [
            NSColor(calibratedRed: 0.92, green: 0.26, blue: 0.24, alpha: 0.85 * alpha),
            NSColor(calibratedRed: 0.24, green: 0.62, blue: 0.94, alpha: 0.85 * alpha),
            NSColor(calibratedRed: 0.26, green: 0.78, blue: 0.44, alpha: 0.85 * alpha)
        ]
        for r in 0..<3 {
            let ry = dispRect.minY + 1.0 + CGFloat(r) * 2.0
            ctx.setFillColor(rowCols[r].cgColor)
            ctx.fill(CGRect(x: dispRect.minX + 0.7, y: ry, width: dispRect.width - 1.4, height: 1.1))
        }

        // 下部の取り出し口スロット
        ctx.setFillColor(NSColor(calibratedWhite: 0.14, alpha: alpha * 0.92).cgColor)
        ctx.fill(CGRect(x: rect.minX + 1.4, y: rect.minY + 1.6, width: w - 2.8, height: 2.2))

        // 外枠
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.26, alpha: alpha * 0.75).cgColor)
        ctx.setLineWidth(0.6)
        ctx.stroke(rect)

        ctx.restoreGState()
    }

    /// 街角のシンプルな木製ベンチ
    private func drawBench(_ bench: TownBench, in ctx: CGContext, alpha: CGFloat) {
        let w: CGFloat = 17.0
        let left = bench.x - w * 0.5
        ctx.saveGState()
        // 鉄の脚
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.18, alpha: alpha * 0.92).cgColor)
        ctx.setLineWidth(1.2)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: left + 2.2, y: 0))
        ctx.addLine(to: CGPoint(x: left + 2.2, y: 6.4))
        ctx.move(to: CGPoint(x: left + w - 2.2, y: 0))
        ctx.addLine(to: CGPoint(x: left + w - 2.2, y: 6.4))
        ctx.strokePath()
        // 木製の座面＆背もたれ
        ctx.setFillColor(NSColor(calibratedRed: 0.46, green: 0.32, blue: 0.20, alpha: alpha * 0.94).cgColor)
        ctx.fill(CGRect(x: left, y: 3.4, width: w, height: 1.3))
        ctx.fill(CGRect(x: left + 0.4, y: 5.5, width: w - 0.8, height: 1.3))
        ctx.restoreGState()
    }

    /// 朝のゴミ出しスポット（白いゴミ袋＋青いカラスよけネット）
    private func drawTrashSpot(_ trash: TownTrashSpot, in ctx: CGContext, alpha: CGFloat) {
        let cx = trash.x
        ctx.saveGState()
        // 半透明の白いゴミ袋（3つ）
        ctx.setFillColor(NSColor(calibratedRed: 0.94, green: 0.96, blue: 0.98, alpha: 0.88 * alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - 5.2, y: 0.2, width: 4.8, height: 4.4))
        ctx.fillEllipse(in: CGRect(x: cx - 1.8, y: 0.2, width: 5.0, height: 5.2))
        ctx.fillEllipse(in: CGRect(x: cx + 1.6, y: 0.2, width: 4.4, height: 4.0))

        // 上からかけた青いカラスよけネット
        let netPath = CGMutablePath()
        netPath.move(to: CGPoint(x: cx - 6.0, y: 0.4))
        netPath.addQuadCurve(to: CGPoint(x: cx + 6.4, y: 0.4), control: CGPoint(x: cx + 0.2, y: 7.4))
        netPath.closeSubpath()
        ctx.addPath(netPath)
        ctx.setFillColor(NSColor(calibratedRed: 0.16, green: 0.48, blue: 0.88, alpha: 0.34 * alpha).cgColor)
        ctx.fillPath()
        ctx.addPath(netPath)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.24, green: 0.62, blue: 0.98, alpha: 0.72 * alpha).cgColor)
        ctx.setLineWidth(0.7)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: - レア事件イベント（尾行者 & 深夜の追跡劇）

    /// 帽子を目深にかぶった怪しい尾行者（振り返られると反対を向いて知らんぷり）
    private func drawStalker(_ s: TownStalkerEvent, groundY: CGFloat, in ctx: CGContext, alpha: CGFloat, daylightRim: CGFloat) {
        let baseX = s.x
        let baseY = groundY
        let h: CGFloat = 17.0
        let playingDumb = s.lookBackTimer > 0
        let stride = playingDumb ? 0 : sin(s.walkPhase) * 2.6
        let leanX: CGFloat = playingDumb ? -s.direction * 0.4 : s.direction * 2.0

        let hipY = baseY + h * 0.36
        let shoulderY = baseY + h * 0.76
        let headY = baseY + h * 0.90 + (playingDumb ? 0.5 : -0.4)

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 脚
        ctx.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.24, blue: 0.32, alpha: alpha * 0.95).cgColor)
        ctx.setLineWidth(1.5)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: baseX, y: hipY))
        ctx.addLine(to: CGPoint(x: baseX - stride, y: baseY))
        ctx.move(to: CGPoint(x: baseX, y: hipY))
        ctx.addLine(to: CGPoint(x: baseX + stride, y: baseY))
        ctx.strokePath()

        // 丈の長い怪しいトレンチコート
        let coat = CGMutablePath()
        coat.move(to: CGPoint(x: baseX + leanX - 2.5, y: shoulderY))
        coat.addLine(to: CGPoint(x: baseX + leanX + 2.5, y: shoulderY))
        coat.addLine(to: CGPoint(x: baseX + 4.0, y: baseY + 2.6))
        coat.addLine(to: CGPoint(x: baseX - 4.0, y: baseY + 2.6))
        coat.closeSubpath()
        ctx.setFillColor(NSColor(calibratedRed: 0.24, green: 0.22, blue: 0.26, alpha: alpha * 0.96).cgColor)
        ctx.addPath(coat)
        ctx.fillPath()

        // 頭
        let headRect = CGRect(x: baseX + leanX - 2.3, y: headY - 2.3, width: 4.6, height: 4.6)
        ctx.setFillColor(NSColor(calibratedRed: 0.26, green: 0.26, blue: 0.32, alpha: alpha * 0.96).cgColor)
        ctx.fillEllipse(in: headRect)

        // 目深にかぶった中折れ帽（つば＋クラウン）
        let hatY = headY + 1.4
        ctx.setFillColor(NSColor(calibratedRed: 0.16, green: 0.15, blue: 0.20, alpha: alpha * 0.98).cgColor)
        ctx.fill(CGRect(x: baseX + leanX - 3.9, y: hatY, width: 7.8, height: 1.1))
        ctx.fill(CGRect(x: baseX + leanX - 2.2, y: hatY + 1.0, width: 4.4, height: 2.2))

        // 輪郭リム
        let rim = NSColor(calibratedRed: 0.84, green: 0.88, blue: 0.96, alpha: alpha * 0.42 * max(0.5, daylightRim)).cgColor
        ctx.setStrokeColor(rim)
        ctx.setLineWidth(0.65)
        ctx.addPath(coat)
        ctx.strokePath()
        ctx.stroke(CGRect(x: baseX + leanX - 3.9, y: hatY, width: 7.8, height: 1.1))

        ctx.restoreGState()
    }

    /// 深夜の怪盗（白い風呂敷包み）vs おまわりさん（制帽＆懐中電灯）
    private func drawChaseEvent(
        _ c: TownChaseEvent,
        thiefGroundY: CGFloat,
        copGroundY: CGFloat,
        in ctx: CGContext,
        alpha: CGFloat,
        daylightRim: CGFloat
    ) {
        let dir = c.direction
        let rimColor = NSColor(calibratedRed: 0.86, green: 0.91, blue: 0.98, alpha: alpha * 0.45 * max(0.55, daylightRim)).cgColor

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 1. 逃げる人物（リアル寄りの黒パーカー＋手提げボストンバッグでダッシュ）
        do {
            let tx = c.thiefX
            let ty = thiefGroundY
            let run = sin(c.runPhase) * 4.4
            let bob = abs(cos(c.runPhase)) * 1.6
            let hipY = ty + 6.2 + bob
            let shoulderY = ty + 11.4 + bob
            let headY = ty + 13.8 + bob
            let lean = dir * 3.0

            // 大きく開いたダッシュ脚
            ctx.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.24, blue: 0.32, alpha: alpha * 0.96).cgColor)
            ctx.setLineWidth(1.6)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: tx, y: hipY))
            ctx.addLine(to: CGPoint(x: tx - run, y: ty))
            ctx.move(to: CGPoint(x: tx, y: hipY))
            ctx.addLine(to: CGPoint(x: tx + run, y: ty + 0.8))
            ctx.strokePath()

            // 黒パーカーの体＆フード
            ctx.setStrokeColor(NSColor(calibratedRed: 0.15, green: 0.17, blue: 0.23, alpha: alpha * 0.98).cgColor)
            ctx.setLineWidth(3.8)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: tx, y: hipY))
            ctx.addLine(to: CGPoint(x: tx + lean, y: shoulderY))
            ctx.strokePath()

            // 手に抱えたダークボストンバッグ
            let bagRect = CGRect(x: tx - dir * 3.2 - 2.6, y: hipY - 1.2, width: 5.2, height: 3.4)
            ctx.setFillColor(NSColor(calibratedRed: 0.24, green: 0.20, blue: 0.22, alpha: alpha * 0.96).cgColor)
            ctx.addPath(CGPath(roundedRect: bagRect, cornerWidth: 1.0, cornerHeight: 1.0, transform: nil))
            ctx.fillPath()
            ctx.setStrokeColor(NSColor(calibratedWhite: 0.72, alpha: alpha * 0.38).cgColor)
            ctx.setLineWidth(0.55)
            ctx.stroke(bagRect)

            let hr: CGFloat = 2.45
            ctx.setFillColor(NSColor(calibratedRed: 0.16, green: 0.18, blue: 0.25, alpha: alpha * 0.98).cgColor)
            ctx.fillEllipse(in: CGRect(x: tx + lean - hr, y: headY - hr, width: hr * 2, height: hr * 2))
            ctx.setStrokeColor(rimColor)
            ctx.setLineWidth(0.65)
            ctx.strokeEllipse(in: CGRect(x: tx + lean - hr, y: headY - hr, width: hr * 2, height: hr * 2))
        }

        // 2. 追いかけるおまわりさん（紺の制服・制帽・懐中電灯の光）
        do {
            let cx = c.copX
            let cy = copGroundY
            let run = sin(c.runPhase + 1.2) * 4.2
            let bob = abs(cos(c.runPhase + 1.2)) * 1.5
            let hipY = cy + 6.4 + bob
            let shoulderY = cy + 12.0 + bob
            let headY = cy + 14.6 + bob
            let lean = dir * 2.4
            let lampOrigin = CGPoint(x: cx + lean + dir * 3.8, y: shoulderY - 0.8)

            // 懐中電灯の白い光円錐ビーム
            let beamLen: CGFloat = 34 * dir
            let beamPath = CGMutablePath()
            beamPath.move(to: CGPoint(x: lampOrigin.x, y: lampOrigin.y + 0.8))
            beamPath.addLine(to: CGPoint(x: lampOrigin.x + beamLen, y: lampOrigin.y + 8.5))
            beamPath.addLine(to: CGPoint(x: lampOrigin.x + beamLen, y: max(0, lampOrigin.y - 6.5)))
            beamPath.addLine(to: CGPoint(x: lampOrigin.x, y: lampOrigin.y - 0.8))
            beamPath.closeSubpath()

            ctx.saveGState()
            ctx.addPath(beamPath)
            ctx.clip()
            let cs = MiniTownEngine.sharedRGB
            let colors = [
                NSColor(calibratedRed: 1.0, green: 0.98, blue: 0.86, alpha: 0.42 * alpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.82, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
                ctx.drawLinearGradient(grad, start: lampOrigin, end: CGPoint(x: lampOrigin.x + beamLen, y: lampOrigin.y), options: [])
            }
            ctx.restoreGState()

            // 脚
            ctx.setStrokeColor(NSColor(calibratedRed: 0.16, green: 0.24, blue: 0.42, alpha: alpha * 0.96).cgColor)
            ctx.setLineWidth(1.6)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx, y: hipY))
            ctx.addLine(to: CGPoint(x: cx - run, y: cy))
            ctx.move(to: CGPoint(x: cx, y: hipY))
            ctx.addLine(to: CGPoint(x: cx + run, y: cy + 0.6))
            ctx.strokePath()

            // 紺色の制服胴体
            ctx.setStrokeColor(NSColor(calibratedRed: 0.18, green: 0.28, blue: 0.50, alpha: alpha * 0.98).cgColor)
            ctx.setLineWidth(3.8)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx, y: hipY))
            ctx.addLine(to: CGPoint(x: cx + lean, y: shoulderY))
            ctx.strokePath()

            // 懐中電灯を持つ腕
            ctx.setLineWidth(1.3)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx + lean, y: shoulderY - 0.6))
            ctx.addLine(to: lampOrigin)
            ctx.strokePath()

            // 頭 + 制帽 + 金の記章ドット
            let hr: CGFloat = 2.3
            ctx.setFillColor(NSColor(calibratedRed: 0.26, green: 0.28, blue: 0.36, alpha: alpha * 0.96).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx + lean - hr, y: headY - hr, width: hr * 2, height: hr * 2))

            ctx.setFillColor(NSColor(calibratedRed: 0.14, green: 0.24, blue: 0.46, alpha: alpha * 0.98).cgColor)
            ctx.fill(CGRect(x: cx + lean - 2.6, y: headY + 1.2, width: 5.2, height: 2.0))
            ctx.fill(CGRect(x: cx + lean - 1.5 + dir * 1.4, y: headY + 1.0, width: 3.4, height: 0.8))

            // 金色の小さな帽章
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.86, blue: 0.35, alpha: alpha * 0.95).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx + lean + dir * 0.8 - 0.5, y: headY + 1.8, width: 1.1, height: 1.1))
        }

        ctx.restoreGState()
    }

    /// ハザード停車した宅配バンから降りて段ボール箱を玄関へ届ける配達員
    private func drawDeliveryCourier(_ c: TownDeliveryCourier, groundY: CGFloat, in ctx: CGContext, alpha: CGFloat) {
        let x = c.x
        let y = groundY
        let dir = c.direction
        let moving = c.pauseAtDoor <= 0
        let stride = moving ? sin(c.walkPhase) * 3.4 : 0
        let bob = moving ? abs(cos(c.walkPhase)) * 1.2 : 0
        let hipY = y + 6.4 + bob
        let shY = y + 12.0 + bob
        let headY = y + 14.4 + bob
        let lean = moving ? dir * 1.4 : dir * 0.6

        ctx.saveGState()
        ctx.setLineCap(.round)

        // 脚
        ctx.setStrokeColor(NSColor(calibratedRed: 0.16, green: 0.22, blue: 0.26, alpha: alpha * 0.96).cgColor)
        ctx.setLineWidth(1.5)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x, y: hipY))
        ctx.addLine(to: CGPoint(x: x - stride, y: y))
        ctx.move(to: CGPoint(x: x, y: hipY))
        ctx.addLine(to: CGPoint(x: x + stride, y: y))
        ctx.strokePath()

        // 宅配ユニフォーム胴体（落ち着いた深緑系）
        ctx.setFillColor(NSColor(calibratedRed: 0.18, green: 0.36, blue: 0.32, alpha: alpha * 0.97).cgColor)
        ctx.fill(CGRect(x: x + lean - 2.2, y: hipY - 0.5, width: 4.4, height: shY - hipY + 0.8))

        // 頭＋ワークキャップ
        ctx.setFillColor(NSColor(calibratedRed: 0.24, green: 0.26, blue: 0.34, alpha: alpha * 0.96).cgColor)
        ctx.fillEllipse(in: CGRect(x: x + lean - 2.3, y: headY - 2.3, width: 4.6, height: 4.6))
        ctx.setFillColor(NSColor(calibratedRed: 0.16, green: 0.34, blue: 0.30, alpha: alpha * 0.98).cgColor)
        ctx.fill(CGRect(x: x + lean - 2.4, y: headY + 1.0, width: 4.8, height: 1.4))
        ctx.fill(CGRect(x: x + lean + (dir > 0 ? 0.4 : -3.4), y: headY + 0.9, width: 3.0, height: 0.7))

        // 抱えた茶色い段ボール箱（お届け前のみ）
        if c.carryingBox {
            let bx = x + lean + dir * 3.2
            let by = hipY + 1.2
            let boxRect = CGRect(x: bx - 2.6, y: by, width: 5.2, height: 4.2)
            ctx.setFillColor(NSColor(calibratedRed: 0.76, green: 0.58, blue: 0.38, alpha: alpha * 0.96).cgColor)
            ctx.fill(boxRect)
            ctx.setStrokeColor(NSColor(calibratedRed: 0.48, green: 0.34, blue: 0.20, alpha: alpha * 0.85).cgColor)
            ctx.setLineWidth(0.55)
            ctx.stroke(boxRect)
            // ガムテープの帯
            ctx.setFillColor(NSColor(calibratedRed: 0.88, green: 0.78, blue: 0.58, alpha: alpha * 0.85).cgColor)
            ctx.fill(CGRect(x: bx - 0.5, y: by + 2.4, width: 1.0, height: 1.8))
        }

        ctx.restoreGState()
    }

    /// 赤い郵便ポスト（日本の街角の四角い赤ポスト）
    private func drawMailbox(_ mb: TownMailbox, in ctx: CGContext, alpha: CGFloat) {
        let x = mb.x
        ctx.saveGState()
        // 支柱
        ctx.setFillColor(NSColor(calibratedWhite: 0.22, alpha: alpha * 0.94).cgColor)
        ctx.fill(CGRect(x: x - 0.9, y: 0, width: 1.8, height: 5.5))
        // 赤いポスト本体
        ctx.setFillColor(NSColor(calibratedRed: 0.86, green: 0.18, blue: 0.18, alpha: alpha * 0.96).cgColor)
        ctx.addPath(CGPath(roundedRect: CGRect(x: x - 2.6, y: 5.2, width: 5.2, height: 6.4), cornerWidth: 0.9, cornerHeight: 0.9, transform: nil))
        ctx.fillPath()
        // 差し出し口スリット
        ctx.setFillColor(NSColor(calibratedWhite: 0.12, alpha: alpha * 0.85).cgColor)
        ctx.fill(CGRect(x: x - 1.6, y: 9.6, width: 3.2, height: 0.8))
        ctx.restoreGState()
    }

    /// たまに出る小規模な道路工事（光るカラーコーン＋赤い誘導棒を振る警備員）
    private func drawRoadwork(_ rw: TownRoadworkEvent, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        let cx = rw.x
        ctx.saveGState()
        ctx.setLineCap(.round)

        // 2つの赤いカラーコーン（反射白帯＋上部LED点滅）
        let blink = sin(clock * 5.8) > 0
        for ox in [-12.0, 12.0] as [CGFloat] {
            let x = cx + ox
            let cone = CGMutablePath()
            cone.move(to: CGPoint(x: x - 2.3, y: 0))
            cone.addLine(to: CGPoint(x: x + 2.3, y: 0))
            cone.addLine(to: CGPoint(x: x + 0.6, y: 6.2))
            cone.addLine(to: CGPoint(x: x - 0.6, y: 6.2))
            cone.closeSubpath()
            ctx.addPath(cone)
            ctx.setFillColor(NSColor(calibratedRed: 0.94, green: 0.26, blue: 0.14, alpha: alpha * 0.96).cgColor)
            ctx.fillPath()
            // 白い反射帯
            ctx.setFillColor(NSColor(calibratedWhite: 0.96, alpha: alpha * 0.88).cgColor)
            ctx.fill(CGRect(x: x - 1.3, y: 2.5, width: 2.6, height: 1.1))
            // 点滅LED
            if blink {
                let pt = CGPoint(x: x, y: 6.8)
                if let g = CGGradient(
                    colorsSpace: MiniTownEngine.sharedRGB,
                    colors: [
                        NSColor(calibratedRed: 1.0, green: 0.20, blue: 0.14, alpha: (0.55 + 0.30 * lighting.lampGlowAlpha) * alpha).cgColor,
                        NSColor(calibratedRed: 1.0, green: 0.16, blue: 0.12, alpha: 0).cgColor
                    ] as CFArray,
                    locations: [0, 1]
                ) {
                    ctx.drawRadialGradient(g, startCenter: pt, startRadius: 0.3, endCenter: pt, endRadius: 6.5, options: [])
                }
                ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.28, blue: 0.20, alpha: alpha).cgColor)
                ctx.fillEllipse(in: CGRect(x: pt.x - 1.0, y: pt.y - 1.0, width: 2.0, height: 2.0))
            }
        }

        // 黄黒の小さなバリケード
        ctx.setFillColor(NSColor(calibratedRed: 0.95, green: 0.80, blue: 0.18, alpha: alpha * 0.94).cgColor)
        ctx.fill(CGRect(x: cx - 7.0, y: 4.0, width: 14.0, height: 1.8))
        ctx.setFillColor(NSColor(calibratedWhite: 0.12, alpha: alpha * 0.94).cgColor)
        for sx in [-5.4, -1.4, 2.6] as [CGFloat] {
            ctx.fill(CGRect(x: cx + sx, y: 4.0, width: 2.0, height: 1.8))
        }
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.24, alpha: alpha * 0.92).cgColor)
        ctx.setLineWidth(1.0)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: cx - 5.2, y: 0))
        ctx.addLine(to: CGPoint(x: cx - 5.2, y: 4.2))
        ctx.move(to: CGPoint(x: cx + 5.2, y: 0))
        ctx.addLine(to: CGPoint(x: cx + 5.2, y: 4.2))
        ctx.strokePath()

        // 反射ベスト＆赤い光る誘導棒を振る警備員
        let gx = cx + 17.5
        ctx.setStrokeColor(NSColor(calibratedRed: 0.16, green: 0.22, blue: 0.34, alpha: alpha * 0.96).cgColor)
        ctx.setLineWidth(1.5)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: gx - 1.2, y: 0))
        ctx.addLine(to: CGPoint(x: gx - 0.6, y: 6.2))
        ctx.move(to: CGPoint(x: gx + 1.2, y: 0))
        ctx.addLine(to: CGPoint(x: gx + 0.6, y: 6.2))
        ctx.strokePath()
        // 胴体＋蛍光黄緑の反射ベスト
        ctx.setFillColor(NSColor(calibratedRed: 0.16, green: 0.22, blue: 0.34, alpha: alpha * 0.96).cgColor)
        ctx.fill(CGRect(x: gx - 2.0, y: 6.0, width: 4.0, height: 5.8))
        ctx.setFillColor(NSColor(calibratedRed: 0.80, green: 0.96, blue: 0.28, alpha: alpha * 0.88).cgColor)
        ctx.fill(CGRect(x: gx - 1.8, y: 7.4, width: 3.6, height: 3.2))
        // 頭＋ヘルメット
        ctx.setFillColor(NSColor(calibratedRed: 0.24, green: 0.26, blue: 0.34, alpha: alpha * 0.96).cgColor)
        ctx.fillEllipse(in: CGRect(x: gx - 2.2, y: 11.8, width: 4.4, height: 4.4))
        ctx.setFillColor(NSColor(calibratedWhite: 0.94, alpha: alpha * 0.95).cgColor)
        ctx.fill(CGRect(x: gx - 2.4, y: 14.4, width: 4.8, height: 1.8))

        // 赤く光る誘導棒をゆっくり左右に振る
        let wave = sin(rw.wavePhase) * 0.55
        let hand = CGPoint(x: gx - 1.8, y: 10.6)
        let tip = CGPoint(x: hand.x - 4.2 + wave * 3.8, y: hand.y + 4.8 + cos(rw.wavePhase) * 1.2)
        if let bGrad = CGGradient(
            colorsSpace: MiniTownEngine.sharedRGB,
            colors: [
                NSColor(calibratedRed: 1.0, green: 0.18, blue: 0.18, alpha: (0.45 + 0.35 * lighting.lampGlowAlpha) * alpha).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.12, blue: 0.12, alpha: 0).cgColor
            ] as CFArray,
            locations: [0, 1]
        ) {
            ctx.drawRadialGradient(bGrad, startCenter: tip, startRadius: 0.5, endCenter: tip, endRadius: 8.5, options: [])
        }
        ctx.setStrokeColor(NSColor(calibratedRed: 1.0, green: 0.22, blue: 0.20, alpha: alpha * 0.98).cgColor)
        ctx.setLineWidth(1.5)
        ctx.beginPath()
        ctx.move(to: hand)
        ctx.addLine(to: tip)
        ctx.strokePath()

        ctx.restoreGState()
    }

    /// 街の野良猫（茶トラ・ハチワレ・三毛／歩く・丸まって寝る・高所で尻尾ゆらゆら・なでられ反応）
    private func drawStrayCat(_ cat: TownStrayCat, in ctx: CGContext, alpha: CGFloat) {
        let coatColor: NSColor = {
            switch cat.coat {
            case 0: return NSColor(calibratedRed: 0.78, green: 0.50, blue: 0.24, alpha: alpha * 0.95)
            case 1: return NSColor(calibratedRed: 0.16, green: 0.17, blue: 0.22, alpha: alpha * 0.95)
            default: return NSColor(calibratedRed: 0.88, green: 0.84, blue: 0.76, alpha: alpha * 0.95)
            }
        }()

        ctx.saveGState()
        ctx.translateBy(x: cat.x, y: cat.y)
        ctx.scaleBy(x: cat.direction, y: 1.0)
        ctx.setLineCap(.round)

        if cat.state == .napping || cat.state == .sheltering {
            // 丸くなってうずくまる姿
            ctx.setFillColor(coatColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: -3.2, y: 0.2, width: 6.4, height: 3.4))
            ctx.fillEllipse(in: CGRect(x: 1.6, y: 1.4, width: 2.8, height: 2.6))
            // 小さな三角耳
            let ear = CGMutablePath()
            ear.move(to: CGPoint(x: 2.2, y: 3.6))
            ear.addLine(to: CGPoint(x: 2.8, y: 5.0))
            ear.addLine(to: CGPoint(x: 3.5, y: 3.6))
            ear.closeSubpath()
            ctx.addPath(ear)
            ctx.fillPath()
        } else if cat.state == .perched || cat.state == .petted {
            // 座って尻尾をゆらゆらさせる姿
            let tailSway = sin(cat.tailPhase) * (cat.state == .petted ? 2.4 : 1.4)
            ctx.setStrokeColor(coatColor.cgColor)
            ctx.setLineWidth(1.1)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -2.0, y: 1.2))
            ctx.addQuadCurve(to: CGPoint(x: -4.2 + tailSway * 0.5, y: 4.8), control: CGPoint(x: -4.5, y: 2.2))
            ctx.strokePath()
            ctx.setFillColor(coatColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: -2.4, y: 0.2, width: 4.4, height: 4.6))
            ctx.fillEllipse(in: CGRect(x: -1.4, y: 4.0, width: 3.2, height: 3.0))
            // 両耳
            let ears = CGMutablePath()
            ears.move(to: CGPoint(x: -1.1, y: 6.4))
            ears.addLine(to: CGPoint(x: -0.6, y: 8.1))
            ears.addLine(to: CGPoint(x: 0.1, y: 6.6))
            ears.move(to: CGPoint(x: 0.4, y: 6.6))
            ears.addLine(to: CGPoint(x: 1.2, y: 8.1))
            ears.addLine(to: CGPoint(x: 1.6, y: 6.4))
            ctx.addPath(ears)
            ctx.fillPath()
        } else {
            // しなやかに歩く野良猫
            let step = sin(cat.walkPhase) * 1.4
            let tailSway = sin(cat.tailPhase) * 1.2
            // しっぽ
            ctx.setStrokeColor(coatColor.cgColor)
            ctx.setLineWidth(1.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -3.2, y: 2.8))
            ctx.addQuadCurve(to: CGPoint(x: -5.2, y: 6.0 + tailSway * 0.4), control: CGPoint(x: -5.4, y: 4.2))
            ctx.strokePath()
            // 足
            ctx.setLineWidth(1.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -2.2, y: 2.2))
            ctx.addLine(to: CGPoint(x: -2.2 - step, y: 0))
            ctx.move(to: CGPoint(x: 2.0, y: 2.2))
            ctx.addLine(to: CGPoint(x: 2.0 + step, y: 0))
            ctx.strokePath()
            // 胴体＋頭＋耳
            ctx.setFillColor(coatColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: -3.5, y: 1.6, width: 6.6, height: 2.8))
            ctx.fillEllipse(in: CGRect(x: 2.0, y: 3.0, width: 2.9, height: 2.7))
            let ear = CGMutablePath()
            ear.move(to: CGPoint(x: 2.5, y: 5.2))
            ear.addLine(to: CGPoint(x: 3.2, y: 6.8))
            ear.addLine(to: CGPoint(x: 4.0, y: 5.2))
            ear.closeSubpath()
            ctx.addPath(ear)
            ctx.fillPath()
        }

        ctx.restoreGState()
    }

    /// 歩道のハト（つつき歩き＆パタパタ飛び立ち）
    private func drawPigeon(_ pg: TownPigeon, in ctx: CGContext, alpha: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: pg.x, y: pg.y)
        ctx.scaleBy(x: pg.direction, y: 1.0)
        ctx.setLineCap(.round)

        let bodyCol = NSColor(calibratedRed: 0.56, green: 0.60, blue: 0.66, alpha: alpha * 0.92).cgColor
        let wingCol = NSColor(calibratedRed: 0.34, green: 0.38, blue: 0.44, alpha: alpha * 0.94).cgColor

        if pg.isFlying {
            let flap = sin(pg.wingPhase) * 2.8
            ctx.setFillColor(bodyCol)
            ctx.fillEllipse(in: CGRect(x: -2.2, y: 0.4, width: 4.4, height: 2.2))
            ctx.setStrokeColor(wingCol)
            ctx.setLineWidth(1.2)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -0.4, y: 1.8))
            ctx.addLine(to: CGPoint(x: -2.8, y: 2.6 + flap))
            ctx.move(to: CGPoint(x: 0.4, y: 1.8))
            ctx.addLine(to: CGPoint(x: 2.8, y: 2.6 + flap))
            ctx.strokePath()
        } else {
            let peck = max(0, sin(pg.peckPhase) - 0.65) * 3.2
            ctx.setFillColor(bodyCol)
            ctx.fillEllipse(in: CGRect(x: -2.0, y: 0.8, width: 3.8, height: 2.3))
            ctx.fillEllipse(in: CGRect(x: 1.0 + peck * 0.4, y: 2.4 - peck * 0.8, width: 1.8, height: 1.8))
            ctx.setStrokeColor(wingCol)
            ctx.setLineWidth(0.75)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -1.6, y: 1.4))
            ctx.addLine(to: CGPoint(x: -3.2, y: 0.6))
            ctx.strokePath()
        }

        ctx.restoreGState()
    }

    /// 遠くの高空をゆっくり横切る飛行機（赤・白の航空灯がチカチカ点滅）
    private func drawAirplane(_ plane: TownAirplane, in ctx: CGContext, alpha: CGFloat, lighting: TownLighting) {
        ctx.saveGState()
        let x = plane.x
        let y = plane.y
        let dir: CGFloat = plane.vx >= 0 ? 1 : -1

        // 昼は淡い小さな機体シルエット＋細い飛行機雲、夜は赤・白の点滅航空灯
        let isDark = lighting.lampGlowAlpha > 0.35
        if !isDark {
            ctx.setStrokeColor(NSColor(calibratedWhite: 0.96, alpha: alpha * 0.22).cgColor)
            ctx.setLineWidth(0.9)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x - dir * 3.0, y: y))
            ctx.addLine(to: CGPoint(x: x - dir * 28.0, y: y - plane.vy * 1.2))
            ctx.strokePath()
            ctx.setFillColor(NSColor(calibratedWhite: 0.42, alpha: alpha * 0.65).cgColor)
            ctx.fill(CGRect(x: x - 2.4, y: y - 0.5, width: 4.8, height: 1.0))
        } else {
            // 連続点灯の小さな赤灯＋交互点滅の白いストロボ灯
            let strobe = sin(plane.blinkPhase) > 0.72
            let redOn = sin(plane.blinkPhase * 0.5) > -0.2
            if redOn {
                ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.22, blue: 0.20, alpha: alpha * 0.92).cgColor)
                ctx.fillEllipse(in: CGRect(x: x - 1.1, y: y - 1.1, width: 2.2, height: 2.2))
            }
            if strobe {
                let wx = x + dir * 2.2
                if let g = CGGradient(
                    colorsSpace: MiniTownEngine.sharedRGB,
                    colors: [
                        NSColor(calibratedWhite: 1.0, alpha: 0.65 * alpha).cgColor,
                        NSColor(calibratedWhite: 1.0, alpha: 0).cgColor
                    ] as CFArray,
                    locations: [0, 1]
                ) {
                    ctx.drawRadialGradient(g, startCenter: CGPoint(x: wx, y: y), startRadius: 0.3, endCenter: CGPoint(x: wx, y: y), endRadius: 6.5, options: [])
                }
                ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: alpha * 0.98).cgColor)
                ctx.fillEllipse(in: CGRect(x: wx - 1.0, y: y - 1.0, width: 2.0, height: 2.0))
            }
        }
        ctx.restoreGState()
    }

    /// 雨上がりの空の向こうにうっすら浮かぶ淡い虹
    private func drawPostRainRainbow(viewportOffsetX: CGFloat, viewportWidth: CGFloat, in ctx: CGContext, alpha: CGFloat) {
        ctx.saveGState()
        let center = CGPoint(x: viewportOffsetX + viewportWidth * 0.56, y: 12)
        let baseR = min(viewportWidth * 0.36, 260.0)
        let hues: [CGFloat] = [0.02, 0.11, 0.24, 0.54, 0.74]
        ctx.setLineCap(.butt)
        for (idx, h) in hues.enumerated() {
            let r = baseR - CGFloat(idx) * 3.8
            ctx.setStrokeColor(NSColor(calibratedHue: h, saturation: 0.62, brightness: 0.96, alpha: alpha).cgColor)
            ctx.setLineWidth(4.2)
            ctx.beginPath()
            ctx.addArc(center: center, radius: r, startAngle: 0.08, endAngle: .pi - 0.08, clockwise: false)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }
}
