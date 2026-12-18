//
//  RecentsPresentation.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// What a Recents card says and which colors it uses, worked out in one place.  Builds on `GuidePresentation`, so
/// channel names, times and "min left" read the same as in the guide.
enum RecentsPresentation {
    
    /// The label on the playing card.
    static let playingLabel = "Playing"
    
    /// "10:00 – 1:25 · 103 min left".
    static func metaText(_ program: ProgramSlot, now: Date) -> String {
        let times = "\(GuidePresentation.shortTime(program.startTime)) – \(GuidePresentation.shortTime(program.endTime))"
        return "\(times) · \(GuidePresentation.minutesLeftText(program, now: now))"
    }
    
    /// "Channel 2.1, KCBS, Favorite, NFL Football: Bills at Chiefs, 103 min left".
    @MainActor
    static func cardAccessibilityLabel(_ channel: Channel, program: ProgramSlot?, isFavorite: Bool, isPlaying: Bool,
                                       now: Date) -> String {
        var parts = [GuidePresentation.channelAccessibilityLabel(channel, isFavorite: isFavorite, isPlaying: isPlaying)]
        if let program {
            parts.append(program.title)
            parts.append(GuidePresentation.minutesLeftText(program, now: now))
        } else {
            parts.append(GuidePresentation.noGuideTitle)
        }
        return parts.joined(separator: ", ")
    }
    
    //MARK: - Colors
    
    /// The card's glass tint: the guide's channel cell colors, see-through so the video shows behind.
    static func glassTint(isPlaying: Bool) -> Color {
        return isPlaying ? GuideColors.channelCellPlaying.opacity(0.75) : GuideColors.channelCell.opacity(0.55)
    }
    
    /// Primary text: dark on the white focused card (tvOS), else the guide's text color.
    static func textColor(isFocused: Bool) -> Color {
        return isFocused ? GuideColors.surface : GuideColors.text
    }
    
    /// Secondary text (channel name, times, "No guide information").
    static func secondaryTextColor(isFocused: Bool) -> Color {
        return isFocused ? GuideColors.surface.opacity(0.7) : GuideColors.secondaryText
    }
}
