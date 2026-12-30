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
    
    private struct FavoriteKey: Hashable {
        let channelId: ChannelId?
        let revision: Int
    }
    
    var body: some View {
        let selection = model.heroSelection
        let channel = selection.flatMap { swiftDataController.channel(for: $0.channelId) }
        let program = selection?.program
        
        HStack(alignment: .top, spacing: metrics.heroSpacing) {
            // iPhone landscape hides the navigation bar, so the band carries its controls in the same places: the
            // section menu on the leading edge (top left, as on every other screen), close on the trailing edge.
            if metrics.layout == .compactLandscape {
                AppSectionMenu { isGuideFiltered in
                    // Top-left in its tap area, so the circle's left edge lines up with the channel column's and its
                    // top with the artwork's.
                    GuideCircleIcon(systemName: "slider.horizontal.3",
                                    color: isGuideFiltered ? GuideColors.accent : GuideColors.text,
                                    alignment: .topLeading)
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
                .fill(Color.guideHeroDivider)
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
            HStack(alignment: .top, spacing: metrics.heroSpacing) {
                GuideHeroArtwork(channel: channel, program: program, metrics: metrics)
                GuideHeroDetails(channel: channel, program: program, isFavorite: isFavorite, now: model.now, metrics: metrics)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(program == nil ? "" : "Shows program details")
    }
    
    //MARK: - Trailing column (outside the tap target)
    
    private func trailingColumn(channel: Channel?) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            if metrics.showsHeroClock {
                GuideHeroClock(now: model.now, metrics: metrics)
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
}
