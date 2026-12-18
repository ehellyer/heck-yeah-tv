//
//  RecentChannelCard.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// A Recents card's face: the guide's channel cell (logo with favorite star, number and name, quality badge) over
/// what's on now (title, "10:00 – 1:25 · 103 min left", and progress along the bottom edge).
///
/// - Playing: accent bar on the leading edge and a "Playing" label on the top-right corner.  (The glass tint comes
///   from `RecentCardButtonStyle`.)
/// - No guide information: the guide's wording, no progress bar.
/// - iPhone landscape: one row, the logo beside the channel line, title and times.
///
/// The button around it (`RecentCardButtonStyle`) adds the glass, the tvOS focus look and the macOS hover.
struct RecentChannelCard: View {
    
    let channel: Channel
    /// What's on now, or `nil` when the channel has no guide information.
    let program: ProgramSlot?
    let isPlaying: Bool
    let isFavorite: Bool
    /// tvOS focus: dark text on the white card.
    let isFocused: Bool
    let now: Date
    let metrics: RecentsMetrics
    
    var body: some View {
        Group {
            if metrics.isRowCard {
                rowLayout
            } else {
                stackedLayout
            }
        }
        .padding(metrics.padding)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: metrics.cardHeight, alignment: .topLeading)
        .overlay(alignment: .bottomLeading) {
            progressBar
        }
        .overlay(alignment: .leading) {
            if isPlaying {
                Rectangle()
                    .fill(GuideColors.accent)
                    .frame(width: metrics.playingBarWidth)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: metrics.cornerRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RecentsPresentation.cardAccessibilityLabel(channel, program: program, isFavorite: isFavorite,
                                                                       isPlaying: isPlaying, now: now))
    }
    
    //MARK: - Layouts
    
    /// Header (logo, number and name, badges) over what's on now.
    private var stackedLayout: some View {
        VStack(alignment: .leading, spacing: metrics.padding * 0.75) {
            HStack(alignment: .center, spacing: metrics.padding * 0.85) {
                logo
                VStack(alignment: .leading, spacing: 1) {
                    Text(GuidePresentation.channelCellTitle(channel))
                        .font(.system(size: metrics.channelTitleSize, weight: .bold))
                        .foregroundStyle(textColor)
                    Text(GuidePresentation.channelCellSubtitle(channel))
                        .font(.system(size: metrics.channelSubtitleSize))
                        .foregroundStyle(secondaryColor)
                }
                .lineLimit(1)
                Spacer(minLength: 4)
                badges
            }
            nowPlaying
        }
    }
    
    /// iPhone landscape: the logo beside three lines.
    private var rowLayout: some View {
        HStack(alignment: .center, spacing: metrics.padding) {
            logo
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(GuidePresentation.channelLabel(channel) ?? " ")
                        .font(.system(size: metrics.channelTitleSize, weight: .bold))
                        .foregroundStyle(secondaryColor)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    badges
                }
                nowPlaying
            }
        }
        .frame(maxHeight: .infinity)
    }
    
    //MARK: - Parts
    
    private var logo: some View {
        ChannelLogoTile(logoURL: channel.logoURL, isFavorite: isFavorite, size: metrics.logoSize)
    }
    
    /// Quality (regular and tvOS) and the "Playing" label, trailing.
    @ViewBuilder
    private var badges: some View {
        if metrics.showsQuality, let quality = channel.quality.name {
            Text(quality)
                .font(.system(size: metrics.channelSubtitleSize * 0.8, weight: .bold))
                .foregroundStyle(GuideColors.secondaryText)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Capsule().fill(GuideColors.badge))
                .fixedSize()
        }
        if isPlaying {
            RecentsPlayingLabel(fontSize: metrics.playingLabelSize)
        }
    }
    
    /// The program title and times, or "No guide information".
    @ViewBuilder
    private var nowPlaying: some View {
        if let program {
            VStack(alignment: .leading, spacing: 2) {
                Text(program.title)
                    .font(.system(size: metrics.programTitleSize, weight: .semibold))
                    .foregroundStyle(textColor)
                    .lineLimit(metrics.programTitleLines)
                    .multilineTextAlignment(.leading)
                Text(RecentsPresentation.metaText(program, now: now))
                    .font(.system(size: metrics.metaSize))
                    .foregroundStyle(secondaryColor)
                    .lineLimit(1)
            }
        } else {
            Text(GuidePresentation.noGuideTitle)
                .font(.system(size: metrics.programTitleSize, weight: .semibold))
                .foregroundStyle(secondaryColor)
                .lineLimit(1)
        }
    }
    
    /// How much of the program has aired, along the bottom edge (like the guide's "on now" block).
    @ViewBuilder
    private var progressBar: some View {
        if let program {
            let elapsed = GuidePresentation.elapsedFraction(program, now: now)
            GeometryReader { proxy in
                Rectangle()
                    .fill(GuideColors.accent)
                    .frame(width: proxy.size.width * CGFloat(elapsed), height: metrics.progressHeight)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: metrics.progressHeight)
        }
    }
    
    private var textColor: Color {
        RecentsPresentation.textColor(isFocused: isFocused)
    }
    
    private var secondaryColor: Color {
        RecentsPresentation.secondaryTextColor(isFocused: isFocused)
    }
}
