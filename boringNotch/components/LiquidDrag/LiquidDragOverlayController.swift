//
//  LiquidDragOverlayController.swift
//  boringNotch
//
//  Manages the full-screen, click-through overlay panel, .common-mode animation ticker,
//  multi-display tracking, hysteresis magnet state machine, flicker-free handoff, and safety restore.
//

import AppKit
import SwiftUI

final class LiquidDragOverlayWindow: NSPanel {
    init(frame: NSRect) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        hidesOnDeactivate = false
        canHide = false
        worksWhenModal = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isMovable = false
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        level = .mainMenu + 4
        appearance = NSAppearance(named: .darkAqua)

        collectionBehavior = [
            .fullScreenAuxiliary,
            .stationary,
            .canJoinAllSpaces,
            .ignoresCycle,
        ]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class LiquidDragOverlayController {
    let model = LiquidDragModel()

    private var overlayWindow: LiquidDragOverlayWindow?
    private weak var hiddenDockedWindow: NSWindow?
    private var tickTimer: Timer?
    private var lastTickTime: CFTimeInterval = 0
    private var lastDragEventTime: CFTimeInterval = 0
    private var phaseElapsed: Double = 0
    private var currentCursorScreenPoint: CGPoint = .zero
    private var currentEdge: NotchDockEdge = .top
    private var isActiveDrag: Bool = false

    /// Release completion callback: `(targetScreen, targetEdge, targetOffset, wasLatched)`.
    private var onCommitRelease: ((NSScreen, NotchDockEdge, Double, Bool) -> Void)?
    /// Safety restore callback when a drag is interrupted unexpectedly.
    private var onRestoreDockedWindow: ((NSWindow?) -> Void)?

    private var sleepObserver: Any?
    private var resignObserver: Any?

    // Release interpolation snapshot
    private var releaseStartOrbCenter: CGPoint = .zero
    private var releaseStartMorph: CGFloat = 1
    private var releaseStartProximity: CGFloat = 0
    private var releaseDuration: Double = LiquidDragConfig.releaseMorphDuration
    private var releaseTargetScreen: NSScreen?

    init() {
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.forceCancelAndRestore()
            }
        }

        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                if self?.isActiveDrag == true && (NSEvent.pressedMouseButtons & 1) == 0 {
                    self?.forceCancelAndRestore()
                }
            }
        }
    }

    deinit {
        if let obs = sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        if let obs = resignObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    // MARK: - Drag Lifecycle

    func beginDrag(
        dockedWindow: NSWindow,
        startNotchScreenRect: NSRect,
        initialEdge: NotchDockEdge,
        initialCursor: CGPoint,
        hasActiveMusic: Bool,
        onCommitRelease: @escaping (NSScreen, NotchDockEdge, Double, Bool) -> Void,
        onRestoreDockedWindow: @escaping (NSWindow?) -> Void
    ) {
        // Guarantee no stale drag state remains
        forceCancelAndRestore()

        guard let screen = screenContaining(point: initialCursor)
            ?? dockedWindow.screen
            ?? NSScreen.main else {
            return
        }

        self.hiddenDockedWindow = dockedWindow
        self.onCommitRelease = onCommitRelease
        self.onRestoreDockedWindow = onRestoreDockedWindow
        self.currentEdge = initialEdge
        self.currentCursorScreenPoint = initialCursor
        self.isActiveDrag = true
        self.phaseElapsed = 0
        self.lastTickTime = CACurrentMediaTime()
        self.lastDragEventTime = self.lastTickTime

        model.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        model.hasActiveMusic = hasActiveMusic
        model.dragStartedEdge = initialEdge
        model.activeScreenFrame = screen.frame
        model.activeVisibleFrame = screen.visibleFrame
        model.startLocalRect = model.localRect(fromScreen: startNotchScreenRect)
        model.targetLocalRect = model.startLocalRect
        model.orbLocalCenter = model.clampedLocalCenter(model.localPoint(fromScreen: initialCursor))
        model.morphProgress = 0
        model.latchProximity = 0
        model.neckRetractFactor = 1

        let bounds = LiquidDragEdgeBounds(screen: screen)
        let startOrbCenterScreen = CGPoint(
            x: startNotchScreenRect.midX,
            y: startNotchScreenRect.midY
        )
        let initialTopDistance = bounds.distanceToEdge(
            .top,
            orbCenter: startOrbCenterScreen,
            orbRadius: LiquidDragConfig.orbRadius
        )
        model.topMagnetArmed = initialTopDistance > LiquidDragConfig.topArmDistance
        model.phase = .grabbing

        // Flicker-free handoff: configure, lay out, and render overlay ABOVE docked window FIRST,
        // then hide the docked window so there is never an invisible frame.
        let overlay = ensureOverlayWindow(for: screen)
        overlay.setFrame(screen.frame, display: true)
        overlay.sharingType = dockedWindow.sharingType
        overlay.level = NSWindow.Level(rawValue: dockedWindow.level.rawValue + 1)
        overlay.alphaValue = 1
        overlay.order(.above, relativeTo: dockedWindow.windowNumber)
        overlay.orderFrontRegardless()
        overlay.contentView?.needsLayout = true
        overlay.contentView?.layoutSubtreeIfNeeded()
        overlay.display()
        CATransaction.flush()

        dockedWindow.alphaValue = 0

        startTicker()
    }

    func updateDrag(cursor: CGPoint) {
        guard isActiveDrag, !model.phase.isReleasing else { return }
        lastDragEventTime = CACurrentMediaTime()
        currentCursorScreenPoint = cursor

        if let newScreen = screenContaining(point: cursor),
           newScreen.frame != model.activeScreenFrame {
            switchToScreen(newScreen)
        }

        // Orb tracks cursor directly with ZERO lag
        model.orbLocalCenter = model.clampedLocalCenter(model.localPoint(fromScreen: cursor))
        evaluateEdgeMagnets()
    }

    func endDrag(cursor: CGPoint, resolveFallbackTarget: (NSScreen, CGPoint) -> (edge: NotchDockEdge, offset: Double, targetRect: NSRect)) {
        guard isActiveDrag else { return }
        isActiveDrag = false
        currentCursorScreenPoint = cursor

        guard let screen = screenContaining(point: cursor)
            ?? NSScreen.screens.first(where: { $0.frame == model.activeScreenFrame })
            ?? NSScreen.main else {
            forceCancelAndRestore()
            return
        }

        if screen.frame != model.activeScreenFrame {
            switchToScreen(screen)
        }

        model.orbLocalCenter = model.clampedLocalCenter(model.localPoint(fromScreen: cursor))
        releaseStartOrbCenter = model.orbLocalCenter
        releaseStartMorph = model.morphProgress
        releaseStartProximity = model.latchProximity
        releaseTargetScreen = screen
        phaseElapsed = 0

        let bounds = LiquidDragEdgeBounds(screen: screen)
        let cursorScreenOrbCenter = CGPoint(
            x: model.activeScreenFrame.minX + model.orbLocalCenter.x,
            y: model.activeScreenFrame.maxY - model.orbLocalCenter.y
        )

        if case .latched(let latchedEdge) = model.phase {
            let targetWinSize = boringNotchWindowSize(for: latchedEdge)
            let offset = bounds.normalizedOffset(
                for: latchedEdge,
                orbCenter: cursorScreenOrbCenter,
                targetWindowSize: targetWinSize
            )
            let targetWinFrame = NotchDockGeometry.frame(
                for: latchedEdge,
                offset: offset,
                windowSize: targetWinSize,
                on: screen
            )
            let estimatedNotchRect = approxDockedRect(edge: latchedEdge, windowFrame: targetWinFrame, screen: screen)
            model.targetLocalRect = model.localRect(fromScreen: estimatedNotchRect)
            releaseDuration = LiquidDragConfig.releaseMorphDuration
            model.phase = .releasingToDock(edge: latchedEdge, offset: offset)
        } else {
            let fallback = resolveFallbackTarget(screen, cursorScreenOrbCenter)
            model.targetLocalRect = model.localRect(fromScreen: fallback.targetRect)
            model.latchProximity = 0
            model.neckRetractFactor = 0
            releaseDuration = LiquidDragConfig.unlatchedSnapDuration
            model.phase = .releasingFallback(edge: fallback.edge, offset: fallback.offset)
        }

        startTicker()
    }

    /// Always restores the docked window and stops the animation ticker (display change, sleep, lost mouse-up).
    func forceCancelAndRestore() {
        stopTicker()
        isActiveDrag = false

        let windowToRestore = hiddenDockedWindow
        hiddenDockedWindow = nil
        onCommitRelease = nil
        let restoreHandler = onRestoreDockedWindow
        onRestoreDockedWindow = nil
        releaseTargetScreen = nil

        // Restore docked window FIRST before tearing down overlay.
        if let windowToRestore = windowToRestore {
            windowToRestore.alphaValue = 1
            windowToRestore.displayIfNeeded()
        }
        restoreHandler?(windowToRestore)

        overlayWindow?.orderOut(nil)
        model.reset()
    }

    // MARK: - Multi-Display Switching

    private func switchToScreen(_ screen: NSScreen) {
        model.activeScreenFrame = screen.frame
        model.activeVisibleFrame = screen.visibleFrame
        overlayWindow?.setFrame(screen.frame, display: true)
        model.topMagnetArmed = false
        if case .latched = model.phase { model.phase = .floating }
        if case .sensing = model.phase { model.phase = .floating }
        model.latchProximity = 0
    }

    private func screenContaining(point: CGPoint) -> NSScreen? {
        NSScreen.screens.first(where: { $0.frame.contains(point) })
    }

    // MARK: - Magnet Arming & Hysteresis (Top, Left, Right Only; Never Bottom)

    private func evaluateEdgeMagnets() {
        guard !model.phase.isReleasing else { return }

        let orbCenter = model.orbLocalCenter
        let r = LiquidDragConfig.orbRadius

        let topDist = max(0, (orbCenter.y - r) - model.localEdgeCoordinate(for: .top))
        let leftDist = max(0, (orbCenter.x - r) - model.localEdgeCoordinate(for: .left))
        let rightDist = max(0, model.localEdgeCoordinate(for: .right) - (orbCenter.x + r))

        // Arm the top magnet only after the orb moves > 70pt away from the top edge.
        if !model.topMagnetArmed && topDist > LiquidDragConfig.topArmDistance {
            model.topMagnetArmed = true
        }

        // Explicitly EXCLUDE bottom edge.
        var candidates: [(NotchDockEdge, CGFloat)] = [
            (.left, leftDist),
            (.right, rightDist),
        ]
        if model.topMagnetArmed {
            candidates.append((.top, topDist))
        }

        guard let nearest = candidates.min(by: { $0.1 < $1.1 }) else { return }
        let nearestEdge = nearest.0
        let nearestDist = nearest.1

        func distance(to edge: NotchDockEdge) -> CGFloat {
            switch edge {
            case .top: return topDist
            case .left: return leftDist
            case .right: return rightDist
            }
        }

        switch model.phase {
        case .grabbing:
            // Stay in grabbing until morph finishes; ticker transitions into floating/sensing/latched.
            break

        case .latched(let currentLatched):
            let currentDist = distance(to: currentLatched)
            let canStay = (currentLatched != .top || model.topMagnetArmed)
                && currentDist <= LiquidDragConfig.latchExitThreshold

            if nearestEdge != currentLatched && nearestDist <= LiquidDragConfig.latchThreshold && nearestDist < currentDist {
                model.phase = .latched(edge: nearestEdge)
                updateLatchProximity(distance: nearestDist)
            } else if canStay {
                updateLatchProximity(distance: currentDist)
            } else if currentDist <= LiquidDragConfig.senseExitThreshold && (currentLatched != .top || model.topMagnetArmed) {
                model.phase = .sensing(edge: currentLatched)
                model.latchProximity = 0
                model.activeEdgeDistance = currentDist
            } else {
                model.phase = .floating
                model.latchProximity = 0
                model.activeEdgeDistance = nearestDist
            }

        case .sensing(let currentSensed):
            let currentDist = distance(to: currentSensed)
            if nearestDist <= LiquidDragConfig.latchThreshold {
                model.phase = .latched(edge: nearestEdge)
                updateLatchProximity(distance: nearestDist)
            } else if currentDist <= LiquidDragConfig.senseExitThreshold && (currentSensed != .top || model.topMagnetArmed) {
                model.phase = .sensing(edge: currentSensed)
                model.activeEdgeDistance = currentDist
            } else if nearestDist <= LiquidDragConfig.senseThreshold {
                model.phase = .sensing(edge: nearestEdge)
                model.activeEdgeDistance = nearestDist
            } else {
                model.phase = .floating
                model.latchProximity = 0
                model.activeEdgeDistance = nearestDist
            }

        case .floating:
            if nearestDist <= LiquidDragConfig.latchThreshold {
                model.phase = .latched(edge: nearestEdge)
                updateLatchProximity(distance: nearestDist)
            } else if nearestDist <= LiquidDragConfig.senseThreshold {
                model.phase = .sensing(edge: nearestEdge)
                model.latchProximity = 0
                model.activeEdgeDistance = nearestDist
            } else {
                model.latchProximity = 0
                model.activeEdgeDistance = nearestDist
            }

        case .idle, .releasingToDock, .releasingFallback:
            break
        }
    }

    private func updateLatchProximity(distance: CGFloat) {
        model.activeEdgeDistance = distance
        let normalized = 1.0 - min(max(distance / LiquidDragConfig.latchThreshold, 0), 1)
        model.latchProximity = normalized
        model.neckRetractFactor = 1.0
    }

    // MARK: - Ticker (.common RunLoop Modes so it runs inside trackEvents!)

    private func startTicker() {
        stopTicker()
        lastTickTime = CACurrentMediaTime()

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func stopTicker() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(max(now - lastTickTime, 0), 0.05)
        lastTickTime = now
        phaseElapsed += dt

        // Safety: if a lost mouse-up occurred during an active drag, restore gracefully.
        // Allow brief gaps for trackpad Three-Finger Drag where pressedMouseButtons may report 0.
        if isActiveDrag && (NSEvent.pressedMouseButtons & 1) == 0 && (now - lastDragEventTime) > 0.35 {
            forceCancelAndRestore()
            return
        }

        switch model.phase {
        case .idle:
            stopTicker()

        case .grabbing:
            let duration = max(0.01, LiquidDragConfig.grabMorphDuration)
            let progress = min(1.0, phaseElapsed / duration)
            let eased = easeOutCubic(progress)
            model.morphProgress = CGFloat(eased)

            if progress >= 1.0 {
                model.morphProgress = 1.0
                model.phase = .floating
                evaluateEdgeMagnets()
            }

        case .floating, .sensing, .latched:
            // Orb tracks cursor directly; keep magnets evaluated even while held still.
            evaluateEdgeMagnets()

        case .releasingToDock(let edge, let offset):
            let duration = max(0.05, releaseDuration)
            let raw = min(1.0, phaseElapsed / duration)
            let eased = CGFloat(easeOutCubic(raw))

            let targetCenter = CGPoint(x: model.targetLocalRect.midX, y: model.targetLocalRect.midY)
            model.orbLocalCenter = CGPoint(
                x: releaseStartOrbCenter.x + (targetCenter.x - releaseStartOrbCenter.x) * eased,
                y: releaseStartOrbCenter.y + (targetCenter.y - releaseStartOrbCenter.y) * eased
            )
            model.morphProgress = releaseStartMorph * (1 - eased)
            model.neckRetractFactor = max(0, 1 - eased * 1.45)
            model.latchProximity = releaseStartProximity * (1 - eased)

            if raw >= 1.0 {
                finishRelease(edge: edge, offset: offset, wasLatched: true)
            }

        case .releasingFallback(let edge, let offset):
            let duration = max(0.05, releaseDuration)
            let raw = min(1.0, phaseElapsed / duration)
            let eased = CGFloat(easeOutCubic(raw))

            let targetCenter = CGPoint(x: model.targetLocalRect.midX, y: model.targetLocalRect.midY)
            model.orbLocalCenter = CGPoint(
                x: releaseStartOrbCenter.x + (targetCenter.x - releaseStartOrbCenter.x) * eased,
                y: releaseStartOrbCenter.y + (targetCenter.y - releaseStartOrbCenter.y) * eased
            )
            model.morphProgress = releaseStartMorph * (1 - eased)

            if raw >= 1.0 {
                finishRelease(edge: edge, offset: offset, wasLatched: false)
            }
        }
    }

    private func finishRelease(edge: NotchDockEdge, offset: Double, wasLatched: Bool) {
        stopTicker()

        let screen = releaseTargetScreen
            ?? NSScreen.screens.first(where: { $0.frame == model.activeScreenFrame })
            ?? NSScreen.main
        let commitHandler = onCommitRelease
        let windowToRestore = hiddenDockedWindow

        hiddenDockedWindow = nil
        onCommitRelease = nil
        onRestoreDockedWindow = nil
        releaseTargetScreen = nil

        // Flicker-free handoff: commit & restore docked window BEFORE removing overlay.
        if let screen = screen {
            commitHandler?(screen, edge, offset, wasLatched)
        }
        if let windowToRestore = windowToRestore {
            windowToRestore.alphaValue = 1
            windowToRestore.displayIfNeeded()
        }

        overlayWindow?.orderOut(nil)
        model.reset()
    }

    private func easeOutCubic(_ t: Double) -> Double {
        let clamped = min(max(t, 0), 1)
        let inv = 1 - clamped
        return 1 - inv * inv * inv
    }

    private func approxDockedRect(edge: NotchDockEdge, windowFrame: NSRect, screen: NSScreen) -> NSRect {
        switch edge {
        case .top:
            let topSize = LiquidDragConfig.effectiveTopSmallSize(screen: screen)
            return NSRect(
                x: windowFrame.midX - topSize.width / 2,
                y: windowFrame.maxY - topSize.height,
                width: topSize.width,
                height: topSize.height
            )
        case .left:
            let sideSize = LiquidDragConfig.scaledPanelSize(for: .docked)
            return NSRect(
                x: windowFrame.minX + LiquidDragConfig.sideEdgeGap,
                y: windowFrame.midY - sideSize.height / 2,
                width: sideSize.width,
                height: sideSize.height
            )
        case .right:
            let sideSize = LiquidDragConfig.scaledPanelSize(for: .docked)
            return NSRect(
                x: windowFrame.maxX - LiquidDragConfig.sideEdgeGap - sideSize.width,
                y: windowFrame.midY - sideSize.height / 2,
                width: sideSize.width,
                height: sideSize.height
            )
        }
    }

    // MARK: - Overlay Window Management

    private func ensureOverlayWindow(for screen: NSScreen) -> LiquidDragOverlayWindow {
        if let existing = overlayWindow {
            return existing
        }

        let window = LiquidDragOverlayWindow(frame: screen.frame)
        let hostingView = NSHostingView(rootView: LiquidDragOverlayView(model: model))
        hostingView.sizingOptions = []
        window.contentView = hostingView
        overlayWindow = window
        return window
    }
}
