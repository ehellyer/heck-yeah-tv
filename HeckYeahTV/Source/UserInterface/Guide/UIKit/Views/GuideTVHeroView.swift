//
//  GuideTVHeroView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/15/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The tvOS guide's hero band, hosted above the UIKit grid: the artwork, details and clock shared with the SwiftUI
/// guide (GuideHeroParts).
///
/// It shows `GuideModel.heroSelection`, which follows focus in the grid.  Nothing in it takes focus: Select on a
/// block opens the program details, and favorites are changed from the grid's Hold Select menu (the star here is
/// status only).
struct GuideTVHeroView: View {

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
            GuideHeroArtwork(channel: channel, program: program, metrics: metrics)
            GuideHeroDetails(channel: channel, program: program, isFavorite: isFavorite, now: model.now, metrics: metrics)
                .frame(maxHeight: .infinity, alignment: .top)
            GuideHeroClock(now: model.now, metrics: metrics)
        }
        .padding(.top, metrics.heroTopPadding)
        .padding(.bottom, metrics.heroPadding)
        .frame(height: metrics.heroHeight, alignment: .top)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            // The divider runs to the screen edge, like the grid's ruler below it.
            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(height: 1)
                .ignoresSafeArea(edges: .horizontal)
        }
        .environment(\.colorScheme, .dark)
        .task(id: FavoriteKey(channelId: channel?.id, revision: model.favoritesRevision)) {
            isFavorite = model.isFavorite(channel?.id)
        }
    }
}
