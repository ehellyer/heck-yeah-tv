//
//  ChannelName.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 1/15/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Logo, name and subtitle for a channel, side by side.  Used by Recents rows, the program carousel and Settings
/// channel rows.
struct ChannelName: View {
    
    let channel: Channel?
    
    var body: some View {
        
        HStack(alignment: .center, spacing: 20) {

            let logoFrame = AppStyle.ChannelView.logoFrame
            LoadImageAsync(url: channel?.logoURL,
                           defaultImage: Image(systemName: "tv.circle.fill"),
                           showProgressView: true)
            .frame(width: logoFrame, height: logoFrame)
            .tint(.activityIndicator)

            VStack(alignment: .leading, spacing: 2) {
                Text(channel?.title ?? "PlaceholderSizingText")
                    .font(AppStyle.Fonts.gridRowFont.bold())
                    .lineLimit(1)
                    .truncationMode(.tail)
                
                ChannelViewSubTitle(channel: channel)
            }
        }
        .padding(.horizontal, AppStyle.ChannelView.internalHorizontalPadding)
    }
}

#Preview {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    let channelId = swiftDataController.channelBundleMap.channelIds[11]
    let channel = swiftDataController.channel(for: channelId)
    
    return ChannelName(channel: channel)
        //.redacted(reason: .placeholder)
}
