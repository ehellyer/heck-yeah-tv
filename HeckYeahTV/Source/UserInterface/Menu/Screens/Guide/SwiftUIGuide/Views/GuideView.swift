//
//  GuideView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/23/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

struct GuideView: View {
    
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var rebuildChannelBundleMapTask: Task<Void, Never>? = nil
    @State private var scrollToSelectedTask: Task<Void, Never>? = nil
    @State private var guideWidth: CGFloat = 20 // Will update dynamically
    
    private let corner: CGFloat = 14
    private let hideGuideInfo: Bool = false
    private let screenName = ScreenName.guide

    private func isHorizontallyCompact(width: CGFloat) -> Bool {
        // Behave as compact when showing recents view.  This prevents the guide info to the right.
        if hideGuideInfo {
            return true
        }
        return width < 600
    }
    
    private var combinedFCWidth: CGFloat {
        return  AppStyle.FavoritesView.width +
        AppStyle.ChannelView.favButtonTrailing +
        AppStyle.ChannelView.minWidth
    }
    
    var body: some View {
        let compact = isHorizontallyCompact(width: guideWidth)
        
        ZStack {
            if swiftDataController.channelBundleMap.mapCount > 0 {
                
                //Guide content vertical scroll view.
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading,
                                   spacing: AppStyle.GuideView.rowSpacing) {
                            ForEach(swiftDataController.channelBundleMap.channelIds, id: \.self) { channelId in
                                HStack(alignment: .top,
                                       spacing: AppStyle.GuideView.programSpacing) {
                                    ChannelViewLoader(channelId: channelId, screenName: screenName)
                                        .id(channelId)
                                        .frame(minWidth: combinedFCWidth)
                                        .frame(width: (compact) ? nil : combinedFCWidth)
                                    
                                    if !compact {
                                        ChannelProgramListView(channelId: channelId)
                                    }
                                }
                            }
                        }
                    }
                    .contentMargins(.top, 5)
                    .contentMargins(.bottom, 5)
                    .background(
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { guideWidth = geo.size.width }
                                .onChange(of: geo.size.width) { _, newWidth in
                                    if guideWidth != newWidth {
                                        guideWidth = newWidth
                                    }
                                }
                        }
                    )
#if os(tvOS)
                    .focusSection()
#endif
                    .onAppear {
                        swiftDataController.deletePastChannelPrograms()
                        
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            scrollToSelected(proxy: proxy)
                        }
                    }
                    
                    .onChange(of: swiftDataController.channelBundleMap.mapCount) { _, _ in
                        scrollToSelected(proxy: proxy)
                    }
                }
                
            } else {
                if swiftDataController.showFavoritesOnly {
                    NoChannelsFavorites()
                } else {
                    NoChannelsInChannelBundle()
                }
            }
        }
        // On the whole Guide, so it's logged even when the Guide is empty (NoChannelsFavorites also logs "guide_empty").
        .trackScreen(screenName)
    }
}

//MARK: - GuideView extension

private extension GuideView {
    
    private func scrollToSelected(proxy: ScrollViewProxy) {
        // Avoid multiple consecutive calls by cancelling the previous task.
        scrollToSelectedTask?.cancel()
        scrollToSelectedTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: codeDebounceNanoseconds)
            guard !Task.isCancelled else { return }
            
            if let channelId = swiftDataController.selectedChannel?.id {
                proxy.scrollTo(channelId, anchor: .center)
            }
        }
    }
}

//MARK: - PREVIEWS

#Preview("GuideView") {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()

    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
//    let swiftDataController = InjectedValues[\.swiftDataController]
    
    //Test show only favorites
//    swiftDataController.showFavoritesOnly = true

    //Test the no channels view
//    swiftDataController.channelBundleMap.update(channelBundleId: "123", map: [:], channelIds: [])

    return TVPreviewView() {
        GuideView()
    }
}
