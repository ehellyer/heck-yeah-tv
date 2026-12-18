//
//  ChannelViewLoader.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 10/14/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

/// A `ChannelView` for a channel ID: shows a redacted placeholder until `ChannelRowLoader` fetches the channel.
struct ChannelViewLoader: View {
    
    let channelId: ChannelId
    @State var hideFavoritesView: Bool = false
    
    /// The screen this row is on, reported in `channel_viewed` when the channel is picked.
    var screenName: ScreenName

    @StateObject private var loader = ChannelRowLoader()

    var body: some View {
        let channel = loader.channelResult?.channel
        ChannelView(channel: channel,
                    hideFavoritesView: hideFavoritesView,
                    screenName: screenName)
            .modifier(RedactedIfNeeded(type: channel))
            .onAppear {
                loader.load(channelId: channelId)
            }
            .onDisappear {
                loader.cancel()
            }
    }
}

#Preview("ChannelViewLoader") {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()

    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    let channelId = swiftDataController.channelBundleMap.channelIds[2]
    
    return TVPreviewView() {
        ChannelViewLoader(channelId: channelId, screenName: .guide)
    }
}
