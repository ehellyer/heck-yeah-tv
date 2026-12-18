//
//  MainAppContentView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/18/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

/// The main screen, layer cake style: the video at the bottom, then (DEBUG) the player debug panel, the app menu, the
/// play/pause badge, and on top the invisible `MenuActivationView` that opens the menu.  The program carousel floats
/// over everything.  iOS presents the menu as a full-screen cover instead of a layer.
struct MainAppContentView: View {
    
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var fadeTask: Task<Void, Never>?
    @State private var showPlayPauseButton = false
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var inactivityMonitor = MenuInactivityMonitor()
    @Environment(\.scenePhase) private var scenePhase
    
    // Focus states
    enum FocusedSection: Hashable {
        case activationView
        case guide
        case channelPrograms
    }
    
    @FocusState private var focusedSection: FocusedSection?
    
    // Focus scopes (Namespace) for isolating focus between activation views, guide and channel programs
    @Namespace private var activationScope
    @Namespace private var guideScope
    @Namespace private var channelProgramsScope
    
    var body: some View {
        // Alignment required to layout the play/pause button in the bottom left corner.
        ZStack(alignment: .bottomLeading)  {
            
            
            // Stream Player - Automatically switches between VLC (HDHomeRun) and AVPlayer (IPTV)
            UnifiedPlayerView()
                .zIndex(0)
                .ignoresSafeArea()
                .accessibilityHidden(true)
                .allowsHitTesting(false)
                .focusable(false)

#if DEBUG
            // DEBUG only: player debug panel (toggled by the ladybug button in PlayerOverlay).
            // A separate layer from UnifiedPlayerView, which ignores the safe area, so the panel stays clear of the status bar and Dynamic Island.
            PlayerDebugPanel()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .accessibilityHidden(true)
                .focusable(false)
#if os(tvOS)
                // On tvOS, below the app menu (5) and MenuActivationView (40).  tvOS won't focus a view that another view
                // covers, so a panel on top blocked focus on the sidebar under it.  It still shows over the video, and
                // through the Player section.
                .zIndex(4)
#else
                .zIndex(60)
#endif
#endif
            
#if os(macOS)
            if appState.showAppMenu {
                AppMenuView()
                    .presentationBackground(.clear)
                    .zIndex(5)
                    .background(Color.guideTransparency)
            }
#elseif os(tvOS)
            if appState.showAppMenu {
                AppMenuView()
                    .background(TransparentBackground())
                    .presentationBackground(.clear)
                    .zIndex(5)
                    .background(Color.guideTransparency)
                
                    .focusScope(guideScope)
                    // No programmatic focus on the whole menu here.  Focusing the container hands focus to its first focusable view,
                    // the sidebar, which keeps it expanded.  The TabView and the active section choose the initial focus instead.
                    .disabled(appState.showProgramDetailCarousel != nil) // Prevents focus jumping from ChannelProgramsCarousel to Guide in the background.
            }
#endif
            
            if showPlayPauseButton && appState.selectedTab != .playerControls {
                PlayPauseBadge()
            }
            
            if not(appState.showAppMenu) {
                MenuActivationView()
#if os(tvOS)
                    .focusScope(activationScope)
#endif
                    .focused($focusedSection, equals: .activationView)
                    .defaultFocus($focusedSection, .activationView)
                    .onAppear {
                        focusedSection = .activationView
                    }
                    .zIndex(40)
            }
        }
        // Reports user input app-wide to the inactivity monitor, which auto-dismisses the app menu.
        .background(
            MenuActivityHook(monitor: inactivityMonitor)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
                .focusable(false)
        )
#if os(iOS)
        .fullScreenCover(isPresented: $appState.showAppMenu) {
            AppMenuView()
                .background(TransparentBackground())
                .presentationBackground(.clear)
                .zIndex(5)
                .background(Color.guideTransparency)
                // The cover hogs the spotlight, so alerts from the views beneath it can't show.  It presents the new tuner prompt itself (e.g. after Settings > Refresh Devices).
                .newTunerPrompt(isActive: appState.showAppMenu)
        }
        
#endif
        .overlay {
            
            // Channel Programs Carousel
            if let channelProgram = appState.showProgramDetailCarousel {
                ChannelProgramsCarousel(channelProgram: channelProgram)
                    .zIndex(10)
#if os(tvOS)
                    .focusScope(channelProgramsScope)
                    .focused($focusedSection, equals: .channelPrograms)
                    .defaultFocus($focusedSection, .channelPrograms)
                    .onAppear {
                        focusedSection = .channelPrograms
                    }
                    .onDisappear {
                        //We can only get to the carousel from the guide, so return focus to guide.
                        focusedSection = .guide
                    }
#endif
            }
        }
        
        
#if os(tvOS)
        .onPlayPauseCommand {
            appState.isPlayerPaused.toggle()
        }
#endif
        
        .onChange(of: appState.isPlayerPaused, { _, newValue in
            updateShowPlayButtonToast(isPlayerPaused: newValue)
        })
        
        .onChange(of: scenePhase,  { _, newValue in
            // If app becomes not-active with the app navigation visible, dismiss the app navigation.
            if newValue != .active && appState.showAppMenu {
                appState.showAppMenu = false        // If presented, hides app menu.
                appState.showProgramDetailCarousel = nil  // If presented, hides program carousel.
            }
        })
        
        .onChange(of: appState.showAppMenu, { _, newValue in
            // Auto-dismiss the app menu after a period of inactivity.
            if newValue {
                inactivityMonitor.start()
            } else {
                inactivityMonitor.stop()
            }
        })

        .onAppear {
            showPlayPauseButton = appState.isPlayerPaused
            if appState.showAppMenu {
                inactivityMonitor.start()
            }
        }
    }
}

extension MainAppContentView {
    
    /// Updates the visibility of the transient “Play” toast in response to the player's pause state.
    ///
    /// When the player becomes paused, this presents the toast permanently. When the player
    /// becomes unpaused (i.e., playing), this shows the toast for a short duration and then
    /// hides it automatically.
    ///
    /// Behavior:
    /// - Cancels any in-flight toast task to avoid overlapping timers or stale UI updates.
    /// - If `isPlayerPaused` is `true`, sets `showPlayPauseButton` to `true` right away.
    /// - If `isPlayerPaused` is `false`, starts a new `Task` on the main actor that:
    ///   - Sets `showPlayPauseButton` to `true`.
    ///   - Waits approximately 2 seconds.
    ///   - Checks for cancellation to ensure newer state changes take precedence.
    ///   - Sets `showPlayPauseButton` to `false` if not cancelled.
    ///
    /// Concurrency:
    /// - The task runs on the main actor because it mutates view state.
    /// - Cancellation is used to guarantee that only the latest state transition controls the toast.
    ///
    /// - Parameter isPlayerPaused: The current paused state of the player.
    ///   - Pass `true` to show the "Paused" badge and keep it up.
    ///   - Pass `false` to show "Play" briefly and then hide it.
    private func updateShowPlayButtonToast(isPlayerPaused: Bool) {
        // Cancel any previous toast timer to prevent overlapping or stale state updates.
        fadeTask?.cancel()
        fadeTask = nil
        
        if isPlayerPaused == true {
            // When paused, ensure the toast is visible.
            showPlayPauseButton = true
        } else {
            // When playing, show the toast briefly, then hide it unless cancelled by a new state change.
            fadeTask = Task { @MainActor in
                showPlayPauseButton = true
                // Display the "Play" toast for 2 seconds.
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard !Task.isCancelled else { return }
                showPlayPauseButton = false
            }
        }
    }
}

// MARK: - Preview

#Preview("Light Mode") {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
//    let swiftDataController = InjectedValues[\.swiftDataController]
    
//    let selectedChannelId = swiftDataController.channelBundleMap.map[3]
    
    return ZStack {
        //Color.yellow.ignoresSafeArea()
        
        MainAppContentView()
            .background(Color.clear)
            .onAppear {
                //appState.selectedBundleChannel = selectedChannelId
                appState.showAppMenu = false
            }
            .environment(\.colorScheme, .light)
    }
}

#Preview("Dark Mode") {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    let channelId = swiftDataController.channelBundleMap.channelIds[2]
    let selectedChannel = swiftDataController.channel(for: channelId)
    
    return ZStack {
        //Color.yellow.ignoresSafeArea()
        
        MainAppContentView()
            .background(Color.clear)
            .onAppear {
                swiftDataController.selectedChannel = selectedChannel
                appState.showAppMenu = true
            }
            .environment(\.colorScheme, .dark)
    }
}

