import SwiftUI

struct ControlPanelView: View {
    @ObservedObject var state: WeatherState
    let onRefreshLiveWeather: () -> Void
    let onQuit: () -> Void

    private var effectiveLiteNow: Bool {
        state.lightModeEnabled || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private let weatherColumns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)
    private let toggleColumns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: state.weather.symbolName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                Text("ScreenWeather")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if state.liveWeatherSyncEnabled && !state.liveWeatherStatus.isEmpty {
                    Text(state.liveWeatherStatus)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Button {
                        onRefreshLiveWeather()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("現在の天気を再取得")
                }
                Button {
                    state.toggleAppEnabled()
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(state.isAppEnabled ? Color.primary : Color.secondary)
                        .padding(5)
                        .background(
                            Circle()
                                .fill(state.isAppEnabled ? Color.primary.opacity(0.16) : Color.primary.opacity(0.04))
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(state.isAppEnabled ? Color.primary.opacity(0.45) : Color.primary.opacity(0.10), lineWidth: 0.9)
                        )
                }
                .buttonStyle(.plain)
                .help(state.isAppEnabled ? "アプリを一時停止（⌘⇧W）" : "アプリを再開（⌘⇧W）")
            }

            // Main controls (dimmed & disabled when app master power is off)
            VStack(alignment: .leading, spacing: 12) {

            // 3x3 Monochrome Weather Grid
            LazyVGrid(columns: weatherColumns, spacing: 6) {
                ForEach(WeatherType.allCases) { type in
                    let isSelected = state.weather == type
                    Button {
                        state.applyPreset(type)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: type.symbolName)
                                .font(.system(size: 15, weight: isSelected ? .semibold : .regular))
                                .frame(height: 18)
                            Text(type.rawValue)
                                .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(isSelected ? Color.primary.opacity(0.16) : Color.primary.opacity(0.04))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(isSelected ? Color.primary.opacity(0.55) : Color.primary.opacity(0.08), lineWidth: isSelected ? 1.2 : 0.6)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // Minimal icon-led sliders (no text labels needed)
            VStack(spacing: 7) {
                compactSlider(
                    symbol: "dial.medium",
                    help: "強さ",
                    valueText: "\(Int(state.intensity * 100))%",
                    value: $state.intensity,
                    range: 0.1...1.0
                )
                .disabled(state.weather == .off)
                .opacity(state.weather == .off ? 0.35 : 1.0)

                compactSlider(
                    symbol: "wind",
                    help: "風向き",
                    valueText: windShortLabel,
                    value: $state.wind,
                    range: -1.0...1.0
                )

                compactSlider(
                    symbol: "circle.lefthalf.filled",
                    help: "透明度",
                    valueText: "\(Int(state.opacity * 100))%",
                    value: $state.opacity,
                    range: 0.2...1.0
                )
            }
            .tint(.primary)

            // Monochrome Town Theme & Time-of-Day bars (when town is enabled)
            if state.townEnabled {
                HStack(spacing: 6) {
                    ForEach(TownTheme.allCases) { theme in
                        let selected = state.townTheme == theme
                        Button {
                            state.townTheme = theme
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: theme.symbolName)
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                Text(theme.rawValue)
                                    .font(.system(size: 10, weight: selected ? .semibold : .regular))
                            }
                            .foregroundStyle(selected ? Color.primary : Color.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(selected ? Color.primary.opacity(0.16) : Color.primary.opacity(0.03))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(selected ? Color.primary.opacity(0.48) : Color.primary.opacity(0.08), lineWidth: selected ? 1.0 : 0.6)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 4) {
                    ForEach(TownTimeMode.allCases) { mode in
                        let selected = state.townTimeMode == mode
                        Button {
                            state.townTimeMode = mode
                        } label: {
                            VStack(spacing: 2) {
                                Image(systemName: timeSymbol(for: mode))
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                Text(mode.rawValue)
                                    .font(.system(size: 8.5, weight: selected ? .semibold : .regular))
                            }
                            .foregroundStyle(selected ? Color.primary : Color.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(selected ? Color.primary.opacity(0.16) : Color.primary.opacity(0.03))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(selected ? Color.primary.opacity(0.48) : Color.clear, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .help(timeHelp(for: mode))
                    }
                }
            }

            Divider()
                .opacity(0.5)

            // 4x2 Monochrome Pictogram Toggle Tiles (visual-first, zero text clutter)
            LazyVGrid(columns: toggleColumns, spacing: 6) {
                pictogramTile(
                    symbol: "building.2",
                    caption: "街",
                    help: "画面下部の街と人々を表示",
                    isOn: $state.townEnabled
                )

                pictogramTile(
                    symbol: "sun.horizon",
                    caption: "太陽・月",
                    help: "太陽と月を表示",
                    isOn: $state.townCelestialEnabled,
                    disabled: !state.townEnabled
                )

                pictogramTile(
                    symbol: "umbrella",
                    caption: "傘",
                    help: "マウスに傘をさす・カーソル反応",
                    isOn: Binding(
                        get: { state.umbrellaEnabled || state.mouseInteractionEnabled },
                        set: {
                            state.umbrellaEnabled = $0
                            state.mouseInteractionEnabled = $0
                        }
                    )
                )

                pictogramTile(
                    symbol: "macwindow",
                    caption: "窓反応",
                    help: "他アプリのウィンドウ上端に雨や雪が当たる・積もる",
                    isOn: $state.windowInteractionEnabled
                )

                pictogramTile(
                    symbol: "drop",
                    caption: "水滴",
                    help: effectiveLiteNow ? "軽量モード中はオフ" : "雨天時に画面手前のガラスに水滴がつく",
                    isOn: $state.glassDropsEnabled,
                    disabled: effectiveLiteNow
                )

                pictogramTile(
                    symbol: "rectangle.inset.filled",
                    caption: "全画面隠",
                    help: "フルスクリーンアプリが前面のときは自動で隠す",
                    isOn: $state.hideInFullscreen
                )

                pictogramTile(
                    symbol: "location",
                    caption: "実天気",
                    help: "現在地の実際の天気と自動連動",
                    isOn: $state.liveWeatherSyncEnabled
                )

                pictogramTile(
                    symbol: "bolt.slash",
                    caption: "軽量",
                    help: "軽量モード（30fps・粒子半減。低電力モード時は自動有効）",
                    isOn: $state.lightModeEnabled
                )
            }
            }
            .disabled(!state.isAppEnabled)
            .opacity(state.isAppEnabled ? 1.0 : 0.35)

            // Contextual one-shot action + footer icons
            HStack(spacing: 6) {
                if state.weather == .thunderstorm || state.weather == .rain {
                    actionChip(symbol: "bolt.fill", title: "雷", help: "今すぐ雷を落とす") {
                        state.lightningTrigger.send()
                    }
                }
                if state.weather == .meteor {
                    actionChip(symbol: "sparkles", title: "流れ星", help: "今すぐ流れ星を流す") {
                        state.meteorTrigger.send()
                    }
                }
                if state.weather.isSnowy {
                    actionChip(symbol: "sun.max", title: "溶かす", help: "積もった雪を溶かす") {
                        state.clearSnowTrigger.send()
                    }
                }

                Spacer()

                // Launch at login compact monochrome icon toggle
                Button {
                    state.setLaunchAtLogin(!state.launchAtLogin)
                } label: {
                    Image(systemName: state.launchAtLogin ? "checkmark.circle.fill" : "circle.dashed")
                        .font(.system(size: 11))
                    Text("自動起動")
                        .font(.system(size: 10))
                }
                .buttonStyle(.plain)
                .foregroundStyle(state.launchAtLogin ? Color.primary : Color.secondary)
                .help("Mac ログイン時に自動で起動")

                Text("⌘⇧W")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 2)

                Button {
                    onQuit()
                } label: {
                    Image(systemName: "xmark.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("ScreenWeather を終了")
            }

            if !state.launchAtLoginMessage.isEmpty {
                Text(state.launchAtLoginMessage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(width: 288)
        .tint(.primary)
    }

    // MARK: - Subcomponents

    private func pictogramTile(
        symbol: String,
        caption: String,
        help: String,
        isOn: Binding<Bool>,
        disabled: Bool = false
    ) -> some View {
        let active = isOn.wrappedValue && !disabled
        return Button {
            isOn.wrappedValue.toggle()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: active ? .semibold : .regular))
                    .frame(height: 17)
                Text(caption)
                    .font(.system(size: 9, weight: active ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(active ? Color.primary : Color.secondary.opacity(0.65))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(active ? Color.primary.opacity(0.15) : Color.primary.opacity(0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(active ? Color.primary.opacity(0.50) : Color.primary.opacity(0.08), lineWidth: active ? 1.1 : 0.6)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1.0)
        .help(help)
    }

    private func actionChip(symbol: String, title: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(Color.primary.opacity(0.10))
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.25), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func compactSlider(
        symbol: String,
        help: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 16)
                .help(help)
            Slider(value: value, in: range)
                .controlSize(.small)
            Text(valueText)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 38, alignment: .trailing)
        }
    }

    private var windShortLabel: String {
        if abs(state.wind) < 0.06 { return "0%" }
        let pct = Int(abs(state.wind) * 100)
        return state.wind > 0 ? "→\(pct)" : "←\(pct)"
    }

    private func timeSymbol(for mode: TownTimeMode) -> String {
        switch mode {
        case .world: return "clock.arrow.circlepath"
        case .real: return "clock"
        case .morning: return "sunrise"
        case .day: return "sun.max"
        case .evening: return "sunset"
        case .night: return "moon"
        case .lateNight: return "moon.zzz"
        }
    }

    private func timeHelp(for mode: TownTimeMode) -> String {
        switch mode {
        case .world: return "独自時間（約10分で1日）"
        case .real: return "現在の実時刻と連動"
        case .morning: return "朝（通勤・通学ラッシュ）"
        case .day: return "昼"
        case .evening: return "夕方（帰宅ラッシュ）"
        case .night: return "夜"
        case .lateNight: return "深夜（カフェ・本屋閉店、終電）"
        }
    }
}
