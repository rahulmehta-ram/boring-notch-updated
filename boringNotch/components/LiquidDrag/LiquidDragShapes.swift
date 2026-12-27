//
//  LiquidDragShapes.swift
//  boringNotch
//
//  Vector SwiftUI Shapes (Bezier + animatableData) and overlay view for the living-liquid drag.
//

import Defaults
import SwiftUI

// MARK: - Orb / Morph Shape

/// Smoothly morphs between a rounded rectangle (start/target notch or capsule) and the 52pt orb.
struct LiquidOrbShape: Shape {
    var rect: CGRect
    var rectCornerRadius: CGFloat
    var orbCenter: CGPoint
    var orbRadius: CGFloat
    /// 0 = `rect`, 1 = circle at `orbCenter` with `orbRadius`.
    var morphProgress: CGFloat

    var animatableData: CGFloat {
        get { morphProgress }
        set { morphProgress = newValue }
    }

    func path(in bounds: CGRect) -> Path {
        let t = min(max(morphProgress, 0), 1)
        let orbRect = CGRect(
            x: orbCenter.x - orbRadius,
            y: orbCenter.y - orbRadius,
            width: orbRadius * 2,
            height: orbRadius * 2
        )

        let x = rect.minX + (orbRect.minX - rect.minX) * t
        let y = rect.minY + (orbRect.minY - rect.minY) * t
        let w = max(2, rect.width + (orbRect.width - rect.width) * t)
        let h = max(2, rect.height + (orbRect.height - rect.height) * t)
        let maxR = min(w, h) / 2
        let r = min(maxR, rectCornerRadius + (maxR - rectCornerRadius) * t)

        return Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .continuous)
    }
}

// MARK: - Latch Neck Bridge Shape (Stage 1)

/// Curved Bezier liquid neck bridging the 52pt orb cleanly to the latched screen edge.
/// Thickness scales smoothly with proximity (`0...1`).
struct LiquidLatchNeckShape: Shape {
    var edge: NotchDockEdge
    var orbCenter: CGPoint
    var orbRadius: CGFloat
    var edgeCoordinate: CGFloat
    /// 0 = far (50pt threshold), 1 = touching edge (0pt).
    var proximity: CGFloat
    /// 0 = retracted, 1 = fully attached.
    var retractFactor: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(proximity, retractFactor) }
        set {
            proximity = newValue.first
            retractFactor = newValue.second
        }
    }

    func path(in bounds: CGRect) -> Path {
        let p = min(max(proximity, 0), 1)
        let rf = min(max(retractFactor, 0), 1)
        guard rf > 0.01 else { return Path() }

        let waistHalf = ((LiquidDragConfig.neckMinWaistWidth
                          + (LiquidDragConfig.neckMaxWaistWidth - LiquidDragConfig.neckMinWaistWidth) * p) / 2) * rf
        let rootHalf = waistHalf + (LiquidDragConfig.neckRootFlare * (0.4 + 0.6 * p)) * rf
        let orbAttachHalf = min(orbRadius * 0.88, waistHalf + 8 * rf)

        var path = Path()

        switch edge {
        case .left:
            let edgeX = edgeCoordinate
            let targetX = edgeX + (orbCenter.x - edgeX) * (1 - rf)
            let gap = max(0, orbCenter.x - targetX)
            let orbX = orbCenter.x - sqrt(max(0, orbRadius * orbRadius - orbAttachHalf * orbAttachHalf)) * 0.35
            let controlX = targetX + gap * 0.45

            path.move(to: CGPoint(x: targetX, y: orbCenter.y - rootHalf))
            path.addCurve(
                to: CGPoint(x: orbX, y: orbCenter.y - orbAttachHalf),
                control1: CGPoint(x: controlX, y: orbCenter.y - waistHalf * 0.82),
                control2: CGPoint(x: controlX, y: orbCenter.y - orbAttachHalf)
            )
            path.addLine(to: CGPoint(x: orbX, y: orbCenter.y + orbAttachHalf))
            path.addCurve(
                to: CGPoint(x: targetX, y: orbCenter.y + rootHalf),
                control1: CGPoint(x: controlX, y: orbCenter.y + orbAttachHalf),
                control2: CGPoint(x: controlX, y: orbCenter.y + waistHalf * 0.82)
            )
            path.closeSubpath()

        case .right:
            let edgeX = edgeCoordinate
            let targetX = edgeX - (edgeX - orbCenter.x) * (1 - rf)
            let gap = max(0, targetX - orbCenter.x)
            let orbX = orbCenter.x + sqrt(max(0, orbRadius * orbRadius - orbAttachHalf * orbAttachHalf)) * 0.35
            let controlX = targetX - gap * 0.45

            path.move(to: CGPoint(x: targetX, y: orbCenter.y - rootHalf))
            path.addCurve(
                to: CGPoint(x: orbX, y: orbCenter.y - orbAttachHalf),
                control1: CGPoint(x: controlX, y: orbCenter.y - waistHalf * 0.82),
                control2: CGPoint(x: controlX, y: orbCenter.y - orbAttachHalf)
            )
            path.addLine(to: CGPoint(x: orbX, y: orbCenter.y + orbAttachHalf))
            path.addCurve(
                to: CGPoint(x: targetX, y: orbCenter.y + rootHalf),
                control1: CGPoint(x: controlX, y: orbCenter.y + orbAttachHalf),
                control2: CGPoint(x: controlX, y: orbCenter.y + waistHalf * 0.82)
            )
            path.closeSubpath()

        case .top:
            let edgeY = edgeCoordinate
            let targetY = edgeY + (orbCenter.y - edgeY) * (1 - rf)
            let gap = max(0, orbCenter.y - targetY)
            let orbY = orbCenter.y - sqrt(max(0, orbRadius * orbRadius - orbAttachHalf * orbAttachHalf)) * 0.35
            let controlY = targetY + gap * 0.45

            path.move(to: CGPoint(x: orbCenter.x - rootHalf, y: targetY))
            path.addCurve(
                to: CGPoint(x: orbCenter.x - orbAttachHalf, y: orbY),
                control1: CGPoint(x: orbCenter.x - waistHalf * 0.82, y: controlY),
                control2: CGPoint(x: orbCenter.x - orbAttachHalf, y: controlY)
            )
            path.addLine(to: CGPoint(x: orbCenter.x + orbAttachHalf, y: orbY))
            path.addCurve(
                to: CGPoint(x: orbCenter.x + rootHalf, y: targetY),
                control1: CGPoint(x: orbCenter.x + orbAttachHalf, y: controlY),
                control2: CGPoint(x: orbCenter.x + waistHalf * 0.82, y: controlY)
            )
            path.closeSubpath()
        }

        return path
    }
}

// MARK: - Orb Content

struct LiquidOrbContentView: View {
    @ObservedObject var musicManager = MusicManager.shared
    let hasActiveMusic: Bool
    let theme: SideNotchTheme

    var body: some View {
        Group {
            if hasActiveMusic {
                VStack(spacing: 3) {
                    Image(nsImage: musicManager.albumArt)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 24, height: 24)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                    compactWaveform
                }
            } else {
                Image("logo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 26, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
        .frame(width: LiquidDragConfig.orbDiameter, height: LiquidDragConfig.orbDiameter)
    }

    private var compactWaveform: some View {
        HStack(spacing: 2) {
            ForEach(0..<4, id: \.self) { index in
                let heights: [CGFloat] = [5, 9, 7, 4]
                Capsule()
                    .fill(
                        musicManager.isPlaying
                            ? theme.waveformColor
                            : theme.secondaryText
                    )
                    .frame(width: 2.2, height: heights[index])
            }
        }
        .frame(height: 10)
    }
}

// MARK: - Full-Screen Overlay View

struct LiquidDragOverlayView: View {
    @ObservedObject var model: LiquidDragModel
    @Default(.sideNotchColorPreset) private var colorPreset
    @Default(.sideNotchCustomColorData) private var customColorData
    @Default(.sideNotchOutlineEnabled) private var outlineEnabled
    @State private var colorRevision: Int = 0

    private var theme: SideNotchTheme {
        _ = colorRevision
        return SideNotchTheme.resolve(
            preset: Defaults[.sideNotchColorPreset],
            customData: Defaults[.sideNotchCustomColorData],
            outlineEnabled: Defaults[.sideNotchOutlineEnabled]
        )
    }

    private var activeRect: CGRect {
        model.phase.isReleasing ? model.targetLocalRect : model.startLocalRect
    }

    private var activeCornerRadius: CGFloat {
        let baseRect = activeRect
        return min(22, min(baseRect.width, baseRect.height) / 2)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if model.phase != .idle {
                liquidSilhouette
                    .compositingGroup()
                    .shadow(
                        color: LiquidDragConfig.shadowColor,
                        radius: LiquidDragConfig.shadowRadius,
                        x: 0,
                        y: LiquidDragConfig.shadowYOffset
                    )

                LiquidOrbContentView(hasActiveMusic: model.hasActiveMusic, theme: theme)
                    .position(interpolatedContentCenter)
                    .opacity(contentOpacity)
                    .scaleEffect(contentScale)
            }
        }
        .frame(
            width: max(1, model.activeScreenFrame.width),
            height: max(1, model.activeScreenFrame.height),
            alignment: .topLeading
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onReceive(NotificationCenter.default.publisher(for: .sideNotchColorChanged)) { _ in
            colorRevision += 1
        }
    }

    @ViewBuilder
    private var liquidSilhouette: some View {
        let orbShape = LiquidOrbShape(
            rect: activeRect,
            rectCornerRadius: activeCornerRadius,
            orbCenter: model.orbLocalCenter,
            orbRadius: LiquidDragConfig.orbRadius,
            morphProgress: model.morphProgress
        )

        ZStack {
            if !model.reduceMotion, let latchedEdge = latchedEdgeForNeck {
                let neckShape = LiquidLatchNeckShape(
                    edge: latchedEdge,
                    orbCenter: model.orbLocalCenter,
                    orbRadius: LiquidDragConfig.orbRadius,
                    edgeCoordinate: model.localEdgeCoordinate(for: latchedEdge),
                    proximity: model.latchProximity,
                    retractFactor: model.neckRetractFactor
                )

                neckShape
                    .fill(theme.background)
                if theme.outlineEnabled {
                    neckShape
                        .stroke(theme.rimColor, lineWidth: LiquidDragConfig.rimLineWidth)
                }
            }

            orbShape
                .fill(theme.background)
            if theme.outlineEnabled {
                orbShape
                    .stroke(theme.rimColor, lineWidth: LiquidDragConfig.rimLineWidth)
            }
        }
    }

    private var latchedEdgeForNeck: NotchDockEdge? {
        switch model.phase {
        case .latched(let edge):
            return edge
        case .releasingToDock(let edge, _):
            return model.neckRetractFactor > 0.01 ? edge : nil
        default:
            return nil
        }
    }

    private var interpolatedContentCenter: CGPoint {
        let t = min(max(model.morphProgress, 0), 1)
        let rectCenter = CGPoint(x: activeRect.midX, y: activeRect.midY)
        return CGPoint(
            x: rectCenter.x + (model.orbLocalCenter.x - rectCenter.x) * t,
            y: rectCenter.y + (model.orbLocalCenter.y - rectCenter.y) * t
        )
    }

    private var contentOpacity: Double {
        Double(min(max(model.morphProgress, 0), 1))
    }

    private var contentScale: CGFloat {
        0.72 + 0.28 * min(max(model.morphProgress, 0), 1)
    }
}
