//
//  LiquidDragModel.swift
//  boringNotch
//
//  State machine, edge bounds math, and animation state for the living-liquid drag interaction.
//

import AppKit
import Combine
import SwiftUI

enum LiquidDragPhase: Equatable {
    case idle
    case grabbing
    case floating
    case sensing(edge: NotchDockEdge)
    case latched(edge: NotchDockEdge)
    case releasingToDock(edge: NotchDockEdge, offset: Double)
    case releasingFallback(edge: NotchDockEdge, offset: Double)

    var activeEdge: NotchDockEdge? {
        switch self {
        case .sensing(let edge), .latched(let edge),
             .releasingToDock(let edge, _), .releasingFallback(let edge, _):
            return edge
        case .idle, .grabbing, .floating:
            return nil
        }
    }

    var isLatched: Bool {
        if case .latched = self { return true }
        return false
    }

    var isReleasing: Bool {
        switch self {
        case .releasingToDock, .releasingFallback: return true
        default: return false
        }
    }
}

/// Resolved valid dock/magnet boundaries in AppKit screen coordinates for a given `NSScreen`.
/// Respects left/right Dock placement and menu bar / bottom Dock clearance while excluding the bottom edge.
struct LiquidDragEdgeBounds {
    let screenFrame: NSRect
    let visibleFrame: NSRect

    init(screen: NSScreen) {
        self.screenFrame = screen.frame
        self.visibleFrame = screen.visibleFrame
    }

    /// Top edge uses the real display top so the notch and liquid neck hug the upper bezel.
    var topY: CGFloat { screenFrame.maxY }

    /// Left edge shifts inward when the macOS Dock is placed on the left.
    var leftX: CGFloat {
        visibleFrame.minX > screenFrame.minX ? visibleFrame.minX : screenFrame.minX
    }

    /// Right edge shifts inward when the macOS Dock is placed on the right.
    var rightX: CGFloat {
        visibleFrame.maxX < screenFrame.maxX ? visibleFrame.maxX : screenFrame.maxX
    }

    /// Upper limit for side-docked vertical capsules (below the menu bar).
    var sideMaxY: CGFloat { visibleFrame.maxY }

    /// Lower limit for side-docked vertical capsules (above a bottom Dock if present).
    var sideMinY: CGFloat { visibleFrame.minY }

    /// Distance from the orb's perimeter to each valid edge (bottom edge is explicitly excluded).
    func distanceToEdge(_ edge: NotchDockEdge, orbCenter: CGPoint, orbRadius: CGFloat) -> CGFloat {
        switch edge {
        case .top:
            return max(0, topY - (orbCenter.y + orbRadius))
        case .left:
            return max(0, (orbCenter.x - orbRadius) - leftX)
        case .right:
            return max(0, rightX - (orbCenter.x + orbRadius))
        }
    }

    /// Computes normalized offset (0.0...1.0) along `edge` for a given orb center in AppKit screen coordinates.
    func normalizedOffset(for edge: NotchDockEdge, orbCenter: CGPoint, targetWindowSize: CGSize) -> Double {
        switch edge {
        case .top:
            let minX = screenFrame.minX
            let maxX = max(minX, screenFrame.maxX - targetWindowSize.width)
            let range = maxX - minX
            guard range > 0 else { return 0.5 }
            let proposedX = orbCenter.x - targetWindowSize.width / 2
            return Double(min(max((proposedX - minX) / range, 0), 1))

        case .left, .right:
            let minY = sideMinY
            let maxY = max(minY, sideMaxY - targetWindowSize.height)
            let range = maxY - minY
            guard range > 0 else { return 0.5 }
            let proposedY = orbCenter.y - targetWindowSize.height / 2
            return Double(min(max((proposedY - minY) / range, 0), 1))
        }
    }
}

@MainActor
final class LiquidDragModel: ObservableObject {
    @Published var phase: LiquidDragPhase = .idle

    /// Active display frame in AppKit global coordinates (used to convert screen coords to SwiftUI local coords).
    @Published var activeScreenFrame: NSRect = .zero
    @Published var activeVisibleFrame: NSRect = .zero

    /// Starting notch/capsule rect in SwiftUI local coordinates of the active screen overlay.
    @Published var startLocalRect: CGRect = .zero

    /// Target notch/capsule rect in SwiftUI local coordinates when releasing.
    @Published var targetLocalRect: CGRect = .zero

    /// Live orb center in SwiftUI local coordinates (tracks cursor directly with zero lag).
    @Published var orbLocalCenter: CGPoint = .zero

    /// 0.0 = rounded start/target rect, 1.0 = 52pt circle.
    @Published var morphProgress: CGFloat = 0

    /// 0.0 = no latch neck, 1.0 = full neck at 0pt edge distance.
    @Published var latchProximity: CGFloat = 0

    /// 0.0 = fully retracted, 1.0 = fully extended (used during release retraction).
    @Published var neckRetractFactor: CGFloat = 1

    /// Current distance from orb edge to the latched/sensed edge.
    @Published var activeEdgeDistance: CGFloat = .greatestFiniteMagnitude

    /// Whether the orb uses simple Reduce Motion transitions.
    @Published var reduceMotion: Bool = false

    /// Whether music is currently active (controls orb content: album art + waveform vs app glyph).
    @Published var hasActiveMusic: Bool = false

    /// Edge where the current drag began. Drags starting from `.top` stay pure black until docked on a side.
    @Published var dragStartedEdge: NotchDockEdge = .top

    /// Top magnet arms only after the orb moves > 70pt away from the top edge.
    var topMagnetArmed: Bool = false

    // MARK: - Local Coordinate Conversions

    func localPoint(fromScreen point: CGPoint) -> CGPoint {
        CGPoint(
            x: point.x - activeScreenFrame.minX,
            y: activeScreenFrame.maxY - point.y
        )
    }

    func localRect(fromScreen rect: NSRect) -> CGRect {
        CGRect(
            x: rect.minX - activeScreenFrame.minX,
            y: activeScreenFrame.maxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// Distance from the orb edge to the valid local boundary for `edge` inside the active overlay window.
    func localEdgeCoordinate(for edge: NotchDockEdge) -> CGFloat {
        switch edge {
        case .top:
            return 0
        case .left:
            return activeVisibleFrame.minX > activeScreenFrame.minX
                ? activeVisibleFrame.minX - activeScreenFrame.minX
                : 0
        case .right:
            return activeVisibleFrame.maxX < activeScreenFrame.maxX
                ? activeVisibleFrame.maxX - activeScreenFrame.minX
                : activeScreenFrame.width
        }
    }

    /// Clamps orb center inside the visible display area so it stays on-screen.
    func clampedLocalCenter(_ point: CGPoint) -> CGPoint {
        let r = LiquidDragConfig.orbRadius
        let minX = localEdgeCoordinate(for: .left) + r
        let maxX = max(minX, localEdgeCoordinate(for: .right) - r)
        let minY = r
        let maxY = max(minY, (activeScreenFrame.maxY - activeVisibleFrame.minY) - r)
        return CGPoint(
            x: min(max(point.x, minX), maxX),
            y: min(max(point.y, minY), maxY)
        )
    }

    func reset() {
        phase = .idle
        morphProgress = 0
        latchProximity = 0
        neckRetractFactor = 1
        activeEdgeDistance = .greatestFiniteMagnitude
        topMagnetArmed = false
    }
}
