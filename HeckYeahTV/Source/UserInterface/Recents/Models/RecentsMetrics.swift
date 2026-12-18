//
//  RecentsMetrics.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Sizes for the Recents card grid, per layout.  Values come from the approved mockups (git_ignore/Mockups/Recents).
///
/// Every layout fits all 10 cards without scrolling: iPhone portrait 2 × 5, the rest 3 × 4.  Corner radius, playing
/// bar and type follow the guide (`GuideMetrics`) for the same device.
struct RecentsMetrics: Equatable {
    
    /// `RecentsView` picks one from the size classes on iOS (macOS is always `.regular`, tvOS always `.tv`).
    enum Layout: Equatable {
        /// iPhone portrait: two columns, the program title gets two lines.
        case compactPortrait
        /// iPhone landscape: three columns of one-row cards (logo beside three lines of text).
        case compactLandscape
        /// iPad and macOS.
        case regular
        /// Apple TV.
        case tv
    }
    
    let layout: Layout
    let columns: Int
    let cardHeight: CGFloat
    /// Space between cards, both ways.
    let spacing: CGFloat
    /// Space inside a card, around its content.
    let padding: CGFloat
    let logoSize: CGFloat
    let channelTitleSize: CGFloat
    let channelSubtitleSize: CGFloat
    let programTitleSize: CGFloat
    let metaSize: CGFloat
    let programTitleLines: Int
    let cornerRadius: CGFloat
    /// Height of the "on now" progress bar along the card's bottom edge.
    let progressHeight: CGFloat
    /// The HD / SD badge.  Compact layouts have no room for it.
    let showsQuality: Bool
    
    /// iPhone landscape's one-row card.
    var isRowCard: Bool { layout == .compactLandscape }
    
    /// Width of the accent bar on the playing card (the guide's playing channel cell uses the same).
    var playingBarWidth: CGFloat { layout == .tv ? 6 : 4 }
    
    /// The "Playing" label's text size.
    var playingLabelSize: CGFloat { channelSubtitleSize * 0.9 }
    
    /// The focused card's lift on tvOS, as in the guide's focused channel cell.
    var focusScale: CGFloat { 1.05 }
    
    //MARK: - Layouts
    
    static let compactPortrait = RecentsMetrics(layout: .compactPortrait,
                                                columns: 2,
                                                cardHeight: 124,
                                                spacing: 10,
                                                padding: 12,
                                                logoSize: 36,
                                                channelTitleSize: 14,
                                                channelSubtitleSize: 11,
                                                programTitleSize: 13,
                                                metaSize: 11,
                                                programTitleLines: 2,
                                                cornerRadius: 7,
                                                progressHeight: 4,
                                                showsQuality: false)
    
    static let compactLandscape = RecentsMetrics(layout: .compactLandscape,
                                                 columns: 3,
                                                 cardHeight: 76,
                                                 spacing: 6,
                                                 padding: 10,
                                                 logoSize: 44,
                                                 channelTitleSize: 12,
                                                 channelSubtitleSize: 10.5,
                                                 programTitleSize: 12.5,
                                                 metaSize: 10.5,
                                                 programTitleLines: 1,
                                                 cornerRadius: 7,
                                                 progressHeight: 3,
                                                 showsQuality: false)
    
    static let regular = RecentsMetrics(layout: .regular,
                                        columns: 3,
                                        cardHeight: 128,
                                        spacing: 12,
                                        padding: 14,
                                        logoSize: 44,
                                        channelTitleSize: 16,
                                        channelSubtitleSize: 12.5,
                                        programTitleSize: 15,
                                        metaSize: 12,
                                        programTitleLines: 1,
                                        cornerRadius: 8,
                                        progressHeight: 4,
                                        showsQuality: true)
    
    /// Apple TV at 1920 × 1080.
    static let tv = RecentsMetrics(layout: .tv,
                                   columns: 3,
                                   cardHeight: 196,
                                   spacing: 28,
                                   padding: 24,
                                   logoSize: 76,
                                   channelTitleSize: 28,
                                   channelSubtitleSize: 21,
                                   programTitleSize: 27,
                                   metaSize: 22,
                                   programTitleLines: 1,
                                   cornerRadius: 14,
                                   progressHeight: 6,
                                   showsQuality: true)
}
