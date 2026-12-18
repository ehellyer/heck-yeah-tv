//
//  ChannelLogoTile.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// A channel's logo in a rounded tile, with a gold star badge on its top-right corner for a favorite.  A TV symbol
/// stands in until the logo loads (or when there's none).
///
/// Used by the guide's channel cells and the Recents cards.  (The tvOS guide's UIKit cell draws the same tile.)
struct ChannelLogoTile: View {
    
    let logoURL: URL?
    let isFavorite: Bool
    let size: CGFloat
    
    var body: some View {
        LoadImageAsync(url: logoURL,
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
}
