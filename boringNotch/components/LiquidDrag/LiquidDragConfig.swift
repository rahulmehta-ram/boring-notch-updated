//
//  LiquidDragConfig.swift
//  boringNotch
//
//  Centralized configuration and side-notch color theme for the living-liquid drag
//  and side-docked capsule interaction.
//

import AppKit
import Defaults
import SwiftUI

enum SideNotchDisplayState: Equatable, Sendable {
    case docked
    case touch
    case peek
    case open
    case shelf
}

struct SideNotchTheme {
    let background: Color
    let backgroundNSColor: NSColor
    let isLightBackground: Bool
    let outlineEnabled: Bool

    var primaryText: Color {
        isLightBackground ? Color(white: 0.08) : .white
    }

    var secondaryText: Color {
        isLightBackground ? Color(white: 0.34) : Color.white.opacity(0.68)
    }

    var dividerColor: Color {
        isLightBackground ? Color.black.opacity(0.14) : Color.white.opacity(0.16)
    }

    var subtleSurface: Color {
        isLightBackground ? Color.black.opacity(0.08) : Color.white.opacity(0.12)
    }

    var rimColor: Color {
        guard outlineEnabled else { return .clear }
        return isLightBackground ? Color.black.opacity(0.18) : Color.white.opacity(0.22)
    }

    var brightRimColor: Color {
        guard outlineEnabled else { return .clear }
        return isLightBackground ? Color.black.opacity(0.42) : Color.white.opacity(0.48)
    }

    var waveformColor: Color {
        isLightBackground ? Color(red: 0.14, green: 0.56, blue: 0.28) : Color(red: 0.32, green: 0.82, blue: 0.48)
    }

    var progressTrack: Color {
        isLightBackground ? Color.black.opacity(0.16) : Color.white.opacity(0.22)
    }

    var progressFill: Color {
        isLightBackground ? Color(white: 0.14) : .white
    }

    static func resolve(
        preset: NotchColorPreset = Defaults[.sideNotchColorPreset],
        customData: Data? = Defaults[.sideNotchCustomColorData],
        outlineEnabled: Bool = Defaults[.sideNotchOutlineEnabled]
    ) -> SideNotchTheme {
        let baseNSColor: NSColor
        if preset == .custom,
           let data = customData,
           let decoded = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) {
            baseNSColor = decoded
        } else {
            baseNSColor = preset.nsColor
        }

        let srgb = baseNSColor.usingColorSpace(.sRGB) ?? NSColor(srgbRed: 0.13, green: 0.135, blue: 0.15, alpha: 1)
        let luminance = 0.2126 * srgb.redComponent + 0.7152 * srgb.greenComponent + 0.0722 * srgb.blueComponent
        return SideNotchTheme(
            background: Color(nsColor: srgb),
            backgroundNSColor: srgb,
            isLightBackground: luminance > 0.58,
            outlineEnabled: outlineEnabled
        )
    }
}

struct LiquidDragConfig {
    // MARK: - Orb & Morph Geometry
    static let orbDiameter: CGFloat = 52
    static let orbRadius: CGFloat = orbDiameter / 2
    static let dragStartThreshold: CGFloat = 4
    static let grabMorphDuration: Double = 0.14
    static let releaseMorphDuration: Double = 0.24
    static let unlatchedSnapDuration: Double = 0.28

    // MARK: - Magnetic Edge Thresholds & Hysteresis
    static let senseThreshold: CGFloat = 70
    static let latchThreshold: CGFloat = 50
    static let hysteresis: CGFloat = 8
    static let topArmDistance: CGFloat = 70

    static var senseExitThreshold: CGFloat { senseThreshold + hysteresis }
    static var latchExitThreshold: CGFloat { latchThreshold + hysteresis }

    // MARK: - Spring Dynamics
    static let springResponse: Double = 0.3
    static let springDamping: Double = 0.8

    // MARK: - Liquid Latch Neck (Stage 1)
    static let neckMinWaistWidth: CGFloat = 10
    static let neckMaxWaistWidth: CGFloat = 34
    static let neckRootFlare: CGFloat = 20

    // MARK: - Stage 2 Placeholders (Reserved for Tails, Tendrils, Side Strands)
    static let maxTailCount: Int = 3
    static let tendrilWidth: CGFloat = 2.0
    static let sideStrandWidth: CGFloat = 2.0

    // MARK: - Matte Material Finish (No Glow or Gloss)
    static let rimLineWidth: CGFloat = 1.0
    static let shadowColor = Color.black.opacity(0.36)
    static let shadowRadius: CGFloat = 8
    static let shadowYOffset: CGFloat = 3

    // MARK: - Top-Center Notch Sizes (Tunable)
    static let topSmallSize = CGSize(width: 260, height: 50)
    static let topBigSize = CGSize(width: 480, height: 230)
    static let topSmallTopEarRadius: CGFloat = 10
    static let topSmallBottomCornerRadius: CGFloat = 14
    static let topBigTopEarRadius: CGFloat = 10
    static let topBigBottomCornerRadius: CGFloat = 18
    static let topShadowPadding: CGFloat = 12

    // MARK: - Scale Controls (80%...130%, Default 100%)
    static let minScale: Double = 0.8
    static let maxScale: Double = 1.3

    static func clampedScale(_ value: Double) -> CGFloat {
        CGFloat(min(max(value, minScale), maxScale))
    }

    static func topCutoutSize(for screen: NSScreen?) -> CGSize {
        let resolved = screen ?? NSScreen.main
        guard let resolved = resolved else {
            return CGSize(width: 180, height: 32)
        }
        var width: CGFloat = 180
        if let left = resolved.auxiliaryTopLeftArea?.width,
           let right = resolved.auxiliaryTopRightArea?.width {
            width = max(120, resolved.frame.width - left - right + 4)
        }
        let height: CGFloat
        if resolved.safeAreaInsets.top > 0 {
            height = resolved.safeAreaInsets.top
        } else {
            let menuBar = resolved.frame.maxY - resolved.visibleFrame.maxY
            height = menuBar > 0 ? menuBar : 24
        }
        return CGSize(width: width, height: height)
    }

    static func effectiveTopSmallSize(
        widthScale: Double = Defaults[.topSmallWidthScale],
        heightScale: Double = Defaults[.topSmallHeightScale],
        cutoutWidth: CGFloat? = nil,
        cutoutHeight: CGFloat? = nil,
        screen: NSScreen? = nil
    ) -> CGSize {
        let resolved = screen ?? NSScreen.main
        let hasRealCutout = (resolved?.safeAreaInsets.top ?? 0) > 0
        let cutout = topCutoutSize(for: resolved)
        let cw = cutoutWidth ?? cutout.width
        let ch = cutoutHeight ?? cutout.height
        let ws = clampedScale(widthScale)
        let hs = clampedScale(heightScale)

        // Ensure 14pt outer padding + ear radius + artwork (28pt) + waveform + battery fit cleanly with no overlap.
        let minWidth: CGFloat = hasRealCutout ? max(260, cw + 146) : 220
        let minHeight: CGFloat = max(44, hasRealCutout ? ch + 10 : 42)
        let baseWidth: CGFloat = hasRealCutout ? max(topSmallSize.width, cw + 146) : topSmallSize.width
        let baseHeight: CGFloat = hasRealCutout ? max(topSmallSize.height, ch + 12) : topSmallSize.height

        return CGSize(
            width: max(minWidth, round(baseWidth * ws)),
            height: max(minHeight, round(baseHeight * hs))
        )
    }

    static func effectiveTopBigSize(
        widthScale: Double = Defaults[.topBigWidthScale],
        heightScale: Double = Defaults[.topBigHeightScale],
        cutoutWidth: CGFloat? = nil,
        cutoutHeight: CGFloat? = nil,
        screen: NSScreen? = nil
    ) -> CGSize {
        let cutout = topCutoutSize(for: screen)
        let cw = cutoutWidth ?? cutout.width
        let ch = cutoutHeight ?? cutout.height
        let ws = clampedScale(widthScale)
        let hs = clampedScale(heightScale)
        let minWidth = max(380, cw + 180)
        let minHeight = max(196, ch + 158)
        return CGSize(
            width: max(minWidth, round(topBigSize.width * ws)),
            height: max(minHeight, round(topBigSize.height * hs))
        )
    }

    static func topWindowSize(
        isOpen: Bool,
        smallWidthScale: Double = Defaults[.topSmallWidthScale],
        smallHeightScale: Double = Defaults[.topSmallHeightScale],
        bigWidthScale: Double = Defaults[.topBigWidthScale],
        bigHeightScale: Double = Defaults[.topBigHeightScale],
        cutoutWidth: CGFloat? = nil,
        cutoutHeight: CGFloat? = nil,
        screen: NSScreen? = nil
    ) -> CGSize {
        let panel = isOpen
            ? effectiveTopBigSize(
                widthScale: bigWidthScale,
                heightScale: bigHeightScale,
                cutoutWidth: cutoutWidth,
                cutoutHeight: cutoutHeight,
                screen: screen
            )
            : effectiveTopSmallSize(
                widthScale: smallWidthScale,
                heightScale: smallHeightScale,
                cutoutWidth: cutoutWidth,
                cutoutHeight: cutoutHeight,
                screen: screen
            )
        return CGSize(
            width: panel.width + (isOpen ? topShadowPadding * 2 : 0),
            height: panel.height + (isOpen ? topShadowPadding : 0)
        )
    }

    // MARK: - Inline Custom Color Picker Presets (13 Dots)
    static let customColorPickerPresetHexes: [String] = [
        "#E53935", // red
        "#F57C00", // orange
        "#FBC02D", // yellow
        "#43A047", // green
        "#00ACC1", // cyan
        "#2E6F6A", // dark teal
        "#1E88E5", // blue
        "#3F51B5", // indigo
        "#7E57C2", // violet
        "#AB47BC", // magenta
        "#D81B60", // rose
        "#8D6E63", // brown
        "#757575", // gray
    ]

    // MARK: - Side-Docked States (All Vertically Centered, 8pt from Edge)
    static let sideEdgeGap: CGFloat = 8
    static let sideShadowPadding: CGFloat = 12
    static let sideHoverPeekDelay: Double = 0.25

    static let sideDockedSize = CGSize(width: 44, height: 150)
    static let sideTouchSize = CGSize(width: 48, height: 156)
    static let sidePeekSize = CGSize(width: 120, height: 224)
    static let sideOpenSize = CGSize(width: 150, height: 316)

    static let sideDockedCornerRadius: CGFloat = 22
    static let sideTouchCornerRadius: CGFloat = 24
    static let sidePeekCornerRadius: CGFloat = 20
    static let sideOpenCornerRadius: CGFloat = 22

    static func panelSize(for state: SideNotchDisplayState) -> CGSize {
        switch state {
        case .docked: return sideDockedSize
        case .touch: return sideTouchSize
        case .peek: return sidePeekSize
        case .open, .shelf: return sideOpenSize
        }
    }

    static func cornerRadius(for state: SideNotchDisplayState) -> CGFloat {
        switch state {
        case .docked: return sideDockedCornerRadius
        case .touch: return sideTouchCornerRadius
        case .peek: return sidePeekCornerRadius
        case .open, .shelf: return sideOpenCornerRadius
        }
    }

    static func scaledPanelSize(
        for state: SideNotchDisplayState,
        smallWidthScale: Double = Defaults[.sideSmallWidthScale],
        smallHeightScale: Double = Defaults[.sideSmallHeightScale],
        bigWidthScale: Double = Defaults[.sideBigWidthScale],
        bigHeightScale: Double = Defaults[.sideBigHeightScale]
    ) -> CGSize {
        let isSmall = (state == .docked || state == .touch)
        let ws = clampedScale(isSmall ? smallWidthScale : bigWidthScale)
        let hs = clampedScale(isSmall ? smallHeightScale : bigHeightScale)
        let base = panelSize(for: state)
        return CGSize(
            width: max(isSmall ? 38 : 104, round(base.width * ws)),
            height: max(isSmall ? 124 : 186, round(base.height * hs))
        )
    }

    static func scaledCornerRadius(
        for state: SideNotchDisplayState,
        smallWidthScale: Double = Defaults[.sideSmallWidthScale],
        smallHeightScale: Double = Defaults[.sideSmallHeightScale],
        bigWidthScale: Double = Defaults[.sideBigWidthScale],
        bigHeightScale: Double = Defaults[.sideBigHeightScale]
    ) -> CGFloat {
        let isSmall = (state == .docked || state == .touch)
        let s = min(
            clampedScale(isSmall ? smallWidthScale : bigWidthScale),
            clampedScale(isSmall ? smallHeightScale : bigHeightScale)
        )
        return round(cornerRadius(for: state) * s)
    }

    static func sideWindowSize(
        for state: SideNotchDisplayState,
        smallWidthScale: Double = Defaults[.sideSmallWidthScale],
        smallHeightScale: Double = Defaults[.sideSmallHeightScale],
        bigWidthScale: Double = Defaults[.sideBigWidthScale],
        bigHeightScale: Double = Defaults[.sideBigHeightScale]
    ) -> CGSize {
        let panel = scaledPanelSize(
            for: state,
            smallWidthScale: smallWidthScale,
            smallHeightScale: smallHeightScale,
            bigWidthScale: bigWidthScale,
            bigHeightScale: bigHeightScale
        )
        return CGSize(
            width: panel.width + sideEdgeGap + sideShadowPadding,
            height: panel.height + sideShadowPadding * 2
        )
    }

    // Legacy aliases used by existing call sites
    static let sideCapsuleCompactWidth: CGFloat = sideDockedSize.width
    static let sideCapsuleCornerRadius: CGFloat = sideDockedCornerRadius
    static let sideCapsuleOpenCornerRadius: CGFloat = sideOpenCornerRadius
    static var matteFillColor: Color { SideNotchTheme.resolve().background }
    static var rimHighlightColor: Color { SideNotchTheme.resolve().rimColor }
}
