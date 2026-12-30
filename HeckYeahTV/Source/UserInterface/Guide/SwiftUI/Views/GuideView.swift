//
//  GuideView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/23/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

/// The program guide (iOS and macOS): a hero band showing the selected program, and below it a time grid where each
/// program block's left and right edges sit on its start and end times.
///
/// The guide is an opaque dark surface; the video keeps playing (and is heard) behind it.
///
/// tvOS uses the UIKit guide (GuideViewController) instead.
struct GuideView: View {
    
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    /// The time ruler's left edge, fixed when the guide opens.  The timeline starts here, and only programs that ended
    /// before it are deleted, so the leading edge has no gaps.
    @State private var guideStart: Date
    @State private var model: GuideModel
    
    /// Pins the guide's start time once, at open, so the grid doesn't slide around while you browse.
    init() {
        let guideStart = ProgramRequestWindow.guideStart()
        _guideStart = State(initialValue: guideStart)
        _model = State(initialValue: GuideModel(origin: guideStart))
    }
    
#if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
#endif
    
    private let screenName = ScreenName.guide
    
    /// The guide's height, for picking the regular layout's hero size.
    @State private var guideHeight: CGFloat = 0
    
    /// iPhone landscape, iPhone portrait, short window, or the full regular layout, in that order of checking.
    private var metrics: GuideMetrics {
#if os(iOS)
        if verticalSizeClass == .compact {
            return .compactLandscape
        }
        if horizontalSizeClass == .compact {
            return .compactPortrait
        }
#endif
        // A short iPad or Mac window: the full hero would take too much of the height (iPadOS still reports a regular
        // vertical size class for a short window, so this goes by the measured height).
        if guideHeight > 0, guideHeight < GuideMetrics.compactHeroBelowGuideHeight {
            return GuideMetrics.regular.withCompactHero()
        }
        return .regular
    }
    
    var body: some View {
        let metrics = metrics
        
        let hasChannels = swiftDataController.channelBundleMap.mapCount > 0
        
        VStack(spacing: 0) {
            // Nothing in the guide, nothing to show in the hero.  (In iPhone landscape MenuPickerView brings the
            // navigation bar back, so the menu and close buttons stay reachable.)
            if hasChannels {
                GuideHeroView(metrics: metrics, model: model)
            }
            
            Group {
                if hasChannels {
                    GuideGridView(metrics: metrics, model: model)
                } else if let category = swiftDataController.guideCategory {
                    NoChannelsForCategory(category: category)
                } else if swiftDataController.showFavoritesOnly {
                    NoChannelsFavorites()
                } else {
                    NoChannelsInChannelBundle()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { width in
                updateLayout(viewportWidth: width, metrics: metrics)
            }
            .onChange(of: metrics) { _, newMetrics in
                updateLayout(viewportWidth: model.lastViewportWidth, metrics: newMetrics)
            }
        }
        // The hero's size doesn't change the guide's total height, so this can't feed back on itself.
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            guideHeight = height
        }
        .background(GuideColors.surface.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        // The menu's Remove from Bundle asks first.
        .alert(GuideMenuItem.removeConfirmationTitle(channelTitle: model.pendingRemoval?.channelTitle,
                                                     bundleName: model.selectedBundleName),
               isPresented: isRemovalPending,
               presenting: model.pendingRemoval) { request in
            Button(GuideMenuItem.removeConfirmationButton, role: .destructive) {
                model.removeFromBundle(request.channelId)
            }
            Button("Cancel", role: .cancel) { }
        } message: { _ in
            Text(GuideMenuItem.removeConfirmationMessage)
        }
        .task {
            swiftDataController.deletePastChannelPrograms(endingBefore: guideStart)
            await model.loadLatestProgramEnd()
        }
        .task {
            await model.selectPlayingChannel()
        }
        .task {
            // Keep the clock, now line and progress bars current: tick at the top of every minute.
            while not(Task.isCancelled) {
                model.tick()
                let seconds = 60 - Calendar.current.component(.second, from: .now)
                try? await Task.sleep(for: .seconds(seconds))
            }
        }
        // On the whole Guide, so it's logged even when the Guide is empty (NoChannelsFavorites also logs "guide_empty").
        .trackScreen(screenName)
    }
    
    /// Shows the Remove from Bundle confirmation while the model has a request; dismissing it clears the request.
    private var isRemovalPending: Binding<Bool> {
        Binding {
            model.pendingRemoval != nil
        } set: { isPresented in
            if not(isPresented) {
                model.pendingRemoval = nil
            }
        }
    }
    
    /// Tells the model how wide the grid is, so it can work out the scale and how much timeline to show.
    private func updateLayout(viewportWidth: CGFloat, metrics: GuideMetrics) {
        model.updateLayout(viewportWidth: viewportWidth,
                           channelColumnWidth: metrics.channelColumnWidth,
                           pointsPerMinute: metrics.pointsPerMinute(viewportWidth: viewportWidth))
    }
}

//MARK: - PREVIEWS

/// Points the program repository at the injected (mock) SwiftData store.  Call after injecting the mock controller.
@MainActor
private func injectPreviewProgramRepository() {
    let container = InjectedValues[\.swiftDataController].container
    InjectedValues[\.channelProgramRepository] = LocalChannelProgramRepository(modelContainer: container)
}

#if !os(tvOS)
#Preview("GuideView") {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()

    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    injectPreviewProgramRepository()
    
    // Playing a channel with guide data, so the hero starts on its current program.
    let swiftDataController = InjectedValues[\.swiftDataController]
    swiftDataController.selectedChannel = swiftDataController.channel(for: swiftDataController.channelBundleMap.channelIds[1])
    
    return GuideView()
}

#Preview("GuideView – short window") {
    // A short iPad or Mac window: the regular layout with the short hero.
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()

    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    injectPreviewProgramRepository()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    swiftDataController.selectedChannel = swiftDataController.channel(for: swiftDataController.channelBundleMap.channelIds[1])
    
    return GuideView()
        .frame(height: 460)
}
#endif
