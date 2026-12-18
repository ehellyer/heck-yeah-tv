//
//  NoRecentChannels.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Recents with no history yet: a glass panel with a crossed-out TV, a headline and a hint.
struct NoRecentChannels: View {
    
    let metrics: RecentsMetrics
    
    var body: some View {
        let scale: CGFloat = metrics.layout == .tv ? 2 : 1
        
        VStack(spacing: 12 * scale) {
            Image(systemName: "tv.slash")
                .font(.system(size: 30 * scale))
                .foregroundStyle(GuideColors.secondaryText)
                .frame(width: 68 * scale, height: 68 * scale)
                .background(Circle().fill(GuideColors.heroButton))
                .overlay(Circle().strokeBorder(GuideColors.heroButtonStroke, lineWidth: 1))
            Text("No recent channels")
                .font(.system(size: 17 * scale, weight: .bold))
                .foregroundStyle(GuideColors.text)
            Text("Channels you watch show up here, newest first.")
                .font(.system(size: 13 * scale))
                .foregroundStyle(GuideColors.secondaryText)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 36 * scale)
        .padding(.vertical, 28 * scale)
        .glassEffect(.regular.tint(RecentsPresentation.glassTint(isPlaying: false)),
                     in: RoundedRectangle(cornerRadius: 14 * scale))
        .accessibilityElement(children: .combine)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusable(false)
    }
}
