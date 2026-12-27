//
//  NotchShape.swift
//  boringNotch
//
// Created by Kai Azim on 2023-08-24.
// Original source: https://github.com/MrKai77/DynamicNotchKit
// Modified by Alexander on 2025-05-18.

import SwiftUI

struct NotchShape: Shape {
    private var topCornerRadius: CGFloat
    private var bottomCornerRadius: CGFloat
    private var edge: NotchDockEdge

    init(
        topCornerRadius: CGFloat? = nil,
        bottomCornerRadius: CGFloat? = nil,
        edge: NotchDockEdge = .top
    ) {
        self.topCornerRadius = topCornerRadius ?? 6
        self.bottomCornerRadius = bottomCornerRadius ?? 14
        self.edge = edge
    }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get {
            .init(
                topCornerRadius,
                bottomCornerRadius
            )
        }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        switch edge {
        case .top:
            return topEdgePath(in: rect)
        case .left:
            return leftEdgePath(in: rect)
        case .right:
            return rightEdgePath(in: rect)
        }
    }

    private func topEdgePath(in rect: CGRect) -> Path {
        var path = Path()

        path.move(
            to: CGPoint(
                x: rect.minX,
                y: rect.minY
            )
        )

        path.addQuadCurve(
            to: CGPoint(
                x: rect.minX + topCornerRadius,
                y: rect.minY + topCornerRadius
            ),
            control: CGPoint(
                x: rect.minX + topCornerRadius,
                y: rect.minY
            )
        )

        path.addLine(
            to: CGPoint(
                x: rect.minX + topCornerRadius,
                y: rect.maxY - bottomCornerRadius
            )
        )

        path.addQuadCurve(
            to: CGPoint(
                x: rect.minX + topCornerRadius + bottomCornerRadius,
                y: rect.maxY
            ),
            control: CGPoint(
                x: rect.minX + topCornerRadius,
                y: rect.maxY
            )
        )

        path.addLine(
            to: CGPoint(
                x: rect.maxX - topCornerRadius - bottomCornerRadius,
                y: rect.maxY
            )
        )

        path.addQuadCurve(
            to: CGPoint(
                x: rect.maxX - topCornerRadius,
                y: rect.maxY - bottomCornerRadius
            ),
            control: CGPoint(
                x: rect.maxX - topCornerRadius,
                y: rect.maxY
            )
        )

        path.addLine(
            to: CGPoint(
                x: rect.maxX - topCornerRadius,
                y: rect.minY + topCornerRadius
            )
        )

        path.addQuadCurve(
            to: CGPoint(
                x: rect.maxX,
                y: rect.minY
            ),
            control: CGPoint(
                x: rect.maxX - topCornerRadius,
                y: rect.minY
            )
        )

        path.addLine(
            to: CGPoint(
                x: rect.minX,
                y: rect.minY
            )
        )

        return path
    }

    private func leftEdgePath(in rect: CGRect) -> Path {
        // Clamp radii so the path never self-intersects on compact closed sizes
        let outer = min(topCornerRadius, rect.height / 4, rect.width / 2)
        let inner = min(
            bottomCornerRadius,
            max(0, (rect.height - 2 * outer) / 2),
            max(0, rect.width - outer)
        )

        var path = Path()

        // Flat edge flush against the left screen boundary
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))

        path.addQuadCurve(
            to: CGPoint(x: rect.minX + outer, y: rect.minY + outer),
            control: CGPoint(x: rect.minX, y: rect.minY + outer)
        )

        path.addLine(to: CGPoint(x: rect.maxX - inner, y: rect.minY + outer))

        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + outer + inner),
            control: CGPoint(x: rect.maxX, y: rect.minY + outer)
        )

        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - outer - inner))

        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - inner, y: rect.maxY - outer),
            control: CGPoint(x: rect.maxX, y: rect.maxY - outer)
        )

        path.addLine(to: CGPoint(x: rect.minX + outer, y: rect.maxY - outer))

        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY),
            control: CGPoint(x: rect.minX, y: rect.maxY - outer)
        )

        path.closeSubpath()
        return path
    }

    private func rightEdgePath(in rect: CGRect) -> Path {
        // Clamp radii so the path never self-intersects on compact closed sizes
        let outer = min(topCornerRadius, rect.height / 4, rect.width / 2)
        let inner = min(
            bottomCornerRadius,
            max(0, (rect.height - 2 * outer) / 2),
            max(0, rect.width - outer)
        )

        var path = Path()

        // Flat edge flush against the right screen boundary
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))

        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - outer, y: rect.minY + outer),
            control: CGPoint(x: rect.maxX, y: rect.minY + outer)
        )

        path.addLine(to: CGPoint(x: rect.minX + inner, y: rect.minY + outer))

        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.minY + outer + inner),
            control: CGPoint(x: rect.minX, y: rect.minY + outer)
        )

        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - outer - inner))

        path.addQuadCurve(
            to: CGPoint(x: rect.minX + inner, y: rect.maxY - outer),
            control: CGPoint(x: rect.minX, y: rect.maxY - outer)
        )

        path.addLine(to: CGPoint(x: rect.maxX - outer, y: rect.maxY - outer))

        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY - outer)
        )

        path.closeSubpath()
        return path
    }
}

#Preview {
    NotchShape(topCornerRadius: 6, bottomCornerRadius: 14)
        .frame(width: 200, height: 32)
        .padding(10)
}
