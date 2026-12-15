//
//  GuideHeroView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The band above the guide grid: the selected program's artwork and details, and the date and time.
///
/// It starts on what's on now on the playing channel, and shows whatever block is tapped in the grid after that
/// (`GuideModel.heroSelection`).  Tapping the artwork or details opens the program details carousel on that program.
/// (A block's context menu is the other way in.)
///
/// - Artwork: the program's image, else the channel's logo, else none (the details move over to the leading edge).
/// - No guide information: the channel line only (number, name, quality, favorite); the rest is blank.
/// - Synopsis: on every layout, in as many lines as the band has room for (none if no room), ending in "…".
/// - iPhone landscape: the navigation bar is hidden, so the app menu button sits on the leading edge and the close
///   button under the clock (top left and top right, where the navigation bar puts them on other screens).
/// - iPhone portrait: a compact strip; the date and time are in the navigation bar.
struct GuideHeroView: View {
    
    let metrics: GuideMetrics
    let model: GuideModel
    
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var isFavorite = false
    /// The height left under the program's lines for the synopsis.
    @State private var synopsisHeight: CGFloat = 0
    
    private struct FavoriteKey: Hashable {
        let channelId: ChannelId?
        let revision: Int
    }
    
    var body: some View {
        let selection = model.heroSelection
        let channel = selection.flatMap { swiftDataController.channel(for: $0.channelId) }
        let program = selection?.program
        
        HStack(alignment: .top, spacing: metrics.heroPadding * 1.2) {
            // iPhone landscape hides the navigation bar, so the band carries its controls in the same places: the
            // section menu on the leading edge (top left, as on every other screen), close on the trailing edge.
            if metrics.layout == .compactLandscape {
                AppSectionMenu {
                    // Top-left in its tap area, so the circle's left edge lines up with the channel column's and its
                    // top with the artwork's.
                    GuideCircleIcon(systemName: "slider.horizontal.3", alignment: .topLeading)
                }
            }
            details(channel: channel, program: program)
            trailingColumn(channel: channel)
        }
        .padding(.top, metrics.heroTopPadding)
        // iPhone landscape starts with the menu button, flush with the channel column's leading edge (the safe area),
        // and ends with the close button, flush with the time ruler's trailing edge.
        .padding(.horizontal, metrics.layout == .compactLandscape ? 0 : metrics.heroPadding)
        .padding(.bottom, metrics.heroPadding)
        // Pinned to the top: if the content is ever taller than the band, it runs off the bottom (under the grid's
        // edge) rather than up against the screen edge.
        .frame(height: metrics.heroHeight, alignment: .top)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(height: 1)
        }
        .task(id: FavoriteKey(channelId: channel?.id, revision: model.favoritesRevision)) {
            isFavorite = model.isFavorite(channel?.id)
        }
    }
    
    //MARK: - Details (the tap target)
    
    /// Artwork plus the text.  One button: opens the carousel on the program, or does nothing without one.
    private func details(channel: Channel?, program: ProgramSlot?) -> some View {
        Button {
            if let program {
                model.showDetails(program)
            }
        } label: {
            HStack(alignment: .top, spacing: metrics.heroPadding * 1.2) {
                artwork(channel: channel, program: program)
                text(channel: channel, program: program)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(program == nil ? "" : "Shows program details")
    }
    
    /// The program's image, else the channel's logo, else nothing at all.
    @ViewBuilder
    private func artwork(channel: Channel?, program: ProgramSlot?) -> some View {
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
                .background(shape.fill(Color.white.opacity(0.06)))
                .clipShape(shape)
                .accessibilityHidden(true)
        }
    }
    
    private func text(channel: Channel?, program: ProgramSlot?) -> some View {
        let size = textSizes
        
        return VStack(alignment: .leading, spacing: metrics.isHeroLarge ? 5 : 2) {
            channelLine(channel: channel, fontSize: size.small)
            
            if let program {
                Text(program.title)
                    .font(.system(size: size.title, weight: .heavy))
                    .foregroundStyle(GuideColors.text)
                
                if let episode = episodeText(program) {
                    Text(episode)
                        .font(.system(size: size.small, weight: .semibold))
                        .foregroundStyle(GuideColors.text)
                }
                
                Text(metaText(program))
                    .font(.system(size: size.small, weight: .medium))
                    .foregroundStyle(GuideColors.secondaryText)
                
                if program.isAiring(at: model.now) {
                    progress(program, fontSize: size.small)
                }
                
                if let synopsis = program.synopsis, not(synopsis.isEmpty) {
                    synopsisText(synopsis)
                }
            } else if channel == nil {
                Text("No channel selected")
                    .font(.system(size: size.title, weight: .heavy))
                    .foregroundStyle(GuideColors.secondaryText)
            }
        }
        // One line each (synopsis aside), cut off at the trailing edge.
        .lineLimit(1)
        .truncationMode(.tail)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    /// The synopsis in whatever height the lines above leave: as many whole lines as fit, the last one ending in "…"
    /// (which invites a tap for the details).  Hidden when not even one line fits.
    ///
    /// Dev Note: A `Text` given less height than its first line still draws that line, past the band's bottom.  So
    /// the leftover space is a flexible placeholder that's measured, and the text overlays it with a line limit to
    /// match.
    private func synopsisText(_ synopsis: String) -> some View {
        let fontSize = synopsisFontSize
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
                        .foregroundStyle(Color.white.opacity(0.8))
                        .lineLimit(lineCount)
                        .truncationMode(.tail)
                }
            }
    }
    
    private var synopsisFontSize: CGFloat {
        return metrics.isHeroLarge ? 13.5 : textSizes.small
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
    
    private var textSizes: (title: CGFloat, small: CGFloat) {
        switch metrics.layout {
            case .regular:
                // The short hero (a short iPad / Mac window) uses iPhone landscape's type.
                return metrics.isHeroLarge ? (26, 14) : (17, 11)
            case .compactLandscape:
                return (17, 11)
            case .compactPortrait:
                return (15, 11)
        }
    }
    
    private func channelLine(channel: Channel?, fontSize: CGFloat) -> some View {
        HStack(spacing: 6) {
            Text(channelLabel(channel) ?? " ")
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(GuideColors.secondaryText)
                .lineLimit(1)
            if let quality = channel?.quality.name {
                Text(quality)
                    .font(.system(size: fontSize * 0.75, weight: .bold))
                    .foregroundStyle(GuideColors.secondaryText)
                    .padding(.horizontal, 5)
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
    
    private func progress(_ program: ProgramSlot, fontSize: CGFloat) -> some View {
        let total = program.endTime.timeIntervalSince(program.startTime)
        let elapsed = min(max(model.now.timeIntervalSince(program.startTime), 0), total)
        let minutesLeft = Int((total - elapsed) / 60)
        
        return HStack(spacing: 8) {
            ProgressView(value: elapsed, total: max(total, 1))
                .progressViewStyle(.linear)
                .tint(GuideColors.accent)
                .frame(maxWidth: 220)
            Text("\(minutesLeft) min left")
                .font(.system(size: fontSize * 0.9))
                .foregroundStyle(GuideColors.secondaryText)
                .fixedSize()
        }
    }
    
    //MARK: - Trailing column (outside the tap target)
    
    private func trailingColumn(channel: Channel?) -> some View {
        let isRegular = metrics.isHeroLarge
        
        return VStack(alignment: .trailing, spacing: 2) {
            if metrics.layout != .compactPortrait {
                Text(model.now.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: isRegular ? 38 : 22, weight: .light))
                    .foregroundStyle(GuideColors.text)
                    .monospacedDigit()
                Text(model.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: isRegular ? 14 : 11, weight: .medium))
                    .foregroundStyle(GuideColors.secondaryText)
                Spacer(minLength: 0)
            }
            // Round icon buttons, as in the mocks.  Their 44pt tap areas sit side by side, leaving 12pt between circles.
            HStack(spacing: 0) {
                favoriteButton(channel: channel)
                if metrics.layout == .compactLandscape {
                    AppMenuDoneButton {
                        // Trailing in its tap area, so the circle's right edge lines up with the time ruler's.
                        GuideCircleIcon(systemName: "xmark", alignment: .trailing)
                    }
                }
            }
        }
        .lineLimit(1)
        .frame(maxHeight: .infinity, alignment: metrics.layout == .compactPortrait ? .center : .top)
    }
    
    @ViewBuilder
    private func favoriteButton(channel: Channel?) -> some View {
        if let channel {
            Button {
                model.toggleFavorite(channel.id)
            } label: {
                GuideCircleIcon(systemName: isFavorite ? "star.fill" : "star",
                                color: isFavorite ? GuideColors.star : GuideColors.text)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "Remove from Favorites" : "Add to Favorites")
        }
    }
    
    //MARK: - Formatting
    
    private func channelLabel(_ channel: Channel?) -> String? {
        guard let channel else { return nil }
        if let number = channel.displayChannelNumber {
            return "\(number)  \(channel.title)"
        }
        return channel.title
    }
    
    /// "S03E12 · Episode Title", either part alone, or `nil` when the program has neither.
    private func episodeText(_ program: ProgramSlot) -> String? {
        let parts = [program.episodeNumber, program.episodeTitle]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { not($0.isEmpty) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
    
    /// "7:30 PM – 8:00 PM · News", with the day in front when it isn't today.
    private func metaText(_ program: ProgramSlot) -> String {
        var times = "\(program.startTime.formatted(date: .omitted, time: .shortened)) – \(program.endTime.formatted(date: .omitted, time: .shortened))"
        if not(Calendar.current.isDateInToday(program.startTime)) {
            times = "\(program.startTime.formatted(.dateTime.weekday(.abbreviated))) \(times)"
        }
        if let genre = program.genre, not(genre.isEmpty) {
            return "\(times) · \(genre)"
        }
        return times
    }
}
