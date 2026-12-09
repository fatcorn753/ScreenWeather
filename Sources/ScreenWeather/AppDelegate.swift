import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let state = WeatherState()
    private let liveWeatherService = LiveWeatherService()
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var overlayWindows: [WeatherOverlayWindow] = []
    private let sharedTown = MiniTownEngine()
    private var spaceMarkers: [NSWindow] = []
    private var currentSpaceIndex: Int = 0
    private var spaceSlotCount: Int = 3
    private var totalDisplayWidth: CGFloat = 1440
    private var maxDisplayHeight: CGFloat = 900
    private var cancellables = Set<AnyCancellable>()
    private var hotKey: GlobalHotKey?
    private var liveWeatherTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusBar()
        setupOverlays()
        setupObservers()
        setupHotKey()

        if state.liveWeatherSyncEnabled {
            startLiveWeatherSync()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        liveWeatherTimer?.invalidate()
        tearDownOverlays()
    }

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusIcon(for: state.weather)

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
        }

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(
            rootView: ControlPanelView(
                state: state,
                onRefreshLiveWeather: { [weak self] in
                    self?.fetchLiveWeatherNow()
                },
                onQuit: {
                    NSApp.terminate(nil)
                }
            )
        )
    }

    private func setupHotKey() {
        // Cmd + Shift + W toggles the entire app overlay On / Off from anywhere
        hotKey = GlobalHotKey { [weak self] in
            self?.state.toggleAppEnabled()
        }
    }

    private func setupObservers() {
        state.$isAppEnabled
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                self?.applyAppEnabled(enabled)
            }
            .store(in: &cancellables)

        state.$weather
            .receive(on: RunLoop.main)
            .sink { [weak self] weather in
                self?.updateStatusIcon(for: weather)
            }
            .store(in: &cancellables)

        state.$liveWeatherSyncEnabled
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                guard let self else { return }
                if enabled {
                    self.startLiveWeatherSync()
                } else {
                    self.stopLiveWeatherSync()
                }
            }
            .store(in: &cancellables)

        state.lightningTrigger
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                guard let self else { return }
                self.activeScreenOverlay()?.canvasView.triggerLightning()
            }
            .store(in: &cancellables)

        state.meteorTrigger
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                guard let self else { return }
                self.activeScreenOverlay()?.canvasView.triggerMeteor()
            }
            .store(in: &cancellables)

        state.clearSnowTrigger
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                self?.overlayWindows.forEach { $0.canvasView.clearSnow() }
            }
            .store(in: &cancellables)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(
            self,
            selector: #selector(activeSpaceDidChange),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
        wsCenter.addObserver(
            self,
            selector: #selector(reassertOverlayFront),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
    }

    @objc private func activeSpaceDidChange() {
        updateCurrentSpaceIndex()
        applyTownOffsets()
        reassertOverlayFront()
    }

    @objc private func reassertOverlayFront() {
        guard state.isAppEnabled else { return }
        for window in overlayWindows {
            window.orderFrontRegardless()
        }
    }

    /// 公開 AppKit API (`isOnActiveSpace`) のみで現在の仮想デスクトップ番号 (0, 1, 2...) を特定する
    private func updateCurrentSpaceIndex() {
        if let existingIdx = spaceMarkers.firstIndex(where: { $0.isOnActiveSpace }) {
            currentSpaceIndex = existingIdx
            return
        }
        // まだ訪れたことのない新しい Space なら、1x1 の完全透明マーカーを置いて番号を割り当てる（最大6スペース）
        guard spaceMarkers.count < 6, let screen = NSScreen.main ?? NSScreen.screens.first else {
            currentSpaceIndex = 0
            return
        }
        let marker = NSWindow(
            contentRect: CGRect(x: screen.frame.minX, y: screen.frame.minY, width: 1, height: 1),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        marker.isOpaque = false
        marker.backgroundColor = .clear
        marker.alphaValue = 0.0
        marker.hasShadow = false
        marker.ignoresMouseEvents = true
        marker.isReleasedWhenClosed = false
        marker.level = .normal
        // .canJoinAllSpaces を付けないことで、この Space 専用のしおりになる
        marker.collectionBehavior = [.stationary, .ignoresCycle]
        marker.orderBack(nil)

        let newIdx = spaceMarkers.count
        spaceMarkers.append(marker)
        currentSpaceIndex = newIdx

        if newIdx + 1 > spaceSlotCount {
            spaceSlotCount = newIdx + 1
            sharedTown.resize(to: CGSize(width: totalDisplayWidth * CGFloat(spaceSlotCount), height: maxDisplayHeight))
        }
    }

    private func applyTownOffsets() {
        let spaceBaseX = CGFloat(currentSpaceIndex) * totalDisplayWidth
        var displayOffsetX: CGFloat = 0
        for window in overlayWindows {
            window.canvasView.engine.townOffsetX = spaceBaseX + displayOffsetX
            displayOffsetX += window.targetScreen.frame.width
        }
    }

    private func activeScreenOverlay() -> WeatherOverlayWindow? {
        let mouse = NSEvent.mouseLocation
        return overlayWindows.first(where: { $0.targetScreen.frame.contains(mouse) }) ?? overlayWindows.first
    }

    private func startLiveWeatherSync() {
        liveWeatherTimer?.invalidate()
        fetchLiveWeatherNow()
        let timer = Timer(timeInterval: 900, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.fetchLiveWeatherNow()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        liveWeatherTimer = timer
    }

    private func stopLiveWeatherSync() {
        liveWeatherTimer?.invalidate()
        liveWeatherTimer = nil
        state.liveWeatherStatus = ""
    }

    private func fetchLiveWeatherNow() {
        state.liveWeatherStatus = "取得中..."
        Task {
            do {
                let report = try await liveWeatherService.fetchCurrentWeather()
                guard state.liveWeatherSyncEnabled else { return }
                state.weather = report.weatherType
                state.intensity = report.intensity
                state.wind = report.windNormalized
                state.liveWeatherStatus = "\(report.city): \(report.description) \(Int(report.temperatureC.rounded()))℃"
            } catch {
                guard state.liveWeatherSyncEnabled else { return }
                state.liveWeatherStatus = "取得失敗（オフライン）"
            }
        }
    }

    private func updateStatusIcon(for weather: WeatherType) {
        guard let button = statusItem.button else { return }
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        let symbol = state.isAppEnabled ? weather.symbolName : "power"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "ScreenWeather")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image
        button.appearsDisabled = !state.isAppEnabled
        button.title = ""
        button.imagePosition = .imageOnly
    }

    private func applyAppEnabled(_ enabled: Bool) {
        updateStatusIcon(for: state.weather)
        for window in overlayWindows {
            if enabled {
                window.canvasView.startLoopIfNeeded()
                window.orderFrontRegardless()
            } else {
                window.canvasView.stopLoop()
                window.orderOut(nil)
            }
        }
    }

    private func setupOverlays() {
        // Sort displays left-to-right so one continuous town spans across all monitors
        let screens = NSScreen.screens.sorted { $0.frame.minX < $1.frame.minX }
        guard !screens.isEmpty else { return }

        // Tear down any disconnected screens
        for window in overlayWindows where !screens.contains(where: { $0.frame == window.targetScreen.frame }) {
            window.canvasView.stopLoop()
            window.orderOut(nil)
            window.close()
        }
        overlayWindows.removeAll { w in !screens.contains(where: { $0.frame == w.targetScreen.frame }) }

        // Resize the single shared town to span all displays x virtual desktop Spaces
        totalDisplayWidth = screens.reduce(CGFloat(0)) { $0 + $1.frame.width }
        maxDisplayHeight = screens.map { $0.frame.height }.max() ?? 900
        if spaceMarkers.isEmpty {
            updateCurrentSpaceIndex()
        }
        sharedTown.resize(to: CGSize(width: totalDisplayWidth * CGFloat(spaceSlotCount), height: maxDisplayHeight))

        var orderedWindows: [WeatherOverlayWindow] = []
        let spaceBaseX = CGFloat(currentSpaceIndex) * totalDisplayWidth
        var offsetX: CGFloat = 0

        for (idx, screen) in screens.enumerated() {
            let isOwner = (idx == 0)
            let worldOffsetX = spaceBaseX + offsetX
            let window: WeatherOverlayWindow
            if let existing = overlayWindows.first(where: { $0.targetScreen.frame == screen.frame }) {
                window = existing
                window.canvasView.engine.town = sharedTown
                window.canvasView.engine.managesOwnTownSize = false
                window.canvasView.engine.isTownOwner = isOwner
                window.canvasView.engine.townOffsetX = worldOffsetX
            } else {
                window = WeatherOverlayWindow(
                    screen: screen,
                    state: state,
                    sharedTown: sharedTown,
                    isTownOwner: isOwner,
                    townOffsetX: worldOffsetX
                )
            }

            if state.isAppEnabled {
                window.canvasView.startLoopIfNeeded()
                window.orderFrontRegardless()
            } else {
                window.canvasView.stopLoop()
                window.orderOut(nil)
            }

            orderedWindows.append(window)
            offsetX += screen.frame.width
        }

        overlayWindows = orderedWindows

        // Wire multi-display umbrella & snow providers to the owner engine
        if let ownerEngine = overlayWindows.first?.canvasView.engine {
            ownerEngine.globalUmbrellaProvider = { [weak self] in
                guard let self else { return UmbrellaState() }
                for win in self.overlayWindows {
                    let u = win.canvasView.engine.umbrella
                    if u.isActive {
                        var worldU = u
                        worldU.position.x += win.canvasView.engine.townOffsetX
                        return worldU
                    }
                }
                return UmbrellaState()
            }
            ownerEngine.globalMouseProvider = { [weak self] in
                guard let self else { return nil }
                for win in self.overlayWindows {
                    if let m = win.canvasView.engine.currentMousePos {
                        return CGPoint(x: m.x + win.canvasView.engine.townOffsetX, y: m.y)
                    }
                }
                return nil
            }
            ownerEngine.globalGroundSnowProvider = { [weak self] worldX in
                guard let self else { return 0 }
                for win in self.overlayWindows {
                    let ox = win.canvasView.engine.townOffsetX
                    let w = win.targetScreen.frame.width
                    if worldX >= ox && worldX <= ox + w {
                        return win.canvasView.engine.groundSnowHeight(at: worldX - ox)
                    }
                }
                return 0
            }
            ownerEngine.globalScoopSnowHandler = { [weak self] worldX, dir in
                guard let self else { return }
                for win in self.overlayWindows {
                    let ox = win.canvasView.engine.townOffsetX
                    let w = win.targetScreen.frame.width
                    if worldX >= ox && worldX <= ox + w {
                        win.canvasView.engine.scoopAndThrowSnow(at: worldX - ox, direction: dir)
                        return
                    }
                }
            }
        }
    }

    private func tearDownOverlays() {
        for window in overlayWindows {
            window.canvasView.stopLoop()
            window.orderOut(nil)
            window.close()
        }
        overlayWindows.removeAll()
    }

    @objc private func screenParametersDidChange() {
        setupOverlays()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            state.refreshLaunchAtLoginStatus()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
