//
//  GuideMetrics.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Sizes for the guide, chosen per layout.  Values come from the approved mockups (git_ignore/Mockups/Guide).
///
/// Shared by the SwiftUI guide (iOS, macOS) and the UIKit guide (tvOS, the `tv` layout).
struct GuideMetrics: Equatable {

    /// The four guide shapes.  `GuideView` picks one from the size classes on iOS (macOS is always `.regular`), and
    /// the tvOS guide is always `.tv`.
    enum Layout: Equatable {
        /// iPhone portrait: logo + number column, compact hero strip.
        case compactPortrait
        /// iPhone landscape: short rows, hero holds the menu and Done buttons.
        case compactLandscape
        /// iPad and macOS.
        case regular
        /// Apple TV (the UIKit guide).
        case tv
    }

    let layout: Layout
    let channelColumnWidth: CGFloat
    let rowHeight: CGFloat
    let rowGap: CGFloat
    let rulerHeight: CGFloat
    private(set) var heroHeight: CGFloat
    private(set) var heroPadding: CGFloat
    let cornerRadius: CGFloat

    /// Compact layouts and tvOS fit this many minutes into the visible grid width.
    let visibleMinutes: Double?

    /// Regular layouts use a fixed scale, so a wider window shows more time.
    let fixedPointsPerMinute: CGFloat?

    let rulerFontSize: CGFloat
    let blockTitleSize: CGFloat
    let blockSubtitleSize: CGFloat
    let channelTitleSize: CGFloat
    let channelSubtitleSize: CGFloat

    /// The regular layout with the short hero band (see `withCompactHero()`).
    private(set) var hasCompactHero = false

    /// The full hero: larger type, more room for the synopsis, and a big clock.  The regular layout in a tall enough
    /// window, and tvOS.
    var isHeroLarge: Bool { (layout == .regular && not(hasCompactHero)) || layout == .tv }

    /// The regular layout with a short hero band, for windows too short for the full one (an iPad or Mac window can be
    /// resized well below the screen height, and iPadOS reports a regular vertical size class anyway).  The grid's
    /// sizes don't change; the hero drops to iPhone landscape's height and type (the synopsis gets whatever room is left,
    /// which may be none).
    func withCompactHero() -> GuideMetrics {
        var metrics = self
        metrics.heroHeight = GuideMetrics.compactLandscape.heroHeight
        metrics.heroPadding = GuideMetrics.compactLandscape.heroPadding
        metrics.hasCompactHero = true
        return metrics
    }

    /// The guide's height below which the regular layout uses the short hero: the full hero would take more than a
    /// third of it.
    static var compactHeroBelowGuideHeight: CGFloat { regular.heroHeight * 3 }

    /// Gap on each side of a program block.  Small, so block edges still read as the start and end times.
    var blockInset: CGFloat { layout == .tv ? 3 : 1.5 }

    /// Space between a block's edge and its title.
    var blockTextPadding: CGFloat { blockTitleSize * 0.65 }

    /// Height of the "on now" progress bar along a block's bottom edge.
    var blockProgressHeight: CGFloat { max(3, rowHeight * 0.05) }

    /// How much of a block's title stays inside the block while the title is held next to the channel column.
    var stickyTitleMinWidth: CGFloat { layout == .tv ? 140 : 70 }

    /// Logo + number only (iPhone portrait).
    var isCompactColumn: Bool { layout == .compactPortrait }

    /// Ruler time labels and the Jump to Now button share this font.
    var rulerFont: Font { .system(size: rulerFontSize, weight: .semibold) }

    /// The top band of the ruler that holds the time labels and the Now button text (centered in it, so they line up).
    /// The red current-time pill sits below it.
    var rulerLabelBandHeight: CGFloat { (rulerHeight * 0.58).rounded() }

    /// Space above the ruler (ruler colored).  The Now button's capsule is a little taller than the label band it's
    /// centered in, so without this its top edge reaches past the grid's top and gets clipped.
    var rulerTopPadding: CGFloat { (rulerFontSize * 0.5).rounded() }

    /// Logo size in the channel column.
    var channelLogoSize: CGFloat { rowHeight * (isCompactColumn ? 0.56 : 0.66) }

    /// Space around the logo and text in a channel cell.
    var channelCellPadding: CGFloat { rowHeight * 0.14 }

    /// Width of the accent bar on the playing channel's cell.
    var playingBarWidth: CGFloat { layout == .tv ? 6 : 4 }

    //MARK: - Hero

    /// Space between the top of the hero band and its artwork and text.  The other sides use `heroPadding`.
    var heroTopPadding: CGFloat { layout == .tv ? 10 : 5 }

    /// Space between the hero's artwork, text and trailing column.
    var heroSpacing: CGFloat { heroPadding * 1.2 }

    /// The hero's artwork tile: a fixed size (the band's inner height, 16:9), so it's the same for every program.
    var heroArtworkSize: CGSize {
        let height = heroHeight - heroTopPadding - heroPadding
        return CGSize(width: (height * 16 / 9).rounded(), height: height)
    }

    /// The hero's program title.
    var heroTitleSize: CGFloat {
        switch layout {
            case .tv:
                return 46
            case .regular:
                // The short hero (a short iPad / Mac window) uses iPhone landscape's type.
                return isHeroLarge ? 26 : 17
            case .compactLandscape:
                return 17
            case .compactPortrait:
                return 15
        }
    }

    /// The hero's smaller lines: channel, episode, times, minutes left.
    var heroSmallSize: CGFloat {
        switch layout {
            case .tv:
                return 24
            case .regular:
                return isHeroLarge ? 14 : 11
            case .compactLandscape, .compactPortrait:
                return 11
        }
    }

    /// The hero's synopsis.  The large hero gets its own size; the others use the smaller lines' size.
    var heroSynopsisSize: CGFloat {
        switch layout {
            case .tv:
                return 24
            case .regular:
                return isHeroLarge ? 13.5 : heroSmallSize
            case .compactLandscape, .compactPortrait:
                return heroSmallSize
        }
    }

    /// Space between the hero's lines of text.
    var heroLineSpacing: CGFloat {
        if layout == .tv {
            return 10
        }
        return isHeroLarge ? 5 : 2
    }

    /// The hero's progress bar width, and the extra space around its parts.
    var heroProgressWidth: CGFloat { layout == .tv ? 440 : 220 }

    /// The clock and date in the hero's trailing column.  iPhone portrait has none (they're in the navigation bar).
    var showsHeroClock: Bool { layout != .compactPortrait }

    /// The hero's clock.  Big on TV, because the couch is far away.
    var heroClockSize: CGFloat {
        if layout == .tv {
            return 64
        }
        return isHeroLarge ? 38 : 22
    }

    /// The date under the hero's clock.
    var heroDateSize: CGFloat {
        if layout == .tv {
            return 24
        }
        return isHeroLarge ? 14 : 11
    }

    //MARK: - Scale

    /// Scale for a grid whose visible width (channel column included) is `viewportWidth`.
    func pointsPerMinute(viewportWidth: CGFloat) -> CGFloat {
        if let fixedPointsPerMinute {
            return fixedPointsPerMinute
        }
        let minutes = visibleMinutes ?? 180
        return max(1, (viewportWidth - channelColumnWidth) / minutes)
    }

    //MARK: - Layouts

    static let compactPortrait = GuideMetrics(layout: .compactPortrait,
                                              channelColumnWidth: 72,
                                              rowHeight: 60,
                                              rowGap: 4,
                                              rulerHeight: 34,
                                              heroHeight: 96,
                                              heroPadding: 12,
                                              cornerRadius: 7,
                                              visibleMinutes: 90,
                                              fixedPointsPerMinute: nil,
                                              rulerFontSize: 11,
                                              blockTitleSize: 12.5,
                                              blockSubtitleSize: 10.5,
                                              channelTitleSize: 12,
                                              channelSubtitleSize: 10.5)

    static let compactLandscape = GuideMetrics(layout: .compactLandscape,
                                               channelColumnWidth: 186,
                                               rowHeight: 48,
                                               rowGap: 4,
                                               rulerHeight: 34,
                                               // Fits the clock, date and 44pt buttons column (~87pt) inside the padding.
                                               heroHeight: 102,
                                               heroPadding: 10,
                                               cornerRadius: 7,
                                               visibleMinutes: 150,
                                               fixedPointsPerMinute: nil,
                                               rulerFontSize: 11,
                                               blockTitleSize: 12.5,
                                               blockSubtitleSize: 10.5,
                                               channelTitleSize: 13,
                                               channelSubtitleSize: 10.5)

    static let regular = GuideMetrics(layout: .regular,
                                      channelColumnWidth: 290,
                                      rowHeight: 70,
                                      rowGap: 6,
                                      rulerHeight: 40,
                                      heroHeight: 214,
                                      heroPadding: 18,
                                      cornerRadius: 8,
                                      visibleMinutes: nil,
                                      fixedPointsPerMinute: 6.2,
                                      rulerFontSize: 13,
                                      blockTitleSize: 14,
                                      blockSubtitleSize: 12,
                                      channelTitleSize: 16,
                                      channelSubtitleSize: 12.5)

    /// Apple TV at 1920 × 1080: about two hours across the grid.
    static let tv = GuideMetrics(layout: .tv,
                                 channelColumnWidth: 420,
                                 rowHeight: 104,
                                 rowGap: 12,
                                 rulerHeight: 60,
                                 heroHeight: 240,
                                 heroPadding: 30,
                                 cornerRadius: 14,
                                 visibleMinutes: 120,
                                 fixedPointsPerMinute: nil,
                                 rulerFontSize: 24,
                                 blockTitleSize: 27,
                                 blockSubtitleSize: 22,
                                 channelTitleSize: 28,
                                 channelSubtitleSize: 21)
}
