//
//  generic.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 04/08/24.
//

import AppKit
import Foundation
import SwiftUI
import Defaults

public enum NotchDockEdge: String, CaseIterable, Identifiable, Codable, Sendable, Defaults.Serializable {
    case top
    case left
    case right

    public var id: String { rawValue }

    var displayName: String {
        switch self {
        case .top: return "Top"
        case .left: return "Left"
        case .right: return "Right"
        }
    }

    var isVertical: Bool {
        self == .left || self == .right
    }

    var contentAlignment: Alignment {
        switch self {
        case .top: return .top
        case .left: return .leading
        case .right: return .trailing
        }
    }

    var anchorUnitPoint: UnitPoint {
        switch self {
        case .top: return .top
        case .left: return .leading
        case .right: return .trailing
        }
    }

    var transitionEdge: Edge {
        switch self {
        case .top: return .top
        case .left: return .leading
        case .right: return .trailing
        }
    }

    func cornerRadii(outerRadius: CGFloat) -> RectangleCornerRadii {
        let r = max(0, outerRadius)
        switch self {
        case .top:
            return RectangleCornerRadii(
                topLeading: 0,
                bottomLeading: r,
                bottomTrailing: r,
                topTrailing: 0
            )
        case .left:
            return RectangleCornerRadii(
                topLeading: 0,
                bottomLeading: 0,
                bottomTrailing: r,
                topTrailing: r
            )
        case .right:
            return RectangleCornerRadii(
                topLeading: r,
                bottomLeading: r,
                bottomTrailing: 0,
                topTrailing: 0
            )
        }
    }
}

enum NotchDockGeometry {
    /// Computes the clamped window frame on `screen` for the given docked `edge` and normalized `offset` (0.0...1.0).
    /// Respects left/right Dock placement and menu bar / bottom Dock clearance.
    static func frame(
        for edge: NotchDockEdge,
        offset: Double,
        windowSize: CGSize,
        on screen: NSScreen
    ) -> NSRect {
        let clampedOffset = min(max(offset, 0.0), 1.0)
        let bounds = LiquidDragEdgeBounds(screen: screen)
        let screenFrame = bounds.screenFrame

        let origin: NSPoint
        switch edge {
        case .top:
            let minX = screenFrame.minX
            let maxX = max(minX, screenFrame.maxX - windowSize.width)
            let x = minX + CGFloat(clampedOffset) * (maxX - minX)
            let y = bounds.topY - windowSize.height
            origin = NSPoint(x: x, y: y)

        case .left:
            let x = bounds.leftX
            let dockedHeight = LiquidDragConfig.sideWindowSize(for: .docked).height
            let minCenterY = bounds.sideMinY + dockedHeight / 2
            let maxCenterY = max(minCenterY, bounds.sideMaxY - dockedHeight / 2)
            let anchorMidY = minCenterY + CGFloat(clampedOffset) * (maxCenterY - minCenterY)
            let desiredY = anchorMidY - windowSize.height / 2
            let y = min(max(desiredY, bounds.sideMinY), max(bounds.sideMinY, bounds.sideMaxY - windowSize.height))
            origin = NSPoint(x: x, y: y)

        case .right:
            let x = bounds.rightX - windowSize.width
            let dockedHeight = LiquidDragConfig.sideWindowSize(for: .docked).height
            let minCenterY = bounds.sideMinY + dockedHeight / 2
            let maxCenterY = max(minCenterY, bounds.sideMaxY - dockedHeight / 2)
            let anchorMidY = minCenterY + CGFloat(clampedOffset) * (maxCenterY - minCenterY)
            let desiredY = anchorMidY - windowSize.height / 2
            let y = min(max(desiredY, bounds.sideMinY), max(bounds.sideMinY, bounds.sideMaxY - windowSize.height))
            origin = NSPoint(x: x, y: y)
        }

        let rawRect = NSRect(origin: origin, size: windowSize)
        return clampFrame(rawRect, to: screenFrame)
    }

    /// Clamps a window frame so it never extends beyond `screenFrame`.
    static func clampFrame(_ rect: NSRect, to screenFrame: NSRect) -> NSRect {
        let maxX = max(screenFrame.minX, screenFrame.maxX - rect.width)
        let maxY = max(screenFrame.minY, screenFrame.maxY - rect.height)
        let x = min(max(rect.minX, screenFrame.minX), maxX)
        let y = min(max(rect.minY, screenFrame.minY), maxY)
        return NSRect(x: x, y: y, width: rect.width, height: rect.height)
    }

    /// Computes the nearest dock edge among top, left, and right ONLY (bottom edge is explicitly excluded),
    /// along with the normalized offset (0.0...1.0) and clamped target window frame.
    static func nearestSnapTarget(
        for windowFrame: NSRect,
        on screen: NSScreen
    ) -> (edge: NotchDockEdge, offset: Double, frame: NSRect) {
        let bounds = LiquidDragEdgeBounds(screen: screen)
        let windowCenter = CGPoint(x: windowFrame.midX, y: windowFrame.midY)

        // Compare distances from the window center to the top, left, and right edges only.
        // Bottom edge is intentionally excluded so the notch can never dock to the bottom.
        let topDistance = abs(bounds.topY - windowCenter.y)
        let leftDistance = abs(windowCenter.x - bounds.leftX)
        let rightDistance = abs(bounds.rightX - windowCenter.x)

        let candidates: [(NotchDockEdge, CGFloat)] = [
            (.top, topDistance),
            (.left, leftDistance),
            (.right, rightDistance),
        ]
        let nearestEdge = candidates.min(by: { $0.1 < $1.1 })?.0 ?? .top

        let targetSize = boringNotchWindowSize(for: nearestEdge)
        let normalizedOffset = bounds.normalizedOffset(
            for: nearestEdge,
            orbCenter: windowCenter,
            targetWindowSize: targetSize
        )

        let targetFrame = frame(
            for: nearestEdge,
            offset: normalizedOffset,
            windowSize: targetSize,
            on: screen
        )
        return (nearestEdge, normalizedOffset, targetFrame)
    }

    /// Computes the screen-coordinate region occupied by the visible notch for hover and file-drag detection.
    static func visibleNotchRect(
        edge: NotchDockEdge,
        offset: Double,
        windowSize: CGSize,
        notchSize: CGSize,
        on screen: NSScreen
    ) -> CGRect {
        let winFrame = frame(for: edge, offset: offset, windowSize: windowSize, on: screen)
        switch edge {
        case .top:
            return CGRect(
                x: winFrame.midX - notchSize.width / 2,
                y: winFrame.maxY - notchSize.height,
                width: notchSize.width,
                height: notchSize.height
            )
        case .left:
            return CGRect(
                x: winFrame.minX + LiquidDragConfig.sideEdgeGap,
                y: winFrame.midY - notchSize.height / 2,
                width: notchSize.width,
                height: notchSize.height
            )
        case .right:
            return CGRect(
                x: winFrame.maxX - LiquidDragConfig.sideEdgeGap - notchSize.width,
                y: winFrame.midY - notchSize.height / 2,
                width: notchSize.width,
                height: notchSize.height
            )
        }
    }
}

public enum Style {
    case notch
    case floating
}

public enum ContentType: Int, Codable, Hashable, Equatable {
    case normal
    case menu
    case settings
}

public enum NotchState {
    case closed
    case open
}

public enum NotchViews {
    case home
    case shelf
}

enum SettingsEnum {
    case general
    case about
    case charge
    case download
    case mediaPlayback
    case hud
    case shelf
    case extensions
}

enum DownloadIndicatorStyle: String, Defaults.Serializable {
    case progress = "Progress"
    case percentage = "Percentage"
}

enum DownloadIconStyle: String, Defaults.Serializable {
    case onlyAppIcon = "Only app icon"
    case onlyIcon = "Only download icon"
    case iconAndAppIcon = "Icon and app icon"
}

enum MirrorShapeEnum: String, Defaults.Serializable {
    case rectangle = "Rectangular"
    case circle = "Circular"
}

enum WindowHeightMode: String, Defaults.Serializable {
    case matchMenuBar = "Match menubar height"
    case matchRealNotchSize = "Match real notch height"
    case custom = "Custom height"
}

enum SliderColorEnum: String, CaseIterable, Defaults.Serializable {
    case white = "White"
    case albumArt = "Match album art"
    case accent = "Accent color"
}
