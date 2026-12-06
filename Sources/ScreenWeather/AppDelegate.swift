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
    private var focusTimer: Timer?
    private var townGrowthTimer: Timer?
    private var focusWeatherBeforeBreak: WeatherType = .rain

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusBar()
        setupOverlays()
        setupObservers()
        setupHotKey()
        startTownGrowthTimer()

        if state.liveWeatherSyncEnabled {
            startLiveWeatherSync()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        liveWeatherTimer?.invalidate()
        focusTimer?.invalidate()
        townGrowthTimer?.invalidate()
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
                onToggleFocusTimer: { [weak self] in
                    self?.toggleFocusTimer()
                },
                onSkipFocusPhase: { [weak self] in
                    self?.advanceFocusPhase()
                },
                onResetFocusTimer: { [weak self] in
                    self?.resetFocusTimer()
                },
                onQuit: {
                    NSApp.terminate(nil)
                }
            )
        )
    }

    private func setupHotKey() {
        // Cmd + Shift + W toggles weather On / Off from anywhere
        hotKey = GlobalHotKey { [weak self] in
            self?.state.toggleOnOff()
        }
    }

    private func setupObservers() {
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

        state.rainbowTrigger
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                self?.overlayWindows.forEach { $0.canvasView.triggerRainbow() }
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
                // 集中タイマーの休憩中は、虹と晴れの状態を上書きしない
                if state.focusPhase != .breakTime {
                    state.weather = report.weatherType
                    state.intensity = report.intensity
                    state.wind = report.windNormalized
                }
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
        let image = NSImage(systemSymbolName: weather.symbolName, accessibilityDescription: "ScreenWeather")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image
        if state.focusPhase != .idle {
            button.title = " \(state.focusTimeFormatted)"
            button.imagePosition = .imageLeading
        } else {
            button.title = ""
            button.imagePosition = .imageOnly
        }
    }

    // MARK: - Pomodoro / Focus Timer

    private func toggleFocusTimer() {
        if state.focusRunning {
            state.focusRunning = false
            focusTimer?.invalidate()
            focusTimer = nil
        } else {
            if state.focusPhase == .idle {
                enterFocusPhase()
            }
            state.focusRunning = true
            startFocusTick()
        }
        updateStatusIcon(for: state.weather)
    }

    private func resetFocusTimer() {
        focusTimer?.invalidate()
        focusTimer = nil
        state.focusRunning = false
        // 休憩中にリセットしたら、止めていた天候を戻す
        if state.focusPhase == .breakTime && state.weather == .off {
            state.weather = focusWeatherBeforeBreak
        }
        state.focusPhase = .idle
        state.focusRemainingSeconds = 25 * 60
        updateStatusIcon(for: state.weather)
    }

    private func enterFocusPhase() {
        state.focusPhase = .focus
        state.focusRemainingSeconds = 25 * 60
        if state.weather == .off {
            state.weather = focusWeatherBeforeBreak
            state.intensity = 0.5
        } else {
            focusWeatherBeforeBreak = state.weather
        }
    }

    private func advanceFocusPhase() {
        if state.focusPhase == .focus || state.focusPhase == .idle {
            // Switch to break: clear the rain, show a rainbow, and gently grow the town!
            if state.focusPhase == .focus {
                state.addTownGrowth(0.08)
            }
            if state.weather != .off {
                focusWeatherBeforeBreak = state.weather
            }
            state.focusPhase = .breakTime
            state.focusRemainingSeconds = 5 * 60
            state.weather = .off
            state.rainbowTrigger.send()
        } else {
            enterFocusPhase()
        }
        updateStatusIcon(for: state.weather)
    }

    private func startTownGrowthTimer() {
        townGrowthTimer?.invalidate()
        // Every 10 minutes of active use, gently nudge the town forward
        let timer = Timer(timeInterval: 600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.state.addTownGrowth(0.015)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        townGrowthTimer = timer
    }

    private func startFocusTick() {
        focusTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.state.focusRunning else { return }
                if self.state.focusRemainingSeconds > 1 {
                    self.state.focusRemainingSeconds -= 1
                } else {
                    self.advanceFocusPhase()
                }
                self.updateStatusIcon(for: self.state.weather)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        focusTimer = timer
    }

    private func setupOverlays() {
        // 画面構成が変わっていない画面のオーバーレイは作り直さない(街の人・積雪を保つ)
        let screens = NSScreen.screens
        for window in overlayWindows where !screens.contains(where: { $0.frame == window.targetScreen.frame }) {
            window.canvasView.stopLoop()
            window.orderOut(nil)
            window.close()
        }
        overlayWindows.removeAll { w in !screens.contains(where: { $0.frame == w.targetScreen.frame }) }
        for screen in screens where !overlayWindows.contains(where: { $0.targetScreen.frame == screen.frame }) {
            let window = WeatherOverlayWindow(screen: screen, state: state)
            window.orderFrontRegardless()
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
