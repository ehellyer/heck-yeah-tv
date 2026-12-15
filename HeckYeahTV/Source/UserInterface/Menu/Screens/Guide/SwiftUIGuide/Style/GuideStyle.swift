//
//  GuideStyle.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Sizes for the SwiftUI guide, chosen per layout.  Values come from the approved mockups (Docs/Mockups/Guide).
struct GuideMetrics: Equatable {
    
    enum Layout: Equatable {
        /// iPhone portrait: logo + number column, compact hero strip.
        case compactPortrait
        /// iPhone landscape: short rows, hero holds the menu and Done buttons.
        case compactLandscape
        /// iPad and macOS.
        case regular
    }
    
    let layout: Layout
    let channelColumnWidth: CGFloat
    let rowHeight: CGFloat
    let rowGap: CGFloat
    let rulerHeight: CGFloat
    private(set) var heroHeight: CGFloat
    private(set) var heroPadding: CGFloat
    let cornerRadius: CGFloat
    
    /// Compact layouts fit this many minutes into the visible grid width.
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
    
    /// The full hero: larger type, a synopsis and a big clock.  Only the regular layout in a tall enough window.
    var isHeroLarge: Bool { layout == .regular && not(hasCompactHero) }
    
    /// The regular layout with a short hero band, for windows too short for the full one (an iPad or Mac window can be
    /// resized well below the screen height, and iPadOS reports a regular vertical size class anyway).  The grid's
    /// sizes don't change; the hero drops to iPhone landscape's height and type, without the synopsis.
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
    var blockInset: CGFloat { 1.5 }
    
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
    
    /// Space between the top of the hero band and its artwork and text.  The other sides use `heroPadding`.
    var heroTopPadding: CGFloat { 5 }
    
    /// The hero's artwork tile: a fixed size (the band's inner height, 16:9), so it's the same for every program.
    var heroArtworkSize: CGSize {
        let height = heroHeight - heroTopPadding - heroPadding
        return CGSize(width: (height * 16 / 9).rounded(), height: height)
    }
    
    /// Scale for a grid whose visible width (channel column included) is `viewportWidth`.
    func pointsPerMinute(viewportWidth: CGFloat) -> CGFloat {
        if let fixedPointsPerMinute {
            return fixedPointsPerMinute
        }
        let minutes = visibleMinutes ?? 180
        return max(1, (viewportWidth - channelColumnWidth) / minutes)
    }
    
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
}

/// A round, icon-only button face, as in the mocks (the hero's favorite, menu and close buttons).  The visible circle is
/// `diameter` wide; the tap area is at least 44pt.
struct GuideCircleIcon: View {
    
    let systemName: String
    var color: Color = GuideColors.text
    var diameter: CGFloat = 32
    /// Where the circle sits in its 44pt tap area.  `.topLeading` lines its edges up with neighboring content.
    var alignment: Alignment = .center
    
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: diameter * 0.44, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(GuideColors.heroButton))
            .overlay(Circle().strokeBorder(GuideColors.heroButtonStroke))
            .frame(minWidth: 44, minHeight: 44, alignment: alignment)
            .contentShape(Rectangle())
    }
}
