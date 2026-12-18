//
//  ChannelView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 9/3/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

/// A Recents row: the favorite star, then the channel as one big button that tunes to it and closes the menu.
/// (The guide has its own cells now; this row lives on in Recents.)
struct ChannelView: View {

    @State var channel: Channel?
    @State var hideFavoritesView: Bool = false
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @FocusState private var focusedButton: FocusedButton?

    /// The screen this row is on, reported in `channel_viewed` when the channel is picked.
    var screenName: ScreenName

    private var isPlaying: Bool {
        let selectedChannel = swiftDataController.selectedChannel
        return selectedChannel != nil && selectedChannel == channel
    }
    
    var body: some View {
        HStack(alignment: .center, spacing: AppStyle.ChannelView.favButtonTrailing) {
            
            if !hideFavoritesView {
                FavoriteView(channelId: channel?.id)
            }
            
            Button {
                // Selecting any channel, even the one already playing, turns pause off (in selectChannel) and closes the menu.
                // Close the menu first.  Changing channel can swap the player view (VLC <-> AVPlayer) right away, and a menu
                // change made straight after that update was sometimes never drawn, leaving the menu up (B10).
                withAnimation {
                    appState.showAppMenu = false
                }
                swiftDataController.selectChannel(channel, screenName: screenName)
            } label: {
                ChannelName(channel: channel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(maxHeight: .infinity)
            }
            .focused($focusedButton, equals: .channel)
            .buttonStyle(FocusableButtonStyle(isPlaying: isPlaying,
                                              cornerRadius: AppStyle.cornerRadius,
                                              isFocused: focusedButton == .channel))
        }
        .frame(height: AppStyle.ChannelView.height)
        .fixedSize(horizontal: false, vertical: true)
    }
}



#Preview("ChannelView - Favorite toggle and channel selection") {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()

    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    let channel1 = swiftDataController.channel(for: swiftDataController.channelBundleMap.channelIds[1])
    let channel2 = swiftDataController.channel(for: swiftDataController.channelBundleMap.channelIds[14])
    let channel3 = swiftDataController.channel(for: swiftDataController.channelBundleMap.channelIds[9])
    
    return TVPreviewView() {
        VStack {

            ChannelView(channel: channel1, screenName: .guide)
            
            ChannelView(channel: channel2, screenName: .guide)
            
            ChannelView(channel: channel3, screenName: .guide)
            
        }
        .onAppear {
            swiftDataController.selectedChannel = channel2
        }
    }
}
