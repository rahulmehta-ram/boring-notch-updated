//
//  BoringNotchSkyLightWindow.swift
//  boringNotch
//
//  Created by Alexander on 2025-10-20.
//

import Cocoa
import SkyLightWindow
import Defaults
import Combine

extension SkyLightOperator {
    func undelegateWindow(_ window: NSWindow) {
        typealias F_SLSRemoveWindowsFromSpaces = @convention(c) (Int32, CFArray, CFArray) -> Int32
        
        let handler = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_NOW)
        guard let SLSRemoveWindowsFromSpaces = unsafeBitCast(
            dlsym(handler, "SLSRemoveWindowsFromSpaces"),
            to: F_SLSRemoveWindowsFromSpaces?.self
        ) else {
            return
        }
        
        // Remove the window from the SkyLight space
        _ = SLSRemoveWindowsFromSpaces(
            connection,
            [window.windowNumber] as CFArray,
            [space] as CFArray
        )
    }
}

class BoringNotchSkyLightWindow: NSPanel, NotchDraggableWindow {
    private var isSkyLightEnabled: Bool = false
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
        
        configureWindow()
        setupObservers()
    }
    
    private func configureWindow() {
        isFloatingPanel = true
        isOpaque = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        backgroundColor = .clear
        isMovable = false
        isMovableByWindowBackground = false
        level = .mainMenu + 3
        hasShadow = false
        isReleasedWhenClosed = false
        
        // Force dark appearance regardless of system setting
        appearance = NSAppearance(named: .darkAqua)
        
        collectionBehavior = [
            .fullScreenAuxiliary,
            .stationary,
            .canJoinAllSpaces,
            .ignoresCycle,
        ]
        
        // Apply initial sharing type setting
        updateSharingType()
    }

    override func sendEvent(_ event: NSEvent) {
        if dragController.handleDragEventIfNeeded(event, on: self) {
            return
        }
        super.sendEvent(event)
    }
    
    private func setupObservers() {
        // Listen for changes to the hideFromScreenRecording setting
        Defaults.publisher(.hideFromScreenRecording)
            .sink { [weak self] _ in
                self?.updateSharingType()
            }
            .store(in: &observers)
    }
    
    private func updateSharingType() {
        if Defaults[.hideFromScreenRecording] {
            sharingType = .none
        } else {
            sharingType = .readWrite
        }
    }
    
    func enableSkyLight() {
        if !isSkyLightEnabled {
            SkyLightOperator.shared.delegateWindow(self)
            isSkyLightEnabled = true
        }
    }
    
    func disableSkyLight() {
        if isSkyLightEnabled {
            SkyLightOperator.shared.undelegateWindow(self)
            isSkyLightEnabled = false
        }
    }
    
    private var observers: Set<AnyCancellable> = []
    
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
