import SwiftUI

struct ControlPanelView: View {
    @ObservedObject var state: WeatherState
    let onQuit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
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
            }

            // Weather selector grid
            HStack(spacing: 6) {
                ForEach(WeatherType.allCases) { type in
                    Button {
                        state.applyPreset(type)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: type.symbolName)
                                .font(.system(size: 16, weight: .medium))
                            Text(type.rawValue)
                                .font(.system(size: 10, weight: .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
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

            Divider()

            // Sliders
            VStack(spacing: 10) {
                sliderRow(
                    title: "強さ",
                    icon: "gauge.with.dots.needle.67percent",
                    valueText: "\(Int(state.intensity * 100))%",
                    value: $state.intensity,
                    range: 0.1...1.0
                )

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
            .disabled(state.weather == .off)
            .opacity(state.weather == .off ? 0.45 : 1.0)

            Divider()

            // Interaction toggles
            VStack(alignment: .leading, spacing: 8) {
                Text("インタラクション")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("ウィンドウ上端に当たる・積もる", isOn: $state.windowInteractionEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)

                Toggle("画面下部の街と人々", isOn: $state.townEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)

                Toggle("マウスに傘をさす", isOn: $state.umbrellaEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)

                Toggle("マウスカーソルに反応", isOn: $state.mouseInteractionEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)

                Toggle("雪を積もらせる", isOn: $state.snowAccumulationEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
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

                if state.weather.isSnowy || state.snowAccumulationEnabled {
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

            // Footer
            HStack {
                Text("クリックは下のアプリに透過されます")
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
        .frame(width: 300)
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
        VStack(spacing: 4) {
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
}
