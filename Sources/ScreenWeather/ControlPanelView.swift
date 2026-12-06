import SwiftUI

struct ControlPanelView: View {
    @ObservedObject var state: WeatherState
    let onRefreshLiveWeather: () -> Void
    let onToggleFocusTimer: () -> Void
    let onSkipFocusPhase: () -> Void
    let onResetFocusTimer: () -> Void
    let onQuit: () -> Void

    @AppStorage("sw.ui.showTownDetail") private var showTownDetail = false
    @AppStorage("sw.ui.showBehavior") private var showBehavior = false
    @AppStorage("sw.ui.showPerformance") private var showPerformance = false

    private var effectiveLiteNow: Bool {
        state.lightModeEnabled || (state.autoLiteOnLowPower && ProcessInfo.processInfo.isLowPowerModeEnabled)
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                Label("ScreenWeather", systemImage: state.weather.symbolName)
                    .font(.headline)
                Spacer()
                Text(state.weather.rawValue)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: Capsule())
                Button {
                    state.toggleOnOff()
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(state.weather == .off ? Color.secondary : Color.accentColor)
                }
                .buttonStyle(.plain)
                .help(state.weather == .off ? "天候をオンにする（⌘⇧W）" : "天候をオフにする（⌘⇧W）")
            }

            // 3x3 Weather selector grid
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(WeatherType.allCases) { type in
                    Button {
                        state.applyPreset(type)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: type.symbolName)
                                .font(.system(size: 12, weight: .medium))
                                .frame(width: 15)
                            Text(type.rawValue)
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .padding(.horizontal, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(state.weather == type ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(state.weather == type ? Color.accentColor : Color.clear, lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // Live weather sync row
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Toggle("現在地の実際の天気と連動", isOn: $state.liveWeatherSyncEnabled)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    if state.liveWeatherSyncEnabled {
                        Spacer()
                        Button {
                            onRefreshLiveWeather()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                        .help("今すぐ更新")
                    }
                }
                if state.liveWeatherSyncEnabled && !state.liveWeatherStatus.isEmpty {
                    Text(state.liveWeatherStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 2)
                }
            }

            Divider()

            // Sliders（風向きは街の煙・洗濯物、透明度は街にも効くので天候オフでも使える）
            VStack(spacing: 8) {
                sliderRow(
                    title: "強さ",
                    icon: "gauge.with.dots.needle.67percent",
                    valueText: "\(Int(state.intensity * 100))%",
                    value: $state.intensity,
                    range: 0.1...1.0
                )
                .disabled(state.weather == .off)
                .opacity(state.weather == .off ? 0.45 : 1.0)

                sliderRow(
                    title: "風向き",
                    icon: "wind",
                    valueText: windLabel,
                    value: $state.wind,
                    range: -1.0...1.0
                )

                sliderRow(
                    title: "透明度",
                    icon: "circle.lefthalf.filled",
                    valueText: "\(Int(state.opacity * 100))%",
                    value: $state.opacity,
                    range: 0.2...1.0
                )
            }

            Divider()

            // 街
            VStack(alignment: .leading, spacing: 7) {
                switchRow("画面下部の街と人々", isOn: $state.townEnabled)

                if state.townEnabled {
                    Picker("時間帯", selection: $state.townTimeMode) {
                        ForEach(TownTimeMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)

                    DisclosureGroup(isExpanded: $showTownDetail) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("街のにぎわい")
                                    .font(.caption)
                                Spacer()
                                Text(state.townStageLabel)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Picker("街のにぎわい", selection: $state.townGrowthMode) {
                                ForEach(TownGrowthMode.allCases) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .controlSize(.small)

                            if state.townGrowthMode == .auto {
                                Text("集中タイマーや利用時間でゆっくり育ちます（\(Int(state.townGrowthProgress * 100))%）")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }

                            switchRow("立ち話・電停での乗り降り", isOn: $state.townChatEnabled)
                            switchRow("犬の散歩", isOn: $state.townDogsEnabled)
                            switchRow("屋根の上の猫", isOn: $state.townCatsEnabled)
                            switchRow("季節の行動（お花見・落ち葉掃き）", isOn: $state.townSeasonalEnabled)
                        }
                        .padding(.top, 4)
                    } label: {
                        Text("街の暮らし")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Divider()

            // 動作
            DisclosureGroup(isExpanded: $showBehavior) {
                VStack(alignment: .leading, spacing: 6) {
                    switchRow("マウスカーソルに反応（傘をさす）", isOn: Binding(
                        get: { state.umbrellaEnabled || state.mouseInteractionEnabled },
                        set: {
                            state.umbrellaEnabled = $0
                            state.mouseInteractionEnabled = $0
                        }
                    ))
                    switchRow("ウィンドウ上端に当たる・積もる", isOn: $state.windowInteractionEnabled)
                    switchRow("雪を積もらせる", isOn: $state.snowAccumulationEnabled)
                    if state.weather.isRainy {
                        switchRow("窓ガラスの水滴", isOn: $state.glassDropsEnabled, disabled: effectiveLiteNow,
                                  note: effectiveLiteNow ? "軽量モード中はオフになります" : nil)
                    }
                }
                .padding(.top, 4)
            } label: {
                Text("動作")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // パフォーマンス
            DisclosureGroup(isExpanded: $showPerformance) {
                VStack(alignment: .leading, spacing: 6) {
                    switchRow("軽量モード", isOn: $state.lightModeEnabled,
                              note: "30fps・雨や雪などの粒子を半分に。人や車は減らしません")
                    switchRow("低電力モードのとき自動で軽量化", isOn: $state.autoLiteOnLowPower)
                }
                .padding(.top, 4)
            } label: {
                Text("パフォーマンス")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // Quick actions
            HStack(spacing: 8) {
                if state.weather == .thunderstorm || state.weather == .rain {
                    Button {
                        state.lightningTrigger.send()
                    } label: {
                        Label("雷を落とす", systemImage: "bolt.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if state.weather == .meteor {
                    Button {
                        state.meteorTrigger.send()
                    } label: {
                        Label("流れ星を流す", systemImage: "sparkles")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if state.weather.isSnowy {
                    Button {
                        state.clearSnowTrigger.send()
                    } label: {
                        Label("雪を溶かす", systemImage: "sun.max.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Divider()

            // Pomodoro / Focus Timer section
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("集中タイマー", systemImage: "timer")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(state.focusPhase.rawValue)
                        .font(.caption2)
                        .foregroundStyle(state.focusPhase == .breakTime ? .green : .secondary)
                    Text(state.focusTimeFormatted)
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                }

                HStack(spacing: 6) {
                    Button {
                        onToggleFocusTimer()
                    } label: {
                        Label(state.focusRunning ? "一時停止" : "開始", systemImage: state.focusRunning ? "pause.fill" : "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    Button {
                        onSkipFocusPhase()
                    } label: {
                        Image(systemName: "forward.end.fill")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("休憩／集中を切り替え（虹が出ます）")

                    Button {
                        onResetFocusTimer()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("リセット")
                }
            }

            Divider()

            // System settings & Footer
            Toggle("ログイン時に自動起動", isOn: Binding(
                get: { state.launchAtLogin },
                set: { state.setLaunchAtLogin($0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)

            if !state.launchAtLoginMessage.isEmpty {
                Text(state.launchAtLoginMessage)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Text("⌘⇧W でオン/オフ切替")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("終了") {
                    onQuit()
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 320)
    }

    private var windLabel: String {
        if abs(state.wind) < 0.06 {
            return "無風"
        } else if state.wind > 0 {
            return "右 \(Int(state.wind * 100))%"
        } else {
            return "左 \(Int(abs(state.wind) * 100))%"
        }
    }

    private func sliderRow(
        title: String,
        icon: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        VStack(spacing: 3) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.caption)
                Spacer()
                Text(valueText)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
                .controlSize(.small)
        }
    }

    private func switchRow(_ title: String, isOn: Binding<Bool>, disabled: Bool = false, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(disabled)
            if let note {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 2)
            }
        }
    }
}
