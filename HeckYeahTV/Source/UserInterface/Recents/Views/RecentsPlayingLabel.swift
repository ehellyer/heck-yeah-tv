//
//  RecentsPlayingLabel.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// "Playing" in an accent capsule, on the top-right corner of the playing Recents card.
struct RecentsPlayingLabel: View {
    
    let fontSize: CGFloat
    
    var body: some View {
        Text(RecentsPresentation.playingLabel)
            .font(.system(size: fontSize, weight: .bold))
            .foregroundStyle(GuideColors.surface)
            .lineLimit(1)
            .padding(.horizontal, fontSize * 0.8)
            .padding(.vertical, fontSize * 0.3)
            .background(Capsule().fill(GuideColors.accent))
            .fixedSize()
            // The card's accessibility label already says "Now playing".
            .accessibilityHidden(true)
    }
}
