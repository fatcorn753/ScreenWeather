import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let state = WeatherState()
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var overlayWindows: [WeatherOverlayWindow] = []
    private var cancellables = Set<AnyCancellable>()
    private var eventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusBar()
        setupOverlays()
        setupObservers()
    }

    func applicationWillTerminate(_ notification: Notification) {
        tearDownOverlays()
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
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
            rootView: ControlPanelView(state: state) {
                NSApp.terminate(nil)
            }
        )
    }

    private func setupObservers() {
        state.$weather
            .receive(on: RunLoop.main)
            .sink { [weak self] weather in
                self?.updateStatusIcon(for: weather)
            }
            .store(in: &cancellables)

        state.lightningTrigger
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                guard let self else { return }
                // Trigger lightning on the screen containing the mouse, or the first screen
                let mouse = NSEvent.mouseLocation
                if let target = self.overlayWindows.first(where: { $0.targetScreen.frame.contains(mouse) }) {
                    target.canvasView.triggerLightning()
                } else {
                    self.overlayWindows.first?.canvasView.triggerLightning()
                }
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

    private func updateStatusIcon(for weather: WeatherType) {
        guard let button = statusItem.button else { return }
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        let image = NSImage(systemSymbolName: weather.symbolName, accessibilityDescription: "ScreenWeather")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image
    }

    private func setupOverlays() {
        tearDownOverlays()
        for screen in NSScreen.screens {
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
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
