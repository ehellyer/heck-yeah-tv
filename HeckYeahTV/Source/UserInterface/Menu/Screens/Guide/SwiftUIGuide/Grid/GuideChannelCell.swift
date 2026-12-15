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
                    Text(number ?? "IPTV")
                        .font(.system(size: metrics.channelTitleSize, weight: .bold))
                        .foregroundStyle(number == nil ? GuideColors.secondaryText : GuideColors.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            } else {
                HStack(spacing: metrics.rowHeight * 0.14) {
                    logo
                    VStack(alignment: .leading, spacing: 1) {
                        Text(number ?? channel?.title ?? " ")
                            .font(.system(size: metrics.channelTitleSize, weight: .bold))
                            .foregroundStyle(GuideColors.text)
                        Text(number == nil ? "Internet TV" : (channel?.title ?? " "))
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
                .padding(.horizontal, metrics.rowHeight * 0.14)
            }
        }
        .overlay(alignment: .leading) {
            // Accent bar on the playing channel.
            if isPlaying {
                UnevenRoundedRectangle(topLeadingRadius: metrics.cornerRadius, bottomLeadingRadius: metrics.cornerRadius)
                    .fill(GuideColors.accent)
                    .frame(width: 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isButton)
    }
    
    private var logo: some View {
        let size = metrics.rowHeight * (metrics.isCompactColumn ? 0.56 : 0.66)
        return LoadImageAsync(url: channel?.logoURL,
                              defaultImage: Image(systemName: "tv"),
                              showProgressView: false)
            .padding(size * 0.1)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.2).fill(Color.white.opacity(0.08)))
            .clipShape(RoundedRectangle(cornerRadius: size * 0.2))
            .tint(GuideColors.secondaryText)
            .overlay(alignment: .topTrailing) {
                if isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: size * 0.24, weight: .bold))
                        .foregroundStyle(GuideColors.star)
                        .padding(size * 0.06)
                        .background(Circle().fill(GuideColors.surface))
                        .offset(x: size * 0.12, y: -size * 0.12)
                        .accessibilityHidden(true)
                }
            }
    }
    
    private var accessibilityText: String {
        var parts: [String] = []
        if let number = channel?.displayChannelNumber {
            parts.append("Channel \(number)")
        }
        parts.append(channel?.title ?? "Channel")
        if isFavorite { parts.append("Favorite") }
        if isPlaying { parts.append("Now playing") }
        return parts.joined(separator: ", ")
    }
}
