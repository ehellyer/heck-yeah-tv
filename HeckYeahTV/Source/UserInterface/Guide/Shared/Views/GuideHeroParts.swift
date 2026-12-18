//
//  GuideHeroParts.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/15/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

// The pieces of the guide's hero band, shared by every platform:
// - iOS / macOS: GuideHeroView puts the artwork and details in one button (opens the program details) and adds the
//   favorite, menu and close buttons next to the clock.
// - tvOS: GuideTVHeroView shows them as they are, hosted above the UIKit grid.  Nothing in it takes focus.

/// The hero's artwork tile: the program's image, else the channel's logo, else nothing at all.
struct GuideHeroArtwork: View {

    let channel: Channel?
    let program: ProgramSlot?
    let metrics: GuideMetrics

    var body: some View {
        let isLogo = program?.imageURL == nil
        if let url = program?.imageURL ?? channel?.logoURL {
            let shape = RoundedRectangle(cornerRadius: metrics.cornerRadius)
            let size = metrics.heroArtworkSize
            // A fixed size, so the tile doesn't grow or shrink with how many text lines the program has.
            Color.clear
                .frame(width: size.width, height: size.height)
                .overlay {
                    LoadImageAsync(url: url, defaultImage: nil, showProgressView: false)
                        // Logos get some room; program art fills the tile.
                        .padding(isLogo ? metrics.heroPadding : 0)
                }
                .background(shape.fill(Color.guideHeroArtworkBackground))
                .clipShape(shape)
                .accessibilityHidden(true)
        }
    }
}

/// The hero's text: channel line, title, episode, times and genre, progress, and as much synopsis as fits.
///
/// No guide information: the channel line only; the rest is blank.
struct GuideHeroDetails: View {

    let channel: Channel?
    let program: ProgramSlot?
    let isFavorite: Bool
    let now: Date
    let metrics: GuideMetrics

    /// The height left under the program's lines for the synopsis.
    @State private var synopsisHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.heroLineSpacing) {
            channelLine

            if let program {
                Text(program.title)
                    .font(.system(size: metrics.heroTitleSize, weight: .heavy))
                    .foregroundStyle(GuideColors.text)

                if let episode = GuidePresentation.episodeText(program) {
                    Text(episode)
                        .font(.system(size: metrics.heroSmallSize, weight: .semibold))
                        .foregroundStyle(GuideColors.text)
                }

                Text(GuidePresentation.metaText(program))
                    .font(.system(size: metrics.heroSmallSize, weight: .medium))
                    .foregroundStyle(GuideColors.secondaryText)

                if program.isAiring(at: now) {
                    progress(program)
                }

                if let synopsis = program.synopsis, not(synopsis.isEmpty) {
                    synopsisText(synopsis)
                }
            } else if channel == nil {
                Text("No channel selected")
                    .font(.system(size: metrics.heroTitleSize, weight: .heavy))
                    .foregroundStyle(GuideColors.secondaryText)
            }
        }
        // One line each (synopsis aside), cut off at the trailing edge.
        .lineLimit(1)
        .truncationMode(.tail)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// tvOS doubles the small gaps, like its type.
    private var scale: CGFloat { metrics.layout == .tv ? 2 : 1 }

    /// Number and name, quality badge, and a gold star for a favorite (status only).
    private var channelLine: some View {
        let fontSize = metrics.heroSmallSize
        return HStack(spacing: 6 * scale) {
            Text(GuidePresentation.channelLabel(channel) ?? " ")
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(GuideColors.secondaryText)
                .lineLimit(1)
            if let quality = channel?.quality.name {
                Text(quality)
                    .font(.system(size: fontSize * 0.75, weight: .bold))
                    .foregroundStyle(GuideColors.secondaryText)
                    .padding(.horizontal, 5 * scale)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(GuideColors.badge))
                    .fixedSize()
            }
            if isFavorite {
                Image(systemName: "star.fill")
                    .font(.system(size: fontSize * 0.9))
                    .foregroundStyle(GuideColors.star)
                    .accessibilityLabel("Favorite")
            }
        }
    }

    /// How far along the show is, and "18 min left".  Only while it's on.
    private func progress(_ program: ProgramSlot) -> some View {
        let fontSize = metrics.heroSmallSize
        return HStack(spacing: 8 * scale) {
            ProgressView(value: GuidePresentation.elapsedFraction(program, now: now))
                .progressViewStyle(.linear)
                .tint(GuideColors.accent)
                .frame(maxWidth: metrics.heroProgressWidth)
            Text(GuidePresentation.minutesLeftText(program, now: now))
                .font(.system(size: fontSize * 0.9))
                .foregroundStyle(GuideColors.secondaryText)
                .fixedSize()
        }
    }

    /// The synopsis in whatever height the lines above leave: as many whole lines as fit, the last one ending in "…".
    /// Hidden when not even one line fits.
    ///
    /// Dev Note: A `Text` given less height than its first line still draws that line, past the band's bottom.  So
    /// the leftover space is a flexible placeholder that's measured, and the text overlays it with a line limit to
    /// match.
    private func synopsisText(_ synopsis: String) -> some View {
        let fontSize = metrics.heroSynopsisSize
        let lineHeight = Self.lineHeight(fontSize: fontSize)
        let lineCount = lineHeight > 0 ? Int(synopsisHeight / lineHeight) : 0

        return Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                synopsisHeight = height
            }
            .overlay(alignment: .topLeading) {
                if lineCount > 0 {
                    Text(synopsis)
                        .font(.system(size: fontSize))
                        .foregroundStyle(Color.guideHeroSynopsis)
                        .lineLimit(lineCount)
                        .truncationMode(.tail)
                }
            }
    }

    /// Height of one line of the system font at `fontSize`.
    private static func lineHeight(fontSize: CGFloat) -> CGFloat {
#if canImport(UIKit)
        return UIFont.systemFont(ofSize: fontSize).lineHeight
#else
        let font = NSFont.systemFont(ofSize: fontSize)
        return font.ascender - font.descender + font.leading
#endif
    }
}

/// The hero's clock and date, trailing aligned.
struct GuideHeroClock: View {

    let now: Date
    let metrics: GuideMetrics

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(GuidePresentation.clockText(now))
                .font(.system(size: metrics.heroClockSize, weight: .light))
                .foregroundStyle(GuideColors.text)
                .monospacedDigit()
            Text(GuidePresentation.clockDateText(now))
                .font(.system(size: metrics.heroDateSize, weight: .medium))
                .foregroundStyle(GuideColors.secondaryText)
        }
        .lineLimit(1)
    }
}
