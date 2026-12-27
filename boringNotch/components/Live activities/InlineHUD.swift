//
//  InlineHUDs.swift
//  boringNotch
//
//  Created by Richard Kunkli on 14/09/2024.
//

import SwiftUI
import Defaults

struct InlineHUD: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @Binding var type: SneakContentType
    @Binding var value: CGFloat
    @Binding var icon: String
    @Binding var hoverAnimation: Bool
    @Binding var gestureProgress: CGFloat

    @Default(.sideNotchColorPreset) private var colorPreset
    @Default(.sideNotchCustomColorData) private var customColorData
    @Default(.sideNotchOutlineEnabled) private var outlineEnabled

    private var theme: SideNotchTheme {
        SideNotchTheme.resolve(
            preset: colorPreset,
            customData: customColorData,
            outlineEnabled: outlineEnabled
        )
    }

    private var isVertical: Bool {
        coordinator.isVertical
    }

    var body: some View {
        let layout = isVertical
            ? AnyLayout(VStackLayout(alignment: .center, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))

        layout {
            if isVertical {
                iconView
                valueIndicator
            } else {
                HStack(spacing: 5) {
                    iconView
                    Text(Type2Name(type))
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .allowsTightening(true)
                        .contentTransition(.numericText())
                }
                .frame(width: 100 - (hoverAnimation ? 0 : 12) + gestureProgress / 2, height: vm.notchSize.height - (hoverAnimation ? 0 : 12), alignment: .leading)

                Rectangle()
                    .fill(theme.background)
                    .frame(width: vm.closedNotchSize.width - 20)

                valueIndicator
                    .padding(.trailing, 4)
                    .frame(width: 100 - (hoverAnimation ? 0 : 12) + gestureProgress / 2, height: vm.closedNotchSize.height - (hoverAnimation ? 0 : 12), alignment: .center)
            }
        }
        .padding(.vertical, isVertical ? 6 : 0)
        .frame(
            width: isVertical ? 76 : nil,
            height: isVertical ? nil : vm.closedNotchSize.height + (hoverAnimation ? 8 : 0),
            alignment: .center
        )
    }

    private var iconView: some View {
        Group {
            switch type {
            case .volume:
                if icon.isEmpty {
                    Image(systemName: SpeakerSymbol(value))
                        .contentTransition(.interpolate)
                        .symbolVariant(value > 0 ? .none : .slash)
                        .frame(width: 20, height: 15, alignment: isVertical ? .center : .leading)
                } else {
                    Image(systemName: icon)
                        .contentTransition(.interpolate)
                        .opacity(value.isZero ? 0.6 : 1)
                        .scaleEffect(value.isZero ? 0.85 : 1)
                        .frame(width: 20, height: 15, alignment: isVertical ? .center : .leading)
                }
            case .brightness:
                Image(systemName: BrightnessSymbol(value))
                    .contentTransition(.interpolate)
                    .frame(width: 20, height: 15, alignment: .center)
            case .backlight:
                Image(systemName: value > 0.5 ? "light.max" : "light.min")
                    .contentTransition(.interpolate)
                    .frame(width: 20, height: 15, alignment: .center)
            case .mic:
                Image(systemName: "mic")
                    .symbolRenderingMode(.hierarchical)
                    .symbolVariant(value > 0 ? .none : .slash)
                    .contentTransition(.interpolate)
                    .frame(width: 20, height: 15, alignment: .center)
            default:
                EmptyView()
            }
        }
        .foregroundStyle(theme.primaryText)
        .symbolVariant(.fill)
    }

    @ViewBuilder
    private var valueIndicator: some View {
        if type == .mic {
            Text(value.isZero ? "muted" : "unmuted")
                .font(isVertical ? .caption2 : .body)
                .foregroundStyle(theme.secondaryText)
                .lineLimit(1)
                .allowsTightening(true)
                .multilineTextAlignment(isVertical ? .center : .trailing)
                .frame(maxWidth: .infinity, alignment: isVertical ? .center : .trailing)
                .contentTransition(.interpolate)
        } else {
            let indicatorLayout = isVertical
                ? AnyLayout(VStackLayout(spacing: 4))
                : AnyLayout(HStackLayout(spacing: 6))

            indicatorLayout {
                DraggableProgressBar(value: $value, onChange: { v in
                    if type == .volume {
                        VolumeManager.shared.setAbsolute(Float32(v))
                    } else if type == .brightness {
                        BrightnessManager.shared.setAbsolute(value: Float32(v))
                    }
                })
                if type == .volume && value.isZero {
                    Text("muted")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                        .allowsTightening(true)
                        .multilineTextAlignment(isVertical ? .center : .trailing)
                } else if Defaults[.showClosedNotchHUDPercentage] || isVertical {
                    Text("\(Int(value * 100))%")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                        .allowsTightening(true)
                        .multilineTextAlignment(isVertical ? .center : .trailing)
                }
            }
        }
    }
    
    func SpeakerSymbol(_ value: CGFloat) -> String {
        switch(value) {
            case 0:
                return "speaker"
            case 0...0.3:
                return "speaker.wave.1"
            case 0.3...0.8:
                return "speaker.wave.2"
            case 0.8...1:
                return "speaker.wave.3"
            default:
                return "speaker.wave.2"
        }
    }
    
    func BrightnessSymbol(_ value: CGFloat) -> String {
        switch(value) {
            case 0...0.6:
                return "sun.min"
            case 0.6...1:
                return "sun.max"
            default:
                return "sun.min"
        }
    }
    
    func Type2Name(_ type: SneakContentType) -> String {
        switch(type) {
            case .volume:
                return "Volume"
            case .brightness:
                return "Brightness"
            case .backlight:
                return "Backlight"
            case .mic:
                return "Mic"
            default:
                return ""
        }
    }
}

#Preview {
    InlineHUD(type: .constant(.brightness), value: .constant(0.4), icon: .constant(""), hoverAnimation: .constant(false), gestureProgress: .constant(0))
        .padding(.horizontal, 8)
        .background(Color.black)
        .padding()
        .environmentObject(BoringViewModel())
}
