//
//  BoringNotchWindow.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 06/08/24.
//

import Cocoa
import SwiftUI

protocol NotchDraggableWindow: NSPanel {
    var onWindowDragBegan: ((NSPanel, CGPoint) -> Void)? { get set }
    var onWindowDragMoved: ((NSPanel, CGPoint) -> Void)? { get set }
    var onWindowDragEnded: ((NSPanel, CGPoint) -> Void)? { get set }
    var onSidePointerDown: (() -> Void)? { get set }
    var onSidePointerUpWithoutDrag: (() -> Void)? { get set }
    var onSideClick: (() -> Void)? { get set }
    var shouldDirectDragAtPoint: ((NSPoint, NSPanel) -> Bool)? { get set }
    func performWindowDrag(with event: NSEvent)
}

final class NotchWindowDragController {
    var onWindowDragBegan: ((NSPanel, CGPoint) -> Void)?
    var onWindowDragMoved: ((NSPanel, CGPoint) -> Void)?
    var onWindowDragEnded: ((NSPanel, CGPoint) -> Void)?
    var onSidePointerDown: (() -> Void)?
    var onSidePointerUpWithoutDrag: (() -> Void)?
    var onSideClick: (() -> Void)?
    var shouldDirectDragAtPoint: ((NSPoint, NSPanel) -> Bool)?

    func handleDragEventIfNeeded(_ event: NSEvent, on window: NSPanel) -> Bool {
        guard event.type == .leftMouseDown else {
            return false
        }

        // Option-drag always works anywhere on the notch (top, left, or right).
        if event.modifierFlags.contains(.option) {
            onSidePointerDown?()
            performWindowDrag(
                with: event,
                on: window,
                threshold: LiquidDragConfig.dragStartThreshold,
                notifySideUp: true,
                onClick: nil
            )
            return true
        }

        // On side-docked notch, any press-and-drag from a non-interactive area works without Option.
        if shouldDirectDragAtPoint?(event.locationInWindow, window) == true {
            onSidePointerDown?()
            performWindowDrag(
                with: event,
                on: window,
                threshold: LiquidDragConfig.dragStartThreshold,
                notifySideUp: true,
                onClick: onSideClick
            )
            return true
        }

        return false
    }

    func performWindowDrag(
        with event: NSEvent,
        on window: NSPanel,
        threshold: CGFloat = LiquidDragConfig.dragStartThreshold,
        notifySideUp: Bool = false,
        onClick: (() -> Void)? = nil
    ) {
        let startMouse = NSEvent.mouseLocation
        var hasStarted = false

        window.trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: .infinity, mode: .eventTracking) { trackedEvent, stop in
            guard let trackedEvent = trackedEvent else {
                stop.pointee = true
                return
            }

            let currentMouse = NSEvent.mouseLocation
            let dx = currentMouse.x - startMouse.x
            let dy = currentMouse.y - startMouse.y

            switch trackedEvent.type {
            case .leftMouseDragged:
                // Start the liquid effect only after moving > 4pt so clicks/Option-clicks never hide the notch.
                if !hasStarted && hypot(dx, dy) > threshold {
                    hasStarted = true
                    NSCursor.closedHand.push()
                    self.onWindowDragBegan?(window, currentMouse)
                }
                if hasStarted {
                    self.onWindowDragMoved?(window, currentMouse)
                }
            case .leftMouseUp:
                stop.pointee = true
            default:
                break
            }
        }

        if hasStarted {
            NSCursor.pop()
            onWindowDragEnded?(window, NSEvent.mouseLocation)
        } else {
            if notifySideUp {
                onSidePointerUpWithoutDrag?()
            }
            onClick?()
        }
    }
}

/// Dedicated drag handle view that lets users drag the notch window without holding Option.
struct NotchWindowDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DragHandleNSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragHandleNSView: NSView {
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }

        override func mouseDown(with event: NSEvent) {
            if let draggableWindow = window as? NotchDraggableWindow {
                draggableWindow.performWindowDrag(with: event)
            } else {
                super.mouseDown(with: event)
            }
        }
    }
}

class BoringNotchWindow: NSPanel, NotchDraggableWindow {
    private let dragController = NotchWindowDragController()

    var onWindowDragBegan: ((NSPanel, CGPoint) -> Void)? {
        get { dragController.onWindowDragBegan }
        set { dragController.onWindowDragBegan = newValue }
    }

    var onWindowDragMoved: ((NSPanel, CGPoint) -> Void)? {
        get { dragController.onWindowDragMoved }
        set { dragController.onWindowDragMoved = newValue }
    }

    var onWindowDragEnded: ((NSPanel, CGPoint) -> Void)? {
        get { dragController.onWindowDragEnded }
        set { dragController.onWindowDragEnded = newValue }
    }

    var onSidePointerDown: (() -> Void)? {
        get { dragController.onSidePointerDown }
        set { dragController.onSidePointerDown = newValue }
    }

    var onSidePointerUpWithoutDrag: (() -> Void)? {
        get { dragController.onSidePointerUpWithoutDrag }
        set { dragController.onSidePointerUpWithoutDrag = newValue }
    }

    var onSideClick: (() -> Void)? {
        get { dragController.onSideClick }
        set { dragController.onSideClick = newValue }
    }

    var shouldDirectDragAtPoint: ((NSPoint, NSPanel) -> Bool)? {
        get { dragController.shouldDirectDragAtPoint }
        set { dragController.shouldDirectDragAtPoint = newValue }
    }

    func performWindowDrag(with event: NSEvent) {
        dragController.performWindowDrag(with: event, on: self)
    }

    override init(
        contentRect: NSRect,
        styleMask: NSWindow.StyleMask,
        backing: NSWindow.BackingStoreType,
        defer flag: Bool
    ) {
        super.init(
            contentRect: contentRect,
            styleMask: styleMask,
            backing: backing,
            defer: flag
        )
        
        isFloatingPanel = true
        isOpaque = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        backgroundColor = .clear
        isMovable = false
        isMovableByWindowBackground = false
        
        collectionBehavior = [
            .fullScreenAuxiliary,
            .stationary,
            .canJoinAllSpaces,
            .ignoresCycle,
        ]
        
        isReleasedWhenClosed = false
        level = .mainMenu + 3
        hasShadow = false
    }

    override func sendEvent(_ event: NSEvent) {
        if dragController.handleDragEventIfNeeded(event, on: self) {
            return
        }
        super.sendEvent(event)
    }
    
    override var canBecomeKey: Bool {
        false
    }
    
    override var canBecomeMain: Bool {
        false
    }
}
