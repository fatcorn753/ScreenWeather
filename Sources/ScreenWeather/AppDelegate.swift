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
            selector: #selector(reassertOverlayFront),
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

    @objc private func reassertOverlayFront() {
        guard state.isAppEnabled else { return }
        for window in overlayWindows {
            window.orderFrontRegardless()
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
        let screens = NSScreen.screens
        for window in overlayWindows where !screens.contains(where: { $0.frame == window.targetScreen.frame }) {
            window.canvasView.stopLoop()
            window.orderOut(nil)
            window.close()
        }
        overlayWindows.removeAll { w in !screens.contains(where: { $0.frame == w.targetScreen.frame }) }
        for screen in screens where !overlayWindows.contains(where: { $0.targetScreen.frame == screen.frame }) {
            let window = WeatherOverlayWindow(screen: screen, state: state)
            if state.isAppEnabled {
                window.orderFrontRegardless()
            } else {
                window.canvasView.stopLoop()
                window.orderOut(nil)
            }
            overlayWindows.append(window)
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
