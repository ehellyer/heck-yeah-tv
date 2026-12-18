//
//  GuideChannelCell.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The channel column cell at the start of a guide row: logo (with a star badge for favorites), number, name and
/// quality.  iPhone portrait shows the logo and number only.
///
/// Tap tunes the channel.  Favorites are toggled from the context menu (the row attaches it).
struct GuideChannelCell: View {
    
    let channel: Channel?
    let isFavorite: Bool
    let isPlaying: Bool
    let metrics: GuideMetrics
    
    var body: some View {
        let number = channel?.displayChannelNumber
        
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: metrics.cornerRadius)
                .fill(isPlaying ? GuideColors.channelCellPlaying : GuideColors.channelCell)
            
            if metrics.isCompactColumn {
                VStack(spacing: 2) {
                    logo
                    Text(GuidePresentation.compactChannelCellTitle(channel))
                        .font(.system(size: metrics.channelTitleSize, weight: .bold))
                        .foregroundStyle(number == nil ? GuideColors.secondaryText : GuideColors.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            } else {
                HStack(spacing: metrics.channelCellPadding) {
                    logo
                    VStack(alignment: .leading, spacing: 1) {
                        Text(GuidePresentation.channelCellTitle(channel))
                            .font(.system(size: metrics.channelTitleSize, weight: .bold))
                            .foregroundStyle(GuideColors.text)
                        Text(GuidePresentation.channelCellSubtitle(channel))
                            .font(.system(size: metrics.channelSubtitleSize))
                            .foregroundStyle(GuideColors.secondaryText)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 4)
                    if let quality = channel?.quality.name {
                        Text(quality)
                            .font(.system(size: metrics.channelSubtitleSize * 0.8, weight: .bold))
                            .foregroundStyle(GuideColors.secondaryText)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(GuideColors.badge))
                    }
                }
                .padding(.horizontal, metrics.channelCellPadding)
            }
        }
        .overlay(alignment: .leading) {
            // Accent bar on the playing channel.
            if isPlaying {
                UnevenRoundedRectangle(topLeadingRadius: metrics.cornerRadius, bottomLeadingRadius: metrics.cornerRadius)
                    .fill(GuideColors.accent)
                    .frame(width: metrics.playingBarWidth)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GuidePresentation.channelAccessibilityLabel(channel, isFavorite: isFavorite, isPlaying: isPlaying))
        .accessibilityAddTraits(.isButton)
    }
    
    private var logo: some View {
        ChannelLogoTile(logoURL: channel?.logoURL, isFavorite: isFavorite, size: metrics.channelLogoSize)
    }
}
