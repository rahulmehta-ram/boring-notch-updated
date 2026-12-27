//
//  ContentView.swift
//  boringNotchApp
//
//  Created by Harsh Vardhan Goswami  on 02/08/24
//  Modified by Richard Kunkli on 24/08/2024.
//

import AVFoundation
import Combine
import Defaults
import KeyboardShortcuts
import SwiftUI
import SwiftUIIntrospect

@MainActor
struct ContentView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var webcamManager = WebcamManager.shared

    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var brightnessManager = BrightnessManager.shared
    @ObservedObject var volumeManager = VolumeManager.shared
    @State private var hoverTask: Task<Void, Never>?
    @State private var isHovering: Bool = false
    @State private var anyDropDebounceTask: Task<Void, Never>?

    @State private var gestureProgress: CGFloat = .zero

    @State private var haptics: Bool = false

    @Namespace var albumArtNamespace

    @Default(.useMusicVisualizer) var useMusicVisualizer

    @Default(.showNotHumanFace) var showNotHumanFace

    // Shared interactive spring for movement/resizing to avoid conflicting animations
    private let animationSpring = Animation.interactiveSpring(response: 0.38, dampingFraction: 0.8, blendDuration: 0)

    private let extendedHoverPadding: CGFloat = 30
    private let zeroHeightHoverPadding: CGFloat = 10

    @Default(.showCalendar) var showCalendar

    private var dockEdge: NotchDockEdge {
        coordinator.dockEdge
    }

    private var isVertical: Bool {
        dockEdge.isVertical
    }

    private var activeWindowSize: CGSize {
        boringNotchWindowSize(for: dockEdge)
    }

    private var openPanelSize: CGSize {
        openNotchPanelSize(
            for: dockEdge,
            currentView: coordinator.currentView,
            showCalendar: showCalendar,
            showCamera: Defaults[.showMirror] && webcamManager.cameraAvailable && vm.isCameraExpanded
        )
    }

    private var topCornerRadius: CGFloat {
        ((vm.notchState == .open) && Defaults[.cornerRadiusScaling])
            ? cornerRadiusInsets.opened.top
            : cornerRadiusInsets.closed.top
    }

    private var bottomCornerRadius: CGFloat {
        ((vm.notchState == .open) && Defaults[.cornerRadiusScaling])
            ? cornerRadiusInsets.opened.bottom
            : cornerRadiusInsets.closed.bottom
    }

    private var currentNotchShape: NotchShape {
        NotchShape(
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: bottomCornerRadius,
            edge: dockEdge
        )
    }

    private var sideNotchShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: vm.notchState == .open
                ? LiquidDragConfig.sideCapsuleOpenCornerRadius
                : LiquidDragConfig.sideCapsuleCornerRadius,
            style: .continuous
        )
    }

    private var dockedSeamAlignment: Alignment {
        dockEdge.contentAlignment
    }

    @ViewBuilder
    private func applyNotchClip<V: View>(_ view: V) -> some View {
        if isVertical {
            view
                .clipShape(sideNotchShape)
                .overlay {
                    sideNotchShape
                        .stroke(LiquidDragConfig.rimHighlightColor, lineWidth: LiquidDragConfig.rimLineWidth)
                }
        } else {
            view.clipShape(currentNotchShape)
        }
    }

    private var computedChinWidth: CGFloat {
        var chinWidth: CGFloat = vm.closedNotchSize.width

        if coordinator.expandingView.type == .battery && coordinator.expandingView.show
            && vm.notchState == .closed && Defaults[.showPowerStatusNotifications]
        {
            chinWidth = 640
        } else if (!coordinator.expandingView.show || coordinator.expandingView.type == .music)
            && vm.notchState == .closed && (musicManager.isPlaying || !musicManager.isPlayerIdle)
            && coordinator.musicLiveActivityEnabled && !vm.hideOnClosed
        {
            chinWidth += (2 * max(0, vm.effectiveClosedNotchHeight - 12) + 20)
        } else if !coordinator.expandingView.show && vm.notchState == .closed
            && (!musicManager.isPlaying && musicManager.isPlayerIdle) && Defaults[.showNotHumanFace]
            && !vm.hideOnClosed
        {
            chinWidth += (2 * max(0, vm.effectiveClosedNotchHeight - 12) + 20)
        }

        return chinWidth
    }

    var body: some View {
        if isVertical {
            SideNotchView(edge: dockEdge)
                .environmentObject(vm)
        } else {
            TopNotchView()
                .environmentObject(vm)
        }
    }

    @ViewBuilder
    private var topNotchBody: some View {
        // Calculate scale based on gesture progress only
        let gestureScale: CGFloat = {
            guard gestureProgress != 0 else { return 1.0 }
            let scaleFactor = 1.0 + gestureProgress * 0.01
            return max(0.6, scaleFactor)
        }()
        
        ZStack(alignment: dockEdge.contentAlignment) {
            VStack(spacing: 0) {
                let rawMainLayout = NotchLayout()
                    .frame(alignment: dockEdge.contentAlignment)
                    .padding(
                        dockEdge == .top ? .horizontal : .vertical,
                        vm.notchState == .open
                            ? Defaults[.cornerRadiusScaling]
                                ? cornerRadiusInsets.opened.top
                                : cornerRadiusInsets.opened.bottom
                            : (dockEdge == .top ? cornerRadiusInsets.closed.bottom : 8)
                    )
                    .padding(
                        dockEdge == .top ? [.horizontal, .bottom]
                        : dockEdge == .left ? [.vertical, .trailing]
                        : [.vertical, .leading],
                        vm.notchState == .open ? 12 : (dockEdge == .top ? 0 : 8)
                    )
                    .background(isVertical ? LiquidDragConfig.matteFillColor : .black)

                let mainLayout = applyNotchClip(rawMainLayout)
                    .overlay(alignment: dockedSeamAlignment) {
                        if dockEdge == .top {
                            Rectangle()
                                .fill(.black)
                                .frame(height: 1)
                                .padding(.horizontal, topCornerRadius)
                        }
                    }
                    .shadow(
                        color: isVertical
                            ? LiquidDragConfig.shadowColor
                            : (((vm.notchState == .open || isHovering) && Defaults[.enableShadow])
                                ? .black.opacity(0.7) : .clear),
                        radius: isVertical ? LiquidDragConfig.shadowRadius : (Defaults[.cornerRadiusScaling] ? 6 : 4),
                        x: 0,
                        y: isVertical ? LiquidDragConfig.shadowYOffset : 0
                    )
                    .padding(
                        .bottom,
                        dockEdge == .top && vm.effectiveClosedNotchHeight == 0 ? 10 : 0
                    )
                
                mainLayout
                    .frame(
                        width: vm.notchState == .open ? (isVertical ? openPanelSize.width : nil) : nil,
                        height: vm.notchState == .open ? openPanelSize.height : nil,
                        alignment: dockEdge.contentAlignment
                    )
                    .conditionalModifier(true) { view in
                        let openAnimation = Animation.spring(response: 0.42, dampingFraction: 0.8, blendDuration: 0)
                        let closeAnimation = Animation.spring(response: 0.45, dampingFraction: 1.0, blendDuration: 0)
                        
                        return view
                            .animation(vm.notchState == .open ? openAnimation : closeAnimation, value: vm.notchState)
                            .animation(.smooth, value: gestureProgress)
                    }
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        handleHover(hovering)
                    }
                    .onTapGesture {
                        doOpen()
                    }
                    .conditionalModifier(Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .down) { translation, phase in
                                handleDownGesture(translation: translation, phase: phase)
                            }
                    }
                    .conditionalModifier(Defaults[.closeGestureEnabled] && Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .up) { translation, phase in
                                handleUpGesture(translation: translation, phase: phase)
                            }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .sharingDidFinish)) { _ in
                        if vm.notchState == .open && !isHovering && !vm.isBatteryPopoverActive {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if self.vm.notchState == .open && !self.isHovering && !self.vm.isBatteryPopoverActive && !SharingStateManager.shared.preventNotchClose {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .onChange(of: vm.notchState) { _, newState in
                        if newState == .closed && isHovering {
                            withAnimation {
                                isHovering = false
                            }
                        }
                    }
                    .onChange(of: vm.isBatteryPopoverActive) {
                        if !vm.isBatteryPopoverActive && !isHovering && vm.notchState == .open && !SharingStateManager.shared.preventNotchClose {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if !self.vm.isBatteryPopoverActive && !self.isHovering && self.vm.notchState == .open && !SharingStateManager.shared.preventNotchClose {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .sensoryFeedback(.alignment, trigger: haptics)
                    .contextMenu {
                        Button("Settings") {
                            DispatchQueue.main.async {
                                SettingsWindowController.shared.showWindow()
                            }
                        }
                        .keyboardShortcut(KeyEquivalent(","), modifiers: .command)

                        Menu("Dock Edge") {
                            ForEach(NotchDockEdge.allCases) { edge in
                                Button {
                                    coordinator.setDockPosition(edge: edge, offset: 0.5)
                                } label: {
                                    if dockEdge == edge {
                                        Label(edge.displayName, systemImage: "checkmark")
                                    } else {
                                        Text(edge.displayName)
                                    }
                                }
                            }
                        }
                        //                    Button("Edit") { // Doesnt work....
                        //                        let dn = DynamicNotch(content: EditPanelView())
                        //                        dn.toggle()
                        //                    }
                        //                    .keyboardShortcut("E", modifiers: .command)
                    }
                if dockEdge == .top && vm.chinHeight > 0 {
                    Rectangle()
                        .fill(Color.black.opacity(0.01))
                        .frame(width: computedChinWidth, height: vm.chinHeight)
                }
            }
        }
        .padding(.bottom, dockEdge == .top ? 8 : 0)
        .padding(.leading, dockEdge == .left ? LiquidDragConfig.sideEdgeGap : (dockEdge == .right ? 8 : 0))
        .padding(.trailing, dockEdge == .right ? LiquidDragConfig.sideEdgeGap : (dockEdge == .left ? 8 : 0))
        .frame(maxWidth: activeWindowSize.width, maxHeight: activeWindowSize.height, alignment: dockEdge.contentAlignment)
        .compositingGroup()
        .scaleEffect(
            x: gestureScale,
            y: gestureScale,
            anchor: dockEdge.anchorUnitPoint
        )
        .animation(.smooth, value: gestureProgress)
        .onChange(of: coordinator.currentView) { _, _ in
            vm.refreshOpenNotchSizeIfNeeded()
        }
        .onChange(of: showCalendar) { _, _ in
            vm.refreshOpenNotchSizeIfNeeded()
        }
        .onChange(of: vm.isCameraExpanded) { _, _ in
            vm.refreshOpenNotchSizeIfNeeded()
        }
        .background(dragDetector)
        .preferredColorScheme(.dark)
        .environmentObject(vm)
        .onChange(of: vm.anyDropZoneTargeting) { _, isTargeted in
            anyDropDebounceTask?.cancel()

            if isTargeted {
                if vm.notchState == .closed {
                    coordinator.currentView = .shelf
                    doOpen()
                }
                return
            }

            anyDropDebounceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }

                if vm.dropEvent {
                    vm.dropEvent = false
                    return
                }

                vm.dropEvent = false
                if !SharingStateManager.shared.preventNotchClose {
                    vm.close()
                }
            }
        }
    }

    @ViewBuilder
    func NotchLayout() -> some View {
        VStack(alignment: .leading) {
            VStack(alignment: .leading) {
                if coordinator.helloAnimationRunning {
                    Spacer()
                    HelloAnimation(onFinish: {
                        vm.closeHello()
                    }).frame(
                        width: getClosedNotchSize().width,
                        height: 80
                    )
                    .padding(.top, 40)
                    Spacer()
                } else {
                    if coordinator.expandingView.type == .battery && coordinator.expandingView.show
                        && vm.notchState == .closed && Defaults[.showPowerStatusNotifications]
                    {
                        let batteryLayout = isVertical
                            ? AnyLayout(VStackLayout(alignment: .center, spacing: 6))
                            : AnyLayout(HStackLayout(alignment: .center, spacing: 0))

                        batteryLayout {
                            HStack {
                                Text(batteryModel.statusText)
                                    .font(isVertical ? .caption : .subheadline)
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            }

                            if !isVertical {
                                Rectangle()
                                    .fill(.black)
                                    .frame(width: vm.closedNotchSize.width + 10)
                            }

                            HStack {
                                BoringBatteryView(
                                    batteryWidth: isVertical ? 26 : 30,
                                    isCharging: batteryModel.isCharging,
                                    isInLowPowerMode: batteryModel.isInLowPowerMode,
                                    isPluggedIn: batteryModel.isPluggedIn,
                                    levelBattery: batteryModel.levelBattery,
                                    isForNotification: true
                                )
                            }
                            .frame(width: isVertical ? nil : 76, alignment: isVertical ? .center : .trailing)
                        }
                        .frame(
                            width: isVertical ? 64 : nil,
                            height: isVertical ? nil : vm.effectiveClosedNotchHeight,
                            alignment: .center
                        )
                      } else if coordinator.sneakPeek.show && Defaults[.inlineHUD] && (coordinator.sneakPeek.type != .music) && (coordinator.sneakPeek.type != .battery) && vm.notchState == .closed {
                          InlineHUD(type: $coordinator.sneakPeek.type, value: $coordinator.sneakPeek.value, icon: $coordinator.sneakPeek.icon, hoverAnimation: $isHovering, gestureProgress: $gestureProgress)
                              .transition(.opacity)
                      } else if (!coordinator.expandingView.show || coordinator.expandingView.type == .music) && vm.notchState == .closed && (musicManager.isPlaying || !musicManager.isPlayerIdle) && coordinator.musicLiveActivityEnabled && !vm.hideOnClosed {
                          MusicLiveActivity()
                              .frame(alignment: .center)
                      } else if !coordinator.expandingView.show && vm.notchState == .closed && (!musicManager.isPlaying && musicManager.isPlayerIdle) && Defaults[.showNotHumanFace] && !vm.hideOnClosed  {
                          BoringFaceAnimation()
                       } else if vm.notchState == .open {
                           BoringHeader()
                               .frame(height: max(24, isVertical ? 28 : vm.effectiveClosedNotchHeight))
                               .opacity(gestureProgress != 0 ? 1.0 - min(abs(gestureProgress) * 0.1, 0.3) : 1.0)
                       } else if isVertical {
                           Capsule()
                               .fill(.white.opacity(0.32))
                               .frame(width: 4, height: 38)
                               .frame(width: 24, height: 64)
                       } else {
                           Rectangle().fill(.clear).frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight)
                       }

                      if coordinator.sneakPeek.show {
                          if (coordinator.sneakPeek.type != .music) && (coordinator.sneakPeek.type != .battery) && !Defaults[.inlineHUD] && vm.notchState == .closed {
                              SystemEventIndicatorModifier(
                                  eventType: $coordinator.sneakPeek.type,
                                  value: $coordinator.sneakPeek.value,
                                  icon: $coordinator.sneakPeek.icon,
                                  sendEventBack: { newVal in
                                      switch coordinator.sneakPeek.type {
                                      case .volume:
                                          VolumeManager.shared.setAbsolute(Float32(newVal))
                                      case .brightness:
                                          BrightnessManager.shared.setAbsolute(value: Float32(newVal))
                                      default:
                                          break
                                      }
                                  }
                              )
                              .padding(.bottom, 10)
                              .padding(.leading, 4)
                              .padding(.trailing, 8)
                          }
                          // Old sneak peek music
                          else if coordinator.sneakPeek.type == .music {
                              if vm.notchState == .closed && !vm.hideOnClosed && Defaults[.sneakPeekStyles] == .standard {
                                  HStack(alignment: .center) {
                                      Image(systemName: "music.note")
                                      GeometryReader { geo in
                                          MarqueeText(.constant(musicManager.songTitle + " - " + musicManager.artistName),  textColor: Defaults[.playerColorTinting] ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.6) : .gray, minDuration: 1, frameWidth: geo.size.width)
                                      }
                                  }
                                  .foregroundStyle(.gray)
                                  .frame(width: isVertical ? 180 : nil)
                                  .padding(.bottom, 10)
                              }
                          }
                      }
                  }
              }
              .conditionalModifier((coordinator.sneakPeek.show && (coordinator.sneakPeek.type == .music) && vm.notchState == .closed && !vm.hideOnClosed && Defaults[.sneakPeekStyles] == .standard) || (coordinator.sneakPeek.show && (coordinator.sneakPeek.type != .music) && (vm.notchState == .closed))) { view in
                  view
                      .fixedSize()
              }
              .zIndex(2)
            if vm.notchState == .open {
                VStack {
                    switch coordinator.currentView {
                    case .home:
                        NotchHomeView(albumArtNamespace: albumArtNamespace)
                    case .shelf:
                        ShelfView()
                    }
                }
                .transition(
                    .scale(scale: 0.85, anchor: dockEdge.anchorUnitPoint)
                    .combined(with: .move(edge: dockEdge.transitionEdge))
                    .combined(with: .opacity)
                    .animation(.smooth(duration: 0.35))
                )
                .zIndex(1)
                .allowsHitTesting(vm.notchState == .open)
                .opacity(gestureProgress != 0 ? 1.0 - min(abs(gestureProgress) * 0.1, 0.3) : 1.0)
            }
        }
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], delegate: GeneralDropTargetDelegate(isTargeted: $vm.generalDropTargeting))
    }

    @ViewBuilder
    func BoringFaceAnimation() -> some View {
        let faceLayout = isVertical
            ? AnyLayout(VStackLayout(alignment: .center, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 0))

        faceLayout {
            if isVertical {
                MinimalFaceFeatures()
                    .padding(.vertical, 6)
                    .frame(width: 36)
            } else {
                HStack {
                    Rectangle()
                        .fill(.clear)
                        .frame(
                            width: max(0, vm.effectiveClosedNotchHeight - 12),
                            height: max(0, vm.effectiveClosedNotchHeight - 12)
                        )
                    Rectangle()
                        .fill(.black)
                        .frame(width: vm.closedNotchSize.width - 20)
                    MinimalFaceFeatures()
                }
            }
        }
        .frame(
            height: isVertical ? nil : vm.effectiveClosedNotchHeight,
            alignment: .center
        )
    }

    @ViewBuilder
    func MusicLiveActivity() -> some View {
        let compactLayout = isVertical
            ? AnyLayout(VStackLayout(alignment: .center, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))

        compactLayout {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .clipped()
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: MusicPlayerImageSizes.cornerRadiusInset.closed)
                )
                .matchedGeometryEffect(id: "albumArt", in: albumArtNamespace)
                .frame(
                    width: isVertical ? 28 : max(0, vm.effectiveClosedNotchHeight - 12),
                    height: isVertical ? 28 : max(0, vm.effectiveClosedNotchHeight - 12)
                )

            if !isVertical {
                Rectangle()
                    .fill(.black)
                    .overlay(
                        HStack(alignment: .top) {
                            if coordinator.expandingView.show
                                && coordinator.expandingView.type == .music
                            {
                                MarqueeText(
                                    .constant(musicManager.songTitle),
                                    textColor: Defaults[.coloredSpectrogram]
                                        ? Color(nsColor: musicManager.avgColor) : Color.gray,
                                    minDuration: 0.4,
                                    frameWidth: 100
                                )
                                .opacity(
                                    (coordinator.expandingView.show
                                        && Defaults[.sneakPeekStyles] == .inline)
                                        ? 1 : 0
                                )
                                Spacer(minLength: vm.closedNotchSize.width)
                                // Song Artist
                                Text(musicManager.artistName)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .foregroundStyle(
                                        Defaults[.coloredSpectrogram]
                                            ? Color(nsColor: musicManager.avgColor)
                                            : Color.gray
                                    )
                                    .opacity(
                                        (coordinator.expandingView.show
                                            && coordinator.expandingView.type == .music
                                            && Defaults[.sneakPeekStyles] == .inline)
                                            ? 1 : 0
                                    )
                            }
                        }
                    )
                    .frame(
                        width: (coordinator.expandingView.show
                            && coordinator.expandingView.type == .music
                            && Defaults[.sneakPeekStyles] == .inline)
                            ? 380
                            : vm.closedNotchSize.width
                                + -cornerRadiusInsets.closed.top
                    )
            }

            HStack {
                if useMusicVisualizer {
                    Rectangle()
                        .fill(
                            Defaults[.coloredSpectrogram]
                                ? Color(nsColor: musicManager.avgColor).gradient
                                : Color.gray.gradient
                        )
                        .frame(width: isVertical ? 24 : 50, alignment: .center)
                        .matchedGeometryEffect(id: "spectrum", in: albumArtNamespace)
                        .mask {
                            AudioSpectrumView(isPlaying: $musicManager.isPlaying)
                                .frame(width: 16, height: 12)
                        }
                } else {
                    LottieAnimationContainer()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(
                width: isVertical
                    ? 28
                    : max(0, vm.effectiveClosedNotchHeight - 12 + gestureProgress / 2),
                height: isVertical
                    ? 18
                    : max(0, vm.effectiveClosedNotchHeight - 12),
                alignment: .center
            )
        }
        .padding(.vertical, isVertical ? 4 : 0)
        .frame(
            width: isVertical ? 36 : nil,
            height: isVertical ? nil : vm.effectiveClosedNotchHeight,
            alignment: .center
        )
    }

    @ViewBuilder
    var dragDetector: some View {
        if Defaults[.boringShelf] && vm.notchState == .closed {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
            vm.dropEvent = true
            ShelfStateViewModel.shared.load(providers)
            return true
        }
        } else {
            EmptyView()
        }
    }

    private func doOpen() {
        guard !coordinator.isDraggingWindow else { return }
        withAnimation(animationSpring) {
            vm.open()
        }
    }

    // MARK: - Hover Management

    private func handleHover(_ hovering: Bool) {
        if coordinator.firstLaunch || coordinator.isDraggingWindow { return }
        hoverTask?.cancel()
        
        if hovering {
            withAnimation(animationSpring) {
                isHovering = true
            }
            
            if vm.notchState == .closed && Defaults[.enableHaptics] {
                haptics.toggle()
            }
            
            guard vm.notchState == .closed,
                  !coordinator.sneakPeek.show,
                  Defaults[.openNotchOnHover] else { return }
            
            hoverTask = Task {
                try? await Task.sleep(for: .seconds(Defaults[.minimumHoverDuration]))
                guard !Task.isCancelled else { return }
                
                await MainActor.run {
                    guard self.vm.notchState == .closed,
                          self.isHovering,
                          !self.coordinator.sneakPeek.show else { return }
                    
                    self.doOpen()
                }
            }
        } else {
            hoverTask = Task {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                
                await MainActor.run {
                    withAnimation(animationSpring) {
                        self.isHovering = false
                    }
                    
                    if self.vm.notchState == .open && !self.vm.isBatteryPopoverActive && !SharingStateManager.shared.preventNotchClose {
                        self.vm.close()
                    }
                }
            }
        }
    }

    // MARK: - Gesture Handling

    private func handleDownGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .closed, !coordinator.isDraggingWindow else { return }

        if phase == .ended {
            withAnimation(animationSpring) { gestureProgress = .zero }
            return
        }

        withAnimation(animationSpring) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * 20
        }

        if translation > Defaults[.gestureSensitivity] {
            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
            withAnimation(animationSpring) {
                gestureProgress = .zero
            }
            doOpen()
        }
    }

    private func handleUpGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .open && !vm.isHoveringCalendar && !coordinator.isDraggingWindow else { return }

        withAnimation(animationSpring) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * -20
        }

        if phase == .ended {
            withAnimation(animationSpring) {
                gestureProgress = .zero
            }
        }

        if translation > Defaults[.gestureSensitivity] {
            withAnimation(animationSpring) {
                isHovering = false
            }
            if !SharingStateManager.shared.preventNotchClose { 
                gestureProgress = .zero
                vm.close()
            }

            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
        }
    }
}

struct FullScreenDropDelegate: DropDelegate {
    @Binding var isTargeted: Bool
    let onDrop: () -> Void

    func dropEntered(info _: DropInfo) {
        isTargeted = true
    }

    func dropExited(info _: DropInfo) {
        isTargeted = false
    }

    func performDrop(info _: DropInfo) -> Bool {
        isTargeted = false
        onDrop()
        return true
    }

}

struct GeneralDropTargetDelegate: DropDelegate {
    @Binding var isTargeted: Bool

    func dropEntered(info: DropInfo) {
        isTargeted = true
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        return DropProposal(operation: .cancel)
    }

    func performDrop(info: DropInfo) -> Bool {
        return false
    }
}

// MARK: - Top-Center Notch View (Small Resting 290x80 & Big Expanded 550x295)

struct TopNotchView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @StateObject private var shelfVM = ShelfStateViewModel.shared
    @StateObject private var shelfSelection = ShelfSelectionModel.shared
    @Default(.topSmallWidthScale) private var topSmallWidthScale
    @Default(.topSmallHeightScale) private var topSmallHeightScale
    @Default(.topBigWidthScale) private var topBigWidthScale
    @Default(.topBigHeightScale) private var topBigHeightScale
    @Default(.openNotchOnHover) private var openNotchOnHover
    @Default(.minimumHoverDuration) private var minimumHoverDuration
    @Default(.enableHaptics) private var enableHaptics
    @Default(.showBatteryIndicator) private var showBatteryIndicator
    @Default(.showBatteryPercentage) private var showBatteryPercentage
    @Default(.showPowerStatusIcons) private var showPowerStatusIcons
    @Default(.showPowerStatusNotifications) private var showPowerStatusNotifications
    @Default(.showOpenNotchHUD) private var showOpenNotchHUD
    @Default(.showCalendar) private var showCalendar
    @Default(.showMirror) private var showMirror
    @Default(.enableGestures) private var enableGestures
    @Default(.closeGestureEnabled) private var closeGestureEnabled
    @Default(.gestureSensitivity) private var gestureSensitivity
    @ObservedObject private var webcamManager = WebcamManager.shared
    @StateObject private var quickLookService = QuickLookService()

    @Default(.sideNotchColorPreset) private var colorPreset
    @Default(.sideNotchCustomColorData) private var customColorData
    @Default(.sideNotchOutlineEnabled) private var outlineEnabled
    @State private var colorRevision: Int = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isHovered: Bool = false
    @State private var showCalendarPane: Bool = false
    @State private var hoverOpenTask: Task<Void, Never>?
    @State private var closeTask: Task<Void, Never>?
    @State private var dropDebounceTask: Task<Void, Never>?
    @State private var hoverHaptics: Bool = false
    @State private var scrubValue: Double = 0
    @State private var lastSeekTime: Date = .distantPast

    private var theme: SideNotchTheme {
        _ = colorRevision
        return SideNotchTheme.resolve(
            preset: Defaults[.sideNotchColorPreset],
            customData: Defaults[.sideNotchCustomColorData],
            outlineEnabled: Defaults[.sideNotchOutlineEnabled]
        )
    }

    private var isOpen: Bool {
        vm.notchState == .open
    }

    private var hasActiveMusic: Bool {
        musicManager.isPlaying || !musicManager.isPlayerIdle
    }

    private var activeScreen: NSScreen? {
        vm.screenUUID.flatMap { NSScreen.screen(withUUID: $0) } ?? NSScreen.main
    }

    private var cutoutSize: CGSize {
        LiquidDragConfig.topCutoutSize(for: activeScreen)
    }

    private var cutoutWidth: CGFloat {
        cutoutSize.width
    }

    private var cutoutHeight: CGFloat {
        cutoutSize.height
    }

    private var topUniformScale: CGFloat {
        isOpen
            ? min(LiquidDragConfig.clampedScale(topBigWidthScale), LiquidDragConfig.clampedScale(topBigHeightScale))
            : min(LiquidDragConfig.clampedScale(topSmallWidthScale), LiquidDragConfig.clampedScale(topSmallHeightScale))
    }

    private var panelSize: CGSize {
        isOpen
            ? LiquidDragConfig.effectiveTopBigSize(
                widthScale: topBigWidthScale,
                heightScale: topBigHeightScale,
                cutoutWidth: cutoutWidth,
                cutoutHeight: cutoutHeight,
                screen: activeScreen
            )
            : LiquidDragConfig.effectiveTopSmallSize(
                widthScale: topSmallWidthScale,
                heightScale: topSmallHeightScale,
                cutoutWidth: cutoutWidth,
                cutoutHeight: cutoutHeight,
                screen: activeScreen
            )
    }

    private var outerWindowSize: CGSize {
        LiquidDragConfig.topWindowSize(
            isOpen: isOpen,
            smallWidthScale: topSmallWidthScale,
            smallHeightScale: topSmallHeightScale,
            bigWidthScale: topBigWidthScale,
            bigHeightScale: topBigHeightScale,
            cutoutWidth: cutoutWidth,
            cutoutHeight: cutoutHeight,
            screen: activeScreen
        )
    }

    private var topEarRadius: CGFloat {
        isOpen
            ? round(LiquidDragConfig.topBigTopEarRadius * topUniformScale)
            : round(LiquidDragConfig.topSmallTopEarRadius * topUniformScale)
    }

    private var bottomCornerRadius: CGFloat {
        isOpen
            ? round(LiquidDragConfig.topBigBottomCornerRadius * topUniformScale)
            : min(round(LiquidDragConfig.topSmallBottomCornerRadius * topUniformScale), panelSize.height / 2)
    }

    private var stateAnimation: Animation {
        if reduceMotion {
            return .easeInOut(duration: 0.16)
        }
        return .spring(response: 0.34, dampingFraction: 0.82, blendDuration: 0)
    }

    private var notchShape: NotchShape {
        NotchShape(
            topCornerRadius: topEarRadius,
            bottomCornerRadius: bottomCornerRadius,
            edge: .top
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            ZStack(alignment: .top) {
                // Single solid shape filled with the selected notch color — no black camera box, inner pill, or second layer.
                Group {
                    if isOpen {
                        bigContent
                    } else {
                        smallContent
                    }
                }
                .padding(.horizontal, isOpen ? topEarRadius : 0)
                .frame(width: panelSize.width, height: panelSize.height, alignment: .top)
                .background(theme.background)
                .clipShape(notchShape)
                .overlay {
                    if theme.outlineEnabled {
                        notchShape
                            .stroke(theme.rimColor, lineWidth: LiquidDragConfig.rimLineWidth)
                    }
                }
                .contentShape(notchShape)
                .background {
                    GeometryReader { geo in
                        Color.clear
                            .onAppear {
                                let rect = geo.frame(in: .global)
                                if !rectsApproximatelyEqual(vm.topNotchRect, rect) {
                                    vm.topNotchRect = rect
                                }
                            }
                            .onChange(of: geo.frame(in: .global)) { _, rect in
                                if !rectsApproximatelyEqual(vm.topNotchRect, rect) {
                                    vm.topNotchRect = rect
                                }
                            }
                    }
                }
                .onHover { hovering in
                    handleHover(hovering)
                }
                .panGesture(direction: .down) { translation, _ in
                    guard enableGestures,
                          !isOpen,
                          !coordinator.isDraggingWindow,
                          !vm.isSidePointerDown,
                          translation > gestureSensitivity else { return }
                    if enableHaptics {
                        hoverHaptics.toggle()
                    }
                    withAnimation(stateAnimation) {
                        vm.open()
                    }
                }
                .panGesture(direction: .up) { translation, _ in
                    guard enableGestures,
                          closeGestureEnabled,
                          isOpen,
                          !vm.isHoveringCalendar,
                          !vm.isScrubbingTopProgress,
                          !coordinator.isDraggingWindow,
                          !vm.isSidePointerDown,
                          !SharingStateManager.shared.preventNotchClose,
                          translation > gestureSensitivity else { return }
                    if enableHaptics {
                        hoverHaptics.toggle()
                    }
                    isHovered = false
                    withAnimation(stateAnimation) {
                        vm.close()
                    }
                }
                .onDrop(
                    of: [.fileURL, .url, .utf8PlainText, .plainText, .data],
                    isTargeted: $vm.dragDetectorTargeting
                ) { providers in
                    handleDrop(providers: providers)
                }
                .contextMenu {
                    Button("Settings") {
                        DispatchQueue.main.async {
                            SettingsWindowController.shared.showWindow()
                        }
                    }
                    .keyboardShortcut(KeyEquivalent(","), modifiers: .command)

                    Menu("Dock Edge") {
                        ForEach(NotchDockEdge.allCases) { targetEdge in
                            Button {
                                coordinator.setDockPosition(edge: targetEdge, offset: 0.5)
                            } label: {
                                if coordinator.dockEdge == targetEdge {
                                    Label(targetEdge.displayName, systemImage: "checkmark")
                                } else {
                                    Text(targetEdge.displayName)
                                }
                            }
                        }
                    }
                }
            }
            .animation(stateAnimation, value: isOpen)
        }
        .padding(.bottom, isOpen ? LiquidDragConfig.topShadowPadding : 0)
        .frame(width: outerWindowSize.width, height: outerWindowSize.height, alignment: .top)
        .onChange(of: vm.anyDropZoneTargeting) { _, isTargeted in
            handleDropTargetingChanged(isTargeted)
        }
        .onChange(of: coordinator.isDraggingWindow) { _, dragging in
            if dragging {
                hoverOpenTask?.cancel()
                closeTask?.cancel()
                dropDebounceTask?.cancel()
                isHovered = false
            }
        }
        .onChange(of: vm.isSidePointerDown) { _, isDown in
            if isDown {
                hoverOpenTask?.cancel()
                closeTask?.cancel()
            }
        }
        .sensoryFeedback(.alignment, trigger: hoverHaptics)
        .onReceive(NotificationCenter.default.publisher(for: .sideNotchColorChanged)) { _ in
            colorRevision += 1
        }
        .onChange(of: colorPreset) { _, _ in
            colorRevision += 1
        }
        .onChange(of: customColorData) { _, _ in
            colorRevision += 1
        }
        .onChange(of: outlineEnabled) { _, _ in
            colorRevision += 1
        }
        .onChange(of: isOpen) { _, open in
            if !vm.topInteractiveRects.isEmpty {
                vm.topInteractiveRects.removeAll()
            }
            if !open {
                if showCalendarPane { showCalendarPane = false }
                if vm.isHoveringCalendar { vm.isHoveringCalendar = false }
                if vm.isCameraExpanded {
                    vm.isCameraExpanded = false
                    webcamManager.stopSession()
                }
            }
        }
        .onChange(of: coordinator.currentView) { _, _ in
            vm.topInteractiveRects.removeAll()
        }
        .onChange(of: shelfSelection.selectedIDs) {
            updateQuickLookSelection()
        }
        .quickLookPresenter(using: quickLookService)
        .onDisappear {
            closeTask?.cancel()
            dropDebounceTask?.cancel()
        }
    }

    private var isSystemHUDActive: Bool {
        coordinator.sneakPeek.show && isSystemHUDType(coordinator.sneakPeek.type)
    }

    private var isBatteryNotificationActive: Bool {
        coordinator.expandingView.show && coordinator.expandingView.type == .battery && showPowerStatusNotifications
    }

    private var isMusicSneakPeekActive: Bool {
        (coordinator.sneakPeek.show && coordinator.sneakPeek.type == .music)
            || (coordinator.expandingView.show && coordinator.expandingView.type == .music)
    }

    private func isSystemHUDType(_ type: SneakContentType) -> Bool {
        switch type {
        case .volume, .brightness, .backlight, .mic:
            return true
        default:
            return false
        }
    }

    private func sendHUDBack(_ newVal: CGFloat) {
        switch coordinator.sneakPeek.type {
        case .volume:
            VolumeManager.shared.setAbsolute(Float32(newVal))
        case .brightness:
            BrightnessManager.shared.setAbsolute(value: Float32(newVal))
        default:
            break
        }
    }

    private var hasRealCutout: Bool {
        (activeScreen?.safeAreaInsets.top ?? 0) > 0
    }

    // MARK: - Small Resting State (~260x50 at 100%, Concave Shoulders, >=14pt Outer Padding)

    @ViewBuilder
    private var smallContent: some View {
        let s = min(LiquidDragConfig.clampedScale(topSmallWidthScale), LiquidDragConfig.clampedScale(topSmallHeightScale))
        let sidePadding = max(14, round(14 * s)) + topEarRadius

        if isSystemHUDActive {
            SystemEventIndicatorModifier(
                eventType: $coordinator.sneakPeek.type,
                value: $coordinator.sneakPeek.value,
                icon: $coordinator.sneakPeek.icon,
                sendEventBack: { newVal in
                    sendHUDBack(newVal)
                }
            )
            .foregroundStyle(theme.primaryText)
            .padding(.horizontal, sidePadding)
            .padding(.top, hasRealCutout ? cutoutHeight : round(6 * s))
            .padding(.bottom, round(6 * s))
            .frame(width: panelSize.width, height: panelSize.height, alignment: .center)
            .transition(.opacity)
        } else if isBatteryNotificationActive {
            HStack(spacing: round(8 * s)) {
                Text(batteryModel.statusText)
                    .font(.system(size: round(11 * s), weight: .medium))
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 6)
                BoringBatteryView(
                    batteryWidth: round(26 * s),
                    isCharging: batteryModel.isCharging,
                    isInLowPowerMode: batteryModel.isInLowPowerMode,
                    isPluggedIn: batteryModel.isPluggedIn,
                    levelBattery: batteryModel.levelBattery,
                    isForNotification: true
                )
            }
            .padding(.horizontal, sidePadding)
            .padding(.top, hasRealCutout ? cutoutHeight : round(6 * s))
            .padding(.bottom, round(6 * s))
            .frame(width: panelSize.width, height: panelSize.height, alignment: .center)
            .transition(.opacity)
        } else if isMusicSneakPeekActive {
            HStack(alignment: .center, spacing: round(10 * s)) {
                artworkOrGlyph(size: round(26 * s), cornerRadius: round(6 * s))
                GeometryReader { geo in
                    MarqueeText(
                        .constant(musicManager.songTitle + (musicManager.artistName.isEmpty ? "" : " - " + musicManager.artistName)),
                        font: .caption,
                        nsFont: .caption1,
                        textColor: theme.primaryText,
                        minDuration: 1.0,
                        frameWidth: geo.size.width
                    )
                    .frame(maxHeight: .infinity, alignment: .center)
                }
                .frame(height: round(20 * s))
            }
            .padding(.horizontal, sidePadding)
            .padding(.top, hasRealCutout ? cutoutHeight : round(6 * s))
            .padding(.bottom, round(6 * s))
            .frame(width: panelSize.width, height: panelSize.height, alignment: .center)
            .transition(.opacity)
        } else {
            HStack(alignment: .center, spacing: 0) {
                // Left: rounded ~28pt album art (or app icon when no music)
                artworkOrGlyph(
                    size: round((hasActiveMusic ? 28 : 26) * s),
                    cornerRadius: round(7 * s)
                )

                Spacer(minLength: max(12, round(16 * s)))

                // Right: green waveform + battery icon with percentage below it (or battery+percentage only when no music)
                HStack(alignment: .center, spacing: round(10 * s)) {
                    if hasActiveMusic {
                        SideWaveformView(
                            isPlaying: musicManager.isPlaying,
                            color: theme.waveformColor,
                            barCount: 5,
                            barHeight: round(18 * s),
                            reduceMotion: reduceMotion
                        )
                    }

                    if showBatteryIndicator {
                        VStack(spacing: 1) {
                            topBatteryIcon(size: round(12 * s))
                            if showBatteryPercentage {
                                Text("\(Int(batteryModel.levelBattery))%")
                                    .font(.system(size: round(9.5 * s), weight: .medium).monospacedDigit())
                                    .foregroundStyle(theme.primaryText)
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, sidePadding)
            .padding(.vertical, round(6 * s))
            .frame(width: panelSize.width, height: panelSize.height, alignment: .center)
        }
    }

    // MARK: - Big Expanded State (Compact, ~480x230 at 100%)

    private var bigContent: some View {
        let s = min(LiquidDragConfig.clampedScale(topBigWidthScale), LiquidDragConfig.clampedScale(topBigHeightScale))
        return VStack(spacing: 0) {
            // Top bar below the black camera cutout
            ZStack {
                HStack(spacing: 0) {
                    HStack(spacing: round(4 * s)) {
                        topTabButton(title: "Home", target: .home, scale: s)
                        topTabButton(title: "Shelf", target: .shelf, scale: s)
                        if showCalendar {
                            Button {
                                withAnimation(stateAnimation) {
                                    coordinator.currentView = .home
                                    showCalendarPane.toggle()
                                }
                            } label: {
                                Image(systemName: "calendar")
                                    .font(.system(size: round(12 * s), weight: .semibold))
                                    .foregroundStyle(showCalendarPane ? theme.primaryText : theme.secondaryText)
                                    .padding(.horizontal, round(8 * s))
                                    .padding(.vertical, round(4 * s))
                                    .background(
                                        Capsule()
                                            .fill(showCalendarPane ? theme.subtleSurface : .clear)
                                    )
                            }
                            .buttonStyle(.plain)
                            .help("Calendar & Reminders")
                        }
                    }
                    .reportTopInteractiveRect(id: "topTabs", vm: vm)

                    Spacer()

                    HStack(spacing: round(10 * s)) {
                        if showOpenNotchHUD && isSystemHUDActive {
                            OpenNotchHUD(
                                type: $coordinator.sneakPeek.type,
                                value: $coordinator.sneakPeek.value,
                                icon: $coordinator.sneakPeek.icon
                            )
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                        } else {
                            if showMirror {
                                Button {
                                    withAnimation(stateAnimation) {
                                        showCalendarPane = false
                                        coordinator.currentView = .home
                                    }
                                    vm.toggleCameraPreview()
                                } label: {
                                    Image(systemName: "web.camera")
                                        .font(.system(size: round(12 * s), weight: .medium))
                                        .foregroundStyle(vm.isCameraExpanded ? theme.primaryText : theme.secondaryText)
                                }
                                .buttonStyle(.plain)
                                .help("Camera Mirror")
                                .reportTopInteractiveRect(id: "topCamera", vm: vm)
                            }

                            Button {
                                DispatchQueue.main.async {
                                    SettingsWindowController.shared.showWindow()
                                }
                            } label: {
                                Image(systemName: "gearshape.fill")
                                    .font(.system(size: round(12 * s), weight: .medium))
                                    .foregroundStyle(theme.secondaryText)
                            }
                            .buttonStyle(.plain)
                            .help("Settings")
                            .reportTopInteractiveRect(id: "topSettings", vm: vm)

                            if showBatteryIndicator {
                                HStack(spacing: round(5 * s)) {
                                    if showBatteryPercentage {
                                        Text("\(Int(batteryModel.levelBattery))%")
                                            .font(.system(size: round(11.5 * s), weight: .medium).monospacedDigit())
                                            .foregroundStyle(theme.primaryText)
                                    }
                                    topBatteryIcon(size: round(14 * s))
                                }
                            }
                        }
                    }
                }

                // Centered drag handle below the camera cutout
                Color.clear
                    .frame(width: round(52 * s), height: round(20 * s))
                    .overlay(NotchWindowDragHandle())
                    .help("Drag to move notch (or Option-drag anywhere)")
            }
            .padding(.horizontal, round(14 * s))
            .padding(.top, cutoutHeight + round(4 * s))
            .padding(.bottom, round(6 * s))

            Rectangle()
                .fill(theme.dividerColor)
                .frame(height: 1)
                .padding(.horizontal, round(14 * s))

            Group {
                if coordinator.currentView == .shelf {
                    bigShelfContent
                } else if showCalendar && showCalendarPane {
                    CalendarView(compact: false, height: round(130 * s))
                        .environmentObject(vm)
                        .onHover { vm.isHoveringCalendar = $0 }
                        .reportTopInteractiveRect(id: "topCalendar", vm: vm)
                } else {
                    bigHomeContent(scale: s)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, round(18 * s))
            .padding(.vertical, round(12 * s))
        }
    }

    private func topTabButton(title: String, target: NotchViews, scale s: CGFloat) -> some View {
        let isActive = coordinator.currentView == target && !showCalendarPane
        return Button {
            withAnimation(stateAnimation) {
                showCalendarPane = false
                coordinator.currentView = target
            }
        } label: {
            Text(title)
                .font(.system(size: round(12 * s), weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? theme.primaryText : theme.secondaryText)
                .padding(.horizontal, round(10 * s))
                .padding(.vertical, round(4 * s))
                .background(
                    Capsule()
                        .fill(isActive ? theme.subtleSurface : .clear)
                )
        }
        .buttonStyle(.plain)
    }

    private func bigHomeContent(scale s: CGFloat) -> some View {
        HStack(alignment: .center, spacing: round(18 * s)) {
            if showMirror && vm.isCameraExpanded {
                CameraPreviewView(webcamManager: webcamManager)
                    .environmentObject(vm)
                    .frame(width: round(122 * s), height: round(122 * s))
                    .reportTopInteractiveRect(id: "topCameraPreview", vm: vm)
            } else {
                artworkOrGlyph(size: round(122 * s), cornerRadius: round(12 * s))
            }

            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text(hasActiveMusic ? (musicManager.songTitle.isEmpty ? "Unknown Title" : musicManager.songTitle) : "Nothing Playing")
                        .font(.system(size: round(17 * s), weight: .bold))
                        .foregroundStyle(theme.primaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if hasActiveMusic && !musicManager.artistName.isEmpty {
                        Text(musicManager.artistName)
                            .font(.system(size: round(12.5 * s), weight: .regular))
                            .foregroundStyle(theme.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    } else if !hasActiveMusic {
                        Text("Play music to see controls")
                            .font(.system(size: round(12 * s), weight: .regular))
                            .foregroundStyle(theme.secondaryText)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: round(10 * s))

                if hasActiveMusic {
                    topProgressSection
                } else {
                    Color.clear.frame(height: round(26 * s))
                }

                Spacer(minLength: round(10 * s))

                HStack(spacing: round(28 * s)) {
                    Button {
                        MusicManager.shared.previousTrack()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: round(16 * s), weight: .medium))
                            .foregroundStyle(hasActiveMusic ? theme.primaryText : theme.secondaryText)
                    }
                    .buttonStyle(.plain)

                    Button {
                        MusicManager.shared.togglePlay()
                    } label: {
                        Image(systemName: musicManager.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: round(20 * s), weight: .semibold))
                            .foregroundStyle(theme.primaryText)
                    }
                    .buttonStyle(.plain)

                    Button {
                        MusicManager.shared.nextTrack()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: round(16 * s), weight: .medium))
                            .foregroundStyle(hasActiveMusic ? theme.primaryText : theme.secondaryText)
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .reportTopInteractiveRect(id: "topPlaybackControls", vm: vm)

                Spacer(minLength: 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private var bigShelfContent: some View {
        Group {
            if shelfVM.isEmpty {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        vm.dragDetectorTargeting ? Color.accentColor : theme.dividerColor,
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [8, 6])
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay {
                        VStack(spacing: 10) {
                            Image(systemName: "tray.and.arrow.down.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(theme.primaryText.opacity(0.85))
                            Text("Drop files here")
                                .font(.system(size: 15, weight: .medium, design: .rounded))
                                .foregroundStyle(theme.secondaryText)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { shelfSelection.clear() }
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(shelfVM.items) { item in
                            ShelfItemView(item: item)
                                .environmentObject(quickLookService)
                        }
                    }
                    .padding(.horizontal, 4)
                }
                .scrollIndicators(.never)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .reportTopInteractiveRect(id: "topShelfItems", vm: vm)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(
                            vm.dragDetectorTargeting ? Color.accentColor : theme.dividerColor,
                            style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [8, 6])
                        )
                }
            }
        }
    }

    private var topProgressSection: some View {
        TimelineView(.animation(minimumInterval: (musicManager.isPlaying && !vm.isScrubbingTopProgress) ? 0.25 : nil)) { timeline in
            let currentElapsed: Double = {
                if vm.isScrubbingTopProgress {
                    return scrubValue
                }
                guard musicManager.elapsedTime >= 0 else { return 0 }
                guard musicManager.isPlaying else { return musicManager.elapsedTime }
                let delta = timeline.date.timeIntervalSince(musicManager.timestampDate)
                let est = musicManager.elapsedTime + delta * musicManager.playbackRate
                return min(max(est, 0), max(musicManager.songDuration, 1))
            }()
            let totalDuration = max(musicManager.songDuration, 0)
            let progress = totalDuration > 0 ? min(max(currentElapsed / totalDuration, 0), 1) : 0

            VStack(spacing: 6) {
                GeometryReader { geo in
                    let w = max(1, geo.size.width)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(theme.progressTrack)
                            .frame(height: vm.isScrubbingTopProgress ? 6 : 4)
                        Capsule()
                            .fill(theme.progressFill)
                            .frame(width: w * progress, height: vm.isScrubbingTopProgress ? 6 : 4)
                        Circle()
                            .fill(theme.progressFill)
                            .frame(width: vm.isScrubbingTopProgress ? 12 : 9, height: vm.isScrubbingTopProgress ? 12 : 9)
                            .offset(x: max(0, min(w - 10, w * progress - 5)))
                    }
                    .frame(height: 14)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { gesture in
                                vm.isScrubbingTopProgress = true
                                let ratio = min(max(gesture.location.x / w, 0), 1)
                                scrubValue = ratio * totalDuration
                            }
                            .onEnded { gesture in
                                let ratio = min(max(gesture.location.x / w, 0), 1)
                                let target = ratio * totalDuration
                                scrubValue = target
                                lastSeekTime = Date()
                                MusicManager.shared.seek(to: target)
                                vm.isScrubbingTopProgress = false
                            }
                    )
                }
                .frame(height: 14)
                .reportTopInteractiveRect(id: "topProgressSlider", vm: vm)

                HStack {
                    Text(formatTime(currentElapsed))
                    Spacer()
                    Text(formatTime(totalDuration))
                }
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(theme.secondaryText)
            }
            .onChange(of: timeline.date) { _, _ in
                guard !vm.isScrubbingTopProgress,
                      Date().timeIntervalSince(lastSeekTime) > 0.5 else { return }
                scrubValue = currentElapsed
            }
        }
    }

    @ViewBuilder
    private func artworkOrGlyph(size: CGFloat, cornerRadius: CGFloat) -> some View {
        if hasActiveMusic {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            Image("logo")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    private func topBatteryIcon(size: CGFloat) -> some View {
        let iconName: String
        if showPowerStatusIcons && batteryModel.isCharging {
            iconName = "battery.100percent.bolt"
        } else if batteryModel.levelBattery >= 85 {
            iconName = "battery.100percent"
        } else if batteryModel.levelBattery >= 60 {
            iconName = "battery.75percent"
        } else if batteryModel.levelBattery >= 35 {
            iconName = "battery.50percent"
        } else {
            iconName = "battery.25percent"
        }

        let tint: Color
        if showPowerStatusIcons && (batteryModel.isCharging || batteryModel.isPluggedIn) {
            tint = theme.waveformColor
        } else if batteryModel.isInLowPowerMode {
            tint = .yellow
        } else if batteryModel.levelBattery <= 20 {
            tint = .red
        } else {
            tint = theme.primaryText
        }

        return Image(systemName: iconName)
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(tint)
    }

    // MARK: - Hover / Drop Handling

    private func handleHover(_ hovering: Bool) {
        guard !coordinator.firstLaunch, !coordinator.isDraggingWindow, !vm.isSidePointerDown else { return }
        isHovered = hovering
        hoverOpenTask?.cancel()
        closeTask?.cancel()

        if hovering {
            if !isOpen && enableHaptics {
                hoverHaptics.toggle()
            }
            guard !isOpen, openNotchOnHover, !coordinator.sneakPeek.show else { return }

            let delay = max(0.0, minimumHoverDuration)
            hoverOpenTask = Task { @MainActor in
                if delay > 0 {
                    try? await Task.sleep(for: .seconds(delay))
                }
                guard !Task.isCancelled,
                      self.isHovered,
                      !self.isOpen,
                      !self.vm.isSidePointerDown,
                      !self.coordinator.isDraggingWindow,
                      !self.coordinator.sneakPeek.show else { return }
                withAnimation(self.stateAnimation) {
                    self.vm.open()
                }
            }
        } else {
            guard !vm.isSidePointerDown,
                  !vm.isScrubbingTopProgress,
                  !vm.anyDropZoneTargeting,
                  !SharingStateManager.shared.preventNotchClose else { return }

            closeTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(160))
                guard !Task.isCancelled,
                      !self.isHovered,
                      !self.vm.isSidePointerDown,
                      !self.coordinator.isDraggingWindow,
                      !self.vm.isScrubbingTopProgress,
                      !self.vm.anyDropZoneTargeting,
                      !SharingStateManager.shared.preventNotchClose else { return }

                if self.isOpen {
                    withAnimation(self.stateAnimation) {
                        self.vm.close()
                    }
                }
            }
        }
    }

    private func handleDropTargetingChanged(_ isTargeted: Bool) {
        dropDebounceTask?.cancel()
        if isTargeted {
            closeTask?.cancel()
            withAnimation(stateAnimation) {
                coordinator.currentView = .shelf
                if !isOpen {
                    vm.open()
                }
            }
            return
        }

        dropDebounceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            if vm.dropEvent {
                vm.dropEvent = false
                return
            }
            if !isHovered && !vm.isScrubbingTopProgress && !SharingStateManager.shared.preventNotchClose {
                withAnimation(stateAnimation) {
                    vm.close()
                }
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard !shelfSelection.isDragging else { return false }
        vm.dropEvent = true
        shelfVM.load(providers)
        withAnimation(stateAnimation) {
            coordinator.currentView = .shelf
            if !isOpen {
                vm.open()
            }
        }
        return true
    }

    private func updateQuickLookSelection() {
        guard quickLookService.isQuickLookOpen && !shelfSelection.selectedIDs.isEmpty else { return }
        let selectedItems = shelfSelection.selectedItems(in: shelfVM.items)
        let urls: [URL] = selectedItems.compactMap { item in
            if let fileURL = item.fileURL { return fileURL }
            if case .link(let url) = item.kind { return url }
            return nil
        }
        if !urls.isEmpty {
            quickLookService.updateSelection(urls: urls)
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let clamped = max(0, Int(seconds.rounded(.down)))
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

// MARK: - Side-Docked Vertical Notch View (Left & Right Edges)

struct SideNotchView: View {
    let edge: NotchDockEdge

    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @StateObject private var shelfVM = ShelfStateViewModel.shared
    @StateObject private var shelfSelection = ShelfSelectionModel.shared
    @Default(.topSmallWidthScale) private var topSmallWidthScale
    @Default(.topSmallHeightScale) private var topSmallHeightScale
    @Default(.topBigWidthScale) private var topBigWidthScale
    @Default(.topBigHeightScale) private var topBigHeightScale
    @StateObject private var quickLookService = QuickLookService()

    @Default(.sideNotchColorPreset) private var colorPreset
    @Default(.sideNotchCustomColorData) private var customColorData
    @Default(.sideNotchOutlineEnabled) private var outlineEnabled
    @State private var colorRevision: Int = 0
    @Default(.sideSmallWidthScale) private var sideSmallWidthScale
    @Default(.sideSmallHeightScale) private var sideSmallHeightScale
    @Default(.sideBigWidthScale) private var sideBigWidthScale
    @Default(.sideBigHeightScale) private var sideBigHeightScale
    @Default(.openNotchOnHover) private var openNotchOnHover
    @Default(.minimumHoverDuration) private var minimumHoverDuration
    @Default(.enableHaptics) private var enableHaptics
    @Default(.showBatteryIndicator) private var showBatteryIndicator
    @Default(.showBatteryPercentage) private var showBatteryPercentage
    @Default(.showPowerStatusIcons) private var showPowerStatusIcons
    @Default(.showPowerStatusNotifications) private var showPowerStatusNotifications
    @Default(.showOpenNotchHUD) private var showOpenNotchHUD
    @Default(.showCalendar) private var showCalendar
    @Default(.showMirror) private var showMirror
    @Default(.enableGestures) private var enableGestures
    @Default(.closeGestureEnabled) private var closeGestureEnabled
    @Default(.gestureSensitivity) private var gestureSensitivity
    @ObservedObject private var webcamManager = WebcamManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isHovered: Bool = false
    @State private var showCalendarPane: Bool = false
    @State private var peekTask: Task<Void, Never>?
    @State private var closeTask: Task<Void, Never>?
    @State private var dropDebounceTask: Task<Void, Never>?
    @State private var hoverHaptics: Bool = false
    @State private var scrubValue: Double = 0
    @State private var lastSeekTime: Date = .distantPast

    private var isRightEdge: Bool { edge == .right }

    private var theme: SideNotchTheme {
        _ = colorRevision
        return SideNotchTheme.resolve(
            preset: Defaults[.sideNotchColorPreset],
            customData: Defaults[.sideNotchCustomColorData],
            outlineEnabled: Defaults[.sideNotchOutlineEnabled]
        )
    }

    private var hasActiveMusic: Bool {
        musicManager.isPlaying || !musicManager.isPlayerIdle
    }

    private var displayState: SideNotchDisplayState {
        vm.sideDisplayState
    }

    private var panelSize: CGSize {
        LiquidDragConfig.scaledPanelSize(
            for: displayState,
            smallWidthScale: sideSmallWidthScale,
            smallHeightScale: sideSmallHeightScale,
            bigWidthScale: sideBigWidthScale,
            bigHeightScale: sideBigHeightScale
        )
    }

    private var windowBoundsSize: CGSize {
        LiquidDragConfig.sideWindowSize(
            for: displayState,
            smallWidthScale: sideSmallWidthScale,
            smallHeightScale: sideSmallHeightScale,
            bigWidthScale: sideBigWidthScale,
            bigHeightScale: sideBigHeightScale
        )
    }

    private var cornerRadius: CGFloat {
        LiquidDragConfig.scaledCornerRadius(
            for: displayState,
            smallWidthScale: sideSmallWidthScale,
            smallHeightScale: sideSmallHeightScale,
            bigWidthScale: sideBigWidthScale,
            bigHeightScale: sideBigHeightScale
        )
    }

    private var strokeColor: Color {
        displayState == .touch ? theme.brightRimColor : theme.rimColor
    }

    private var strokeWidth: CGFloat {
        displayState == .touch ? 1.5 : LiquidDragConfig.rimLineWidth
    }

    private var stateAnimation: Animation {
        if reduceMotion {
            return .easeInOut(duration: 0.16)
        }
        return .spring(response: LiquidDragConfig.springResponse, dampingFraction: LiquidDragConfig.springDamping)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack(alignment: isRightEdge ? .trailing : .leading) {
            panelContent
                .frame(width: panelSize.width, height: panelSize.height)
                .background(shape.fill(theme.background))
                .clipShape(shape)
                .overlay {
                    if theme.outlineEnabled {
                        shape.stroke(strokeColor, lineWidth: strokeWidth)
                    }
                }
                .shadow(
                    color: LiquidDragConfig.shadowColor,
                    radius: LiquidDragConfig.shadowRadius,
                    x: 0,
                    y: LiquidDragConfig.shadowYOffset
                )
                .contentShape(shape)
                .background {
                    GeometryReader { geo in
                        Color.clear
                            .onAppear {
                                let rect = geo.frame(in: .global)
                                if !rectsApproximatelyEqual(vm.sideCapsuleRect, rect) {
                                    vm.sideCapsuleRect = rect
                                }
                            }
                            .onChange(of: geo.frame(in: .global)) { _, rect in
                                if !rectsApproximatelyEqual(vm.sideCapsuleRect, rect) {
                                    vm.sideCapsuleRect = rect
                                }
                            }
                    }
                }
                .onHover { hovering in
                    handleHover(hovering)
                }
                .panGesture(direction: isRightEdge ? .left : .right) { translation, _ in
                    guard enableGestures,
                          vm.notchState == .closed,
                          !coordinator.isDraggingWindow,
                          !vm.isSidePointerDown,
                          translation > gestureSensitivity else { return }
                    if enableHaptics {
                        hoverHaptics.toggle()
                    }
                    withAnimation(stateAnimation) {
                        vm.open()
                    }
                }
                .panGesture(direction: isRightEdge ? .right : .left) { translation, _ in
                    guard enableGestures,
                          closeGestureEnabled,
                          vm.notchState == .open,
                          !vm.isHoveringCalendar,
                          !vm.isScrubbingSideProgress,
                          !coordinator.isDraggingWindow,
                          !vm.isSidePointerDown,
                          !SharingStateManager.shared.preventNotchClose,
                          translation > gestureSensitivity else { return }
                    if enableHaptics {
                        hoverHaptics.toggle()
                    }
                    isHovered = false
                    withAnimation(stateAnimation) {
                        vm.close()
                    }
                }
                .onDrop(
                    of: [.fileURL, .url, .utf8PlainText, .plainText, .data],
                    isTargeted: $vm.dragDetectorTargeting
                ) { providers in
                    handleDrop(providers: providers)
                }
                .contextMenu {
                    Button("Settings") {
                        DispatchQueue.main.async {
                            SettingsWindowController.shared.showWindow()
                        }
                    }
                    .keyboardShortcut(KeyEquivalent(","), modifiers: .command)

                    Menu("Dock Edge") {
                        ForEach(NotchDockEdge.allCases) { targetEdge in
                            Button {
                                coordinator.setDockPosition(edge: targetEdge, offset: 0.5)
                            } label: {
                                if edge == targetEdge {
                                    Label(targetEdge.displayName, systemImage: "checkmark")
                                } else {
                                    Text(targetEdge.displayName)
                                }
                            }
                        }
                    }
                }
                .animation(stateAnimation, value: displayState)
                .padding(.leading, isRightEdge ? LiquidDragConfig.sideShadowPadding : LiquidDragConfig.sideEdgeGap)
                .padding(.trailing, isRightEdge ? LiquidDragConfig.sideEdgeGap : LiquidDragConfig.sideShadowPadding)
        }
        .frame(width: windowBoundsSize.width, height: windowBoundsSize.height, alignment: isRightEdge ? .trailing : .leading)
        .onChange(of: vm.anyDropZoneTargeting) { _, isTargeted in
            handleDropTargetingChanged(isTargeted)
        }
        .onChange(of: coordinator.isDraggingWindow) { _, dragging in
            if dragging {
                cancelAllTasks()
                isHovered = false
            }
        }
        .onChange(of: vm.isSidePointerDown) { _, isDown in
            if isDown {
                // Cancel the 250ms Peek timer and any close timer immediately on mouse-down.
                peekTask?.cancel()
                closeTask?.cancel()
            }
        }
        .onChange(of: displayState) { _, newState in
            if !vm.sideInteractiveRects.isEmpty {
                vm.sideInteractiveRects.removeAll()
            }
            if newState == .docked || newState == .touch || newState == .peek {
                if showCalendarPane { showCalendarPane = false }
                if vm.isHoveringCalendar { vm.isHoveringCalendar = false }
                if vm.isCameraExpanded {
                    vm.isCameraExpanded = false
                    webcamManager.stopSession()
                }
            }
        }
        .onChange(of: coordinator.currentView) { _, newView in
            if vm.notchState == .open && edge.isVertical {
                setState(newView == .shelf ? .shelf : .open)
            }
        }
        .onChange(of: shelfSelection.selectedIDs) {
            updateQuickLookSelection()
        }
        .quickLookPresenter(using: quickLookService)
        .sensoryFeedback(.alignment, trigger: hoverHaptics)
        .onReceive(NotificationCenter.default.publisher(for: .sideNotchColorChanged)) { _ in
            colorRevision += 1
        }
        .onChange(of: colorPreset) { _, _ in
            colorRevision += 1
        }
        .onChange(of: customColorData) { _, _ in
            colorRevision += 1
        }
        .onChange(of: outlineEnabled) { _, _ in
            colorRevision += 1
        }
        .onDisappear {
            cancelAllTasks()
        }
    }

    // MARK: - State Content Router

    @ViewBuilder
    private var panelContent: some View {
        switch displayState {
        case .docked, .touch:
            dockedContent
        case .peek:
            peekContent
        case .open:
            openHomeContent
        case .shelf:
            shelfContent
        }
    }

    // MARK: - State 1 & 2: Docked (44x150) & Touch (48x156)

    private var isSideSystemHUDActive: Bool {
        coordinator.sneakPeek.show && (
            coordinator.sneakPeek.type == .volume
            || coordinator.sneakPeek.type == .brightness
            || coordinator.sneakPeek.type == .backlight
            || coordinator.sneakPeek.type == .mic
        )
    }

    private var isSideBatteryNotificationActive: Bool {
        coordinator.expandingView.show && coordinator.expandingView.type == .battery && showPowerStatusNotifications
    }

    private var isSideMusicSneakPeekActive: Bool {
        (coordinator.sneakPeek.show && coordinator.sneakPeek.type == .music)
            || (coordinator.expandingView.show && coordinator.expandingView.type == .music)
    }

    @ViewBuilder
    private var dockedContent: some View {
        let s = min(LiquidDragConfig.clampedScale(sideSmallWidthScale), LiquidDragConfig.clampedScale(sideSmallHeightScale))
        if isSideSystemHUDActive {
            SideVerticalHUDView(
                type: $coordinator.sneakPeek.type,
                value: $coordinator.sneakPeek.value,
                icon: $coordinator.sneakPeek.icon,
                theme: theme,
                widthScale: sideSmallWidthScale,
                heightScale: sideSmallHeightScale,
                reduceMotion: reduceMotion
            )
            .environmentObject(vm)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .transition(.opacity)
        } else if isSideBatteryNotificationActive {
            VStack(spacing: round(6 * s)) {
                BoringBatteryView(
                    batteryWidth: round(24 * s),
                    isCharging: batteryModel.isCharging,
                    isInLowPowerMode: batteryModel.isInLowPowerMode,
                    isPluggedIn: batteryModel.isPluggedIn,
                    levelBattery: batteryModel.levelBattery,
                    isForNotification: true
                )
                Text(batteryModel.statusText)
                    .font(.system(size: round(8.5 * s), weight: .medium))
                    .foregroundStyle(theme.primaryText)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .transition(.opacity)
        } else if isSideMusicSneakPeekActive {
            VStack(spacing: round(6 * s)) {
                artworkOrGlyph(size: round(28 * s), cornerRadius: round(7 * s))
                Text(musicManager.songTitle.isEmpty ? "Music" : musicManager.songTitle)
                    .font(.system(size: round(8.5 * s), weight: .semibold))
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .transition(.opacity)
        } else {
            VStack(spacing: 0) {
                Spacer(minLength: round(8 * s))

                artworkOrGlyph(size: round(30 * s), cornerRadius: round(7 * s))

                dividerLine(width: round(24 * s))
                    .padding(.vertical, round(10 * s))

                if hasActiveMusic {
                    SideWaveformView(
                        isPlaying: musicManager.isPlaying,
                        color: theme.waveformColor,
                        barCount: 5,
                        barHeight: round(16 * s),
                        reduceMotion: reduceMotion
                    )
                    Spacer(minLength: round(10 * s))
                } else {
                    Spacer(minLength: round(12 * s))
                }

                if showBatteryIndicator {
                    compactBatteryStack
                }

                Spacer(minLength: round(10 * s))
            }
            .padding(.horizontal, round(6 * s))
        }
    }

    // MARK: - State 3: Peek (Scalable, default 120x224)

    private var peekContent: some View {
        let s = min(LiquidDragConfig.clampedScale(sideBigWidthScale), LiquidDragConfig.clampedScale(sideBigHeightScale))
        return VStack(spacing: round(8 * s)) {
            artworkOrGlyph(size: round(48 * s), cornerRadius: round(10 * s))

            songMetaView(titleSize: round(12 * s), artistSize: round(10 * s))

            playbackControls(iconSize: round(12 * s), playSize: round(15 * s), spacing: round(14 * s))

            if hasActiveMusic {
                SideWaveformView(
                    isPlaying: musicManager.isPlaying,
                    color: theme.waveformColor,
                    barCount: 9,
                    barHeight: round(14 * s),
                    reduceMotion: reduceMotion
                )
            }

            dividerLine(width: round(88 * s))

            inlineBatteryRow
        }
        .padding(.horizontal, round(10 * s))
        .padding(.vertical, round(14 * s))
    }

    // MARK: - State 4: Open Home (Scalable, default 150x316)

    private var openHomeContent: some View {
        let s = min(LiquidDragConfig.clampedScale(sideBigWidthScale), LiquidDragConfig.clampedScale(sideBigHeightScale))
        return VStack(spacing: round(10 * s)) {
            sideHeaderBar

            if showOpenNotchHUD && isSideSystemHUDActive {
                OpenNotchHUD(
                    type: $coordinator.sneakPeek.type,
                    value: $coordinator.sneakPeek.value,
                    icon: $coordinator.sneakPeek.icon
                )
                .scaleEffect(0.84)
                .frame(height: 26)
                .transition(.opacity)
            }

            if showCalendar && showCalendarPane {
                CalendarView(compact: true, height: max(150, round(200 * s)))
                    .environmentObject(vm)
                    .onHover { vm.isHoveringCalendar = $0 }
                    .reportSideInteractiveRect(id: "sideCalendar", vm: vm)
            } else {
                if showMirror && vm.isCameraExpanded {
                    CameraPreviewView(webcamManager: webcamManager)
                        .environmentObject(vm)
                        .frame(width: round(76 * s), height: round(76 * s))
                        .reportSideInteractiveRect(id: "sideCameraPreview", vm: vm)
                } else {
                    artworkOrGlyph(size: round(64 * s), cornerRadius: round(12 * s))
                }

                songMetaView(titleSize: round(13 * s), artistSize: round(11 * s))

                if hasActiveMusic {
                    progressSection
                }

                playbackControls(iconSize: round(13 * s), playSize: round(17 * s), spacing: round(18 * s))

                if hasActiveMusic {
                    SideWaveformView(
                        isPlaying: musicManager.isPlaying,
                        color: theme.waveformColor,
                        barCount: 11,
                        barHeight: round(14 * s),
                        reduceMotion: reduceMotion
                    )
                } else {
                    Spacer(minLength: round(8 * s))
                }
            }

            Spacer(minLength: 0)

            dividerLine(width: round(118 * s))

            inlineBatteryRow
        }
        .padding(.horizontal, round(12 * s))
        .padding(.vertical, round(14 * s))
    }

    // MARK: - State 5: Shelf (150x316)

    private var shelfContent: some View {
        VStack(spacing: 10) {
            sideHeaderBar

            if shelfVM.isEmpty {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        vm.dragDetectorTargeting ? Color.accentColor : theme.dividerColor,
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [6, 5])
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: "tray.and.arrow.down.fill")
                                .font(.system(size: 22))
                                .foregroundStyle(theme.primaryText.opacity(0.85))
                            Text("Drop files here")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(theme.secondaryText)
                                .multilineTextAlignment(.center)
                        }
                        .padding(10)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { shelfSelection.clear() }
            } else {
                ScrollView(.vertical) {
                    VStack(spacing: 8) {
                        ForEach(shelfVM.items) { item in
                            ShelfItemView(item: item)
                                .environmentObject(quickLookService)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.never)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .reportSideInteractiveRect(id: "shelfItems", vm: vm)

                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        vm.dragDetectorTargeting ? Color.accentColor : theme.dividerColor,
                        style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
                    )
                    .frame(height: 34)
                    .overlay {
                        HStack(spacing: 5) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 11))
                            Text("Drop files")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(theme.secondaryText)
                    }
            }

            inlineBatteryRow
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
    }

    // MARK: - Shared Subviews

    private var sideHeaderBar: some View {
        let btnSize: CGFloat = (showCalendar || showMirror) ? 21 : 24
        let tabW: CGFloat = (showCalendar || showMirror) ? 22 : 26
        let tabH: CGFloat = (showCalendar || showMirror) ? 20 : 22
        let iconSz: CGFloat = (showCalendar || showMirror) ? 10 : 11

        let tabsGroup = HStack(spacing: (showCalendar || showMirror) ? 2 : 4) {
            sideTabButton(icon: "house.fill", label: "Home", target: .home, width: tabW, height: tabH, iconSize: iconSz)
            sideTabButton(icon: "tray.fill", label: "Shelf", target: .shelf, width: tabW, height: tabH, iconSize: iconSz)
            if showCalendar {
                Button {
                    withAnimation(stateAnimation) {
                        coordinator.currentView = .home
                        setState(.open)
                        showCalendarPane.toggle()
                    }
                } label: {
                    Image(systemName: "calendar")
                        .font(.system(size: iconSz, weight: .semibold))
                        .foregroundStyle(showCalendarPane ? theme.primaryText : theme.secondaryText)
                        .frame(width: tabW, height: tabH)
                        .background(
                            Capsule()
                                .fill(showCalendarPane ? theme.subtleSurface : .clear)
                        )
                }
                .buttonStyle(.plain)
                .help("Calendar & Reminders")
                .reportSideInteractiveRect(id: "tab_Calendar", vm: vm)
            }
        }

        let utilityGroup = HStack(spacing: 3) {
            if showMirror {
                Button {
                    withAnimation(stateAnimation) {
                        showCalendarPane = false
                        coordinator.currentView = .home
                        setState(.open)
                    }
                    vm.toggleCameraPreview()
                } label: {
                    Image(systemName: "web.camera")
                        .font(.system(size: iconSz, weight: .medium))
                        .foregroundStyle(vm.isCameraExpanded ? theme.primaryText : theme.secondaryText)
                        .frame(width: btnSize, height: btnSize)
                        .background(Circle().fill(theme.subtleSurface))
                }
                .buttonStyle(.plain)
                .help("Camera Mirror")
                .reportSideInteractiveRect(id: "headerCamera", vm: vm)
            }

            Button {
                DispatchQueue.main.async {
                    SettingsWindowController.shared.showWindow()
                }
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: iconSz, weight: .medium))
                    .foregroundStyle(theme.secondaryText)
                    .frame(width: btnSize, height: btnSize)
                    .background(Circle().fill(theme.subtleSurface))
            }
            .buttonStyle(.plain)
            .help("Settings")
            .reportSideInteractiveRect(id: "headerSettings", vm: vm)
        }

        return HStack(spacing: 4) {
            if isRightEdge {
                utilityGroup
                Spacer(minLength: 2)
                tabsGroup
            } else {
                tabsGroup
                Spacer(minLength: 2)
                utilityGroup
            }
        }
        .overlay {
            Color.clear
                .frame(width: 24, height: 18)
                .overlay(NotchWindowDragHandle())
                .help("Drag to move notch (or Option-drag anywhere)")
        }
    }

    private func sideTabButton(
        icon: String,
        label: String,
        target: NotchViews,
        width: CGFloat = 26,
        height: CGFloat = 22,
        iconSize: CGFloat = 11
    ) -> some View {
        let isActive = coordinator.currentView == target && !showCalendarPane
        return Button {
            withAnimation(stateAnimation) {
                showCalendarPane = false
                coordinator.currentView = target
                setState(target == .shelf ? .shelf : .open)
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(isActive ? theme.primaryText : theme.secondaryText)
                .frame(width: width, height: height)
                .background(
                    Capsule()
                        .fill(isActive ? theme.subtleSurface : .clear)
                )
        }
        .buttonStyle(.plain)
        .help(label)
        .reportSideInteractiveRect(id: "tab_\(label)", vm: vm)
    }

    @ViewBuilder
    private func artworkOrGlyph(size: CGFloat, cornerRadius: CGFloat) -> some View {
        if hasActiveMusic {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            Image("logo")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    private func songMetaView(titleSize: CGFloat, artistSize: CGFloat) -> some View {
        VStack(spacing: 2) {
            Text(hasActiveMusic ? (musicManager.songTitle.isEmpty ? "Unknown Title" : musicManager.songTitle) : "Nothing Playing")
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(theme.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)

            if hasActiveMusic && !musicManager.artistName.isEmpty {
                Text(musicManager.artistName)
                    .font(.system(size: artistSize, weight: .regular))
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity)
            }
        }
        .multilineTextAlignment(.center)
    }

    private func playbackControls(iconSize: CGFloat, playSize: CGFloat, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            Button {
                MusicManager.shared.previousTrack()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: iconSize, weight: .medium))
                    .foregroundStyle(hasActiveMusic ? theme.primaryText : theme.secondaryText)
            }
            .buttonStyle(.plain)

            Button {
                MusicManager.shared.togglePlay()
            } label: {
                Image(systemName: musicManager.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: playSize, weight: .semibold))
                    .foregroundStyle(theme.primaryText)
            }
            .buttonStyle(.plain)

            Button {
                MusicManager.shared.nextTrack()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: iconSize, weight: .medium))
                    .foregroundStyle(hasActiveMusic ? theme.primaryText : theme.secondaryText)
            }
            .buttonStyle(.plain)
        }
        .reportSideInteractiveRect(id: "playbackControls", vm: vm)
    }

    private var progressSection: some View {
        TimelineView(.animation(minimumInterval: (musicManager.isPlaying && !vm.isScrubbingSideProgress) ? 0.25 : nil)) { timeline in
            let currentElapsed: Double = {
                if vm.isScrubbingSideProgress {
                    return scrubValue
                }
                guard musicManager.elapsedTime >= 0 else { return 0 }
                guard musicManager.isPlaying else { return musicManager.elapsedTime }
                let delta = timeline.date.timeIntervalSince(musicManager.timestampDate)
                let est = musicManager.elapsedTime + delta * musicManager.playbackRate
                return min(max(est, 0), max(musicManager.songDuration, 1))
            }()
            let totalDuration = max(musicManager.songDuration, 0)
            let progress = totalDuration > 0 ? min(max(currentElapsed / totalDuration, 0), 1) : 0

            VStack(spacing: 4) {
                GeometryReader { geo in
                    let w = max(1, geo.size.width)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(theme.progressTrack)
                            .frame(height: vm.isScrubbingSideProgress ? 6 : 4)
                        Capsule()
                            .fill(theme.progressFill)
                            .frame(width: w * progress, height: vm.isScrubbingSideProgress ? 6 : 4)
                    }
                    .frame(height: 12)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { gesture in
                                vm.isScrubbingSideProgress = true
                                let ratio = min(max(gesture.location.x / w, 0), 1)
                                scrubValue = ratio * totalDuration
                            }
                            .onEnded { gesture in
                                let ratio = min(max(gesture.location.x / w, 0), 1)
                                let target = ratio * totalDuration
                                scrubValue = target
                                lastSeekTime = Date()
                                MusicManager.shared.seek(to: target)
                                vm.isScrubbingSideProgress = false
                            }
                    )
                }
                .frame(height: 12)
                .reportSideInteractiveRect(id: "progressSlider", vm: vm)

                HStack {
                    Text(formatTime(currentElapsed))
                    Spacer()
                    Text(formatTime(totalDuration))
                }
                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                .foregroundStyle(theme.secondaryText)
            }
            .onChange(of: timeline.date) { _, _ in
                guard !vm.isScrubbingSideProgress,
                      Date().timeIntervalSince(lastSeekTime) > 0.5 else { return }
                scrubValue = currentElapsed
            }
        }
    }

    private func dividerLine(width: CGFloat) -> some View {
        Rectangle()
            .fill(theme.dividerColor)
            .frame(width: width, height: 1)
    }

    private var compactBatteryStack: some View {
        let level = Int(batteryModel.levelBattery)
        return VStack(spacing: 3) {
            sideBatteryIcon
            if showBatteryPercentage {
                Text("\(level)%")
                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var inlineBatteryRow: some View {
        if showBatteryIndicator {
            let level = Int(batteryModel.levelBattery)
            HStack(spacing: 5) {
                sideBatteryIcon
                if showBatteryPercentage {
                    Text("\(level)%")
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(theme.primaryText)
                        .lineLimit(1)
                }
            }
        }
    }

    private var sideBatteryIcon: some View {
        let iconName: String
        if showPowerStatusIcons && batteryModel.isCharging {
            iconName = "battery.100percent.bolt"
        } else if batteryModel.levelBattery >= 85 {
            iconName = "battery.100percent"
        } else if batteryModel.levelBattery >= 60 {
            iconName = "battery.75percent"
        } else if batteryModel.levelBattery >= 35 {
            iconName = "battery.50percent"
        } else {
            iconName = "battery.25percent"
        }

        let tint: Color
        if showPowerStatusIcons && (batteryModel.isCharging || batteryModel.isPluggedIn) {
            tint = theme.waveformColor
        } else if batteryModel.isInLowPowerMode {
            tint = .yellow
        } else if batteryModel.levelBattery <= 20 {
            tint = .red
        } else {
            tint = theme.primaryText
        }

        return Image(systemName: iconName)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(tint)
    }

    // MARK: - Interaction Logic

    private func setState(_ newState: SideNotchDisplayState) {
        guard vm.sideDisplayState != newState else { return }
        withAnimation(stateAnimation) {
            vm.sideDisplayState = newState
        }
    }

    private func handleHover(_ hovering: Bool) {
        guard !coordinator.firstLaunch, !coordinator.isDraggingWindow, !vm.isSidePointerDown else { return }
        isHovered = hovering
        closeTask?.cancel()

        if hovering {
            if displayState == .docked {
                if enableHaptics {
                    hoverHaptics.toggle()
                }
                setState(.touch)
                peekTask?.cancel()
                guard openNotchOnHover else { return }
                let delay = max(0.1, minimumHoverDuration)
                peekTask = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(delay))
                    guard !Task.isCancelled,
                          self.isHovered,
                          !self.vm.isSidePointerDown,
                          !self.coordinator.isDraggingWindow else { return }
                    if self.displayState == .touch {
                        self.setState(.peek)
                    }
                }
            }
        } else {
            peekTask?.cancel()
            guard !vm.isSidePointerDown,
                  !vm.isScrubbingSideProgress,
                  !vm.anyDropZoneTargeting,
                  !SharingStateManager.shared.preventNotchClose else { return }

            closeTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(140))
                guard !Task.isCancelled,
                      !self.isHovered,
                      !self.vm.isSidePointerDown,
                      !self.coordinator.isDraggingWindow,
                      !self.vm.isScrubbingSideProgress,
                      !self.vm.anyDropZoneTargeting,
                      !SharingStateManager.shared.preventNotchClose else { return }

                if self.vm.notchState == .open {
                    withAnimation(self.stateAnimation) {
                        self.vm.close()
                    }
                } else {
                    self.setState(.docked)
                }
            }
        }
    }

    private func handleDropTargetingChanged(_ isTargeted: Bool) {
        dropDebounceTask?.cancel()
        if isTargeted {
            peekTask?.cancel()
            closeTask?.cancel()
            withAnimation(stateAnimation) {
                coordinator.currentView = .shelf
                if vm.notchState == .closed {
                    vm.open()
                }
                vm.sideDisplayState = .shelf
            }
            return
        }

        dropDebounceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            if vm.dropEvent {
                vm.dropEvent = false
                return
            }
            if !isHovered && !vm.isScrubbingSideProgress && !SharingStateManager.shared.preventNotchClose {
                withAnimation(stateAnimation) {
                    vm.close()
                }
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard !shelfSelection.isDragging else { return false }
        vm.dropEvent = true
        shelfVM.load(providers)
        withAnimation(stateAnimation) {
            coordinator.currentView = .shelf
            if vm.notchState == .closed {
                vm.open()
            }
            vm.sideDisplayState = .shelf
        }
        return true
    }

    private func updateQuickLookSelection() {
        guard quickLookService.isQuickLookOpen && !shelfSelection.selectedIDs.isEmpty else { return }
        let selectedItems = shelfSelection.selectedItems(in: shelfVM.items)
        let urls: [URL] = selectedItems.compactMap { item in
            if let fileURL = item.fileURL { return fileURL }
            if case .link(let url) = item.kind { return url }
            return nil
        }
        if !urls.isEmpty {
            quickLookService.updateSelection(urls: urls)
        }
    }

    private func cancelAllTasks() {
        peekTask?.cancel()
        closeTask?.cancel()
        dropDebounceTask?.cancel()
    }

    private func formatTime(_ seconds: Double) -> String {
        let clamped = max(0, Int(seconds.rounded(.down)))
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

// MARK: - Side Vertical System HUD (Volume / Brightness / Backlight / Mic)

private struct SideVerticalHUDView: View {
    @EnvironmentObject var vm: BoringViewModel
    @Binding var type: SneakContentType
    @Binding var value: CGFloat
    @Binding var icon: String

    let theme: SideNotchTheme
    let widthScale: Double
    let heightScale: Double
    let reduceMotion: Bool

    @Default(.showClosedNotchHUDPercentage) private var showPercentage
    @Default(.systemEventIndicatorUseAccent) private var useAccent
    @Default(.enableGradient) private var enableGradient
    @Default(.systemEventIndicatorShadow) private var enableGlow

    @State private var isDragging: Bool = false

    private var ws: CGFloat {
        LiquidDragConfig.clampedScale(widthScale)
    }

    private var hs: CGFloat {
        LiquidDragConfig.clampedScale(heightScale)
    }

    private var uniformScale: CGFloat {
        min(ws, hs)
    }

    private var clampedValue: CGFloat {
        min(max(value, 0), 1)
    }

    private var isInteractiveLevel: Bool {
        type == .volume || type == .brightness
    }

    private var barWidth: CGFloat {
        let base = max(6, round(8 * ws))
        return isDragging ? base + 2 : base
    }

    private var fillStyle: AnyShapeStyle {
        let primaryColor: Color = useAccent ? Color.effectiveAccent : theme.progressFill
        if enableGradient {
            let bottomColor: Color = useAccent
                ? Color.effectiveAccent.ensureMinimumBrightness(factor: 0.25)
                : theme.progressFill.opacity(0.35)
            return AnyShapeStyle(
                LinearGradient(
                    colors: [primaryColor, bottomColor],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        return AnyShapeStyle(primaryColor)
    }

    private var glowColor: Color {
        guard enableGlow, clampedValue > 0 else { return .clear }
        if useAccent {
            return Color.effectiveAccent.ensureMinimumBrightness(factor: 0.7)
        }
        return theme.progressFill.opacity(theme.isLightBackground ? 0.35 : 0.65)
    }

    private var levelAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.12) : .smooth(duration: 0.18)
    }

    var body: some View {
        let verticalPadding = max(14, round(14 * hs))
        let spacing = round(9 * uniformScale)

        VStack(spacing: spacing) {
            if type == .mic {
                Spacer(minLength: 0)
                hudIcon
                Text(clampedValue > 0 ? "On" : "Off")
                    .font(.system(size: round(12 * uniformScale), weight: .bold))
                    .foregroundStyle(clampedValue > 0 ? theme.primaryText : theme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .contentTransition(.interpolate)
                Spacer(minLength: 0)
            } else {
                hudIcon

                if isInteractiveLevel {
                    verticalBar
                        .frame(maxHeight: .infinity)
                        .reportSideInteractiveRect(id: "sideHUDProgressBar", vm: vm)
                } else {
                    verticalBar
                        .frame(maxHeight: .infinity)
                }

                if showPercentage {
                    Text("\(Int((clampedValue * 100).rounded()))%")
                        .font(.system(size: round(12 * uniformScale), weight: .bold).monospacedDigit())
                        .foregroundStyle(theme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                        .padding(.horizontal, 3)
                        .contentTransition(.numericText())
                }
            }
        }
        .padding(.vertical, verticalPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .animation(levelAnimation, value: clampedValue)
        .onDisappear {
            if isDragging {
                isDragging = false
                vm.isScrubbingSideProgress = false
            }
        }
    }

    private var hudIcon: some View {
        let size = round(20 * uniformScale)
        return Image(systemName: resolvedSymbolName)
            .font(.system(size: size, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(theme.primaryText)
            .opacity((type == .volume || type == .mic) && clampedValue <= 0.001 ? 0.72 : 1.0)
            .contentTransition(.interpolate)
            .frame(width: size + 4, height: size + 2, alignment: .center)
    }

    private var resolvedSymbolName: String {
        switch type {
        case .volume:
            if clampedValue <= 0.001 {
                return icon.contains("slash") ? icon : "speaker.slash.fill"
            }
            if !icon.isEmpty {
                return icon
            }
            if clampedValue < 0.34 {
                return "speaker.wave.1.fill"
            } else if clampedValue < 0.67 {
                return "speaker.wave.2.fill"
            } else {
                return "speaker.wave.3.fill"
            }
        case .brightness:
            return clampedValue > 0.6 ? "sun.max.fill" : "sun.min.fill"
        case .backlight:
            return clampedValue > 0.5 ? "light.max" : "light.min"
        case .mic:
            return clampedValue > 0.001 ? "mic.fill" : "mic.slash.fill"
        default:
            return "speaker.wave.2.fill"
        }
    }

    private var verticalBar: some View {
        GeometryReader { geo in
            let trackHeight = max(0, geo.size.height)
            let fillHeight = clampedValue <= 0.001 ? 0 : max(0, min(trackHeight * clampedValue, trackHeight))

            ZStack {
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(theme.progressTrack)
                        .frame(width: barWidth, height: trackHeight)

                    if fillHeight > 0 {
                        Capsule()
                            .fill(fillStyle)
                            .frame(width: barWidth, height: fillHeight)
                            .shadow(color: glowColor, radius: 6, x: 0, y: -1)
                    }
                }
                .animation(levelAnimation, value: isDragging)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isInteractiveLevel, trackHeight > 0 else { return }
                        if !isDragging {
                            isDragging = true
                        }
                        if !vm.isScrubbingSideProgress {
                            vm.isScrubbingSideProgress = true
                        }
                        let ratio = 1.0 - (gesture.location.y / trackHeight)
                        let newValue = min(max(ratio, 0), 1)
                        value = newValue
                        if type == .volume {
                            VolumeManager.shared.setAbsolute(Float32(newValue))
                        } else if type == .brightness {
                            BrightnessManager.shared.setAbsolute(value: Float32(newValue))
                        }
                    }
                    .onEnded { _ in
                        guard isInteractiveLevel else { return }
                        isDragging = false
                        vm.isScrubbingSideProgress = false
                    }
            )
        }
        .frame(width: max(24, barWidth + 14))
    }
}

private struct SideWaveformView: View {
    let isPlaying: Bool
    let color: Color
    let barCount: Int
    let barHeight: CGFloat
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: (isPlaying && !reduceMotion) ? 0.14 : nil)) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate * 5.0
            HStack(spacing: 2.5) {
                ForEach(0..<barCount, id: \.self) { index in
                    let height: CGFloat = {
                        guard isPlaying && !reduceMotion else {
                            let restPattern: [CGFloat] = [0.35, 0.55, 0.42, 0.65, 0.38]
                            return max(4, barHeight * restPattern[index % restPattern.count])
                        }
                        let wave = abs(sin(phase + Double(index) * 0.78))
                        let secondary = abs(cos(phase * 0.65 + Double(index) * 1.15))
                        return max(4, barHeight * (0.25 + 0.75 * CGFloat((wave + secondary) / 2.0)))
                    }()

                    Capsule()
                        .fill(color)
                        .frame(width: 2.5, height: height)
                }
            }
            .frame(height: barHeight)
        }
    }
}

private func rectsApproximatelyEqual(_ lhs: CGRect?, _ rhs: CGRect) -> Bool {
    guard let lhs = lhs else { return false }
    return abs(lhs.origin.x - rhs.origin.x) <= 0.5
        && abs(lhs.origin.y - rhs.origin.y) <= 0.5
        && abs(lhs.size.width - rhs.size.width) <= 0.5
        && abs(lhs.size.height - rhs.size.height) <= 0.5
}

private extension View {
    func reportTopInteractiveRect(id: String, vm: BoringViewModel) -> some View {
        background {
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        let rect = geo.frame(in: .global)
                        if !rectsApproximatelyEqual(vm.topInteractiveRects[id], rect) {
                            vm.topInteractiveRects[id] = rect
                        }
                    }
                    .onChange(of: geo.frame(in: .global)) { _, rect in
                        if !rectsApproximatelyEqual(vm.topInteractiveRects[id], rect) {
                            vm.topInteractiveRects[id] = rect
                        }
                    }
                    .onDisappear { vm.topInteractiveRects.removeValue(forKey: id) }
            }
        }
    }

    func reportSideInteractiveRect(id: String, vm: BoringViewModel) -> some View {
        background {
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        let rect = geo.frame(in: .global)
                        if !rectsApproximatelyEqual(vm.sideInteractiveRects[id], rect) {
                            vm.sideInteractiveRects[id] = rect
                        }
                    }
                    .onChange(of: geo.frame(in: .global)) { _, rect in
                        if !rectsApproximatelyEqual(vm.sideInteractiveRects[id], rect) {
                            vm.sideInteractiveRects[id] = rect
                        }
                    }
                    .onDisappear { vm.sideInteractiveRects.removeValue(forKey: id) }
            }
        }
    }
}

#Preview {
    let vm = BoringViewModel()
    vm.open()
    return ContentView()
        .environmentObject(vm)
        .frame(width: vm.notchSize.width, height: vm.notchSize.height)
}
