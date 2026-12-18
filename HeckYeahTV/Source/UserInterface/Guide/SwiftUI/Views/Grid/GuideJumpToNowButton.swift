//
//  GuideJumpToNowButton.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The "Now" button in the ruler's corner.  Scrolls the timeline back to the current half hour.
///
/// Uses the ruler's font so its text lines up with the time labels.  Neutral color on purpose: the red LIVE pill and
/// the red current-time pill are indicators, not buttons.  The hit area fills the ruler's height so it isn't a tiny
/// touch target.
struct GuideJumpToNowButton: View {
    
    let metrics: GuideMetrics
    let model: GuideModel
    
    var body: some View {
        Button {
            model.jumpToNow()
        } label: {
            Text("Now")
                .font(metrics.rulerFont)
                .foregroundStyle(GuideColors.text)
                .padding(.horizontal, metrics.rulerFontSize * 1.1)
                .padding(.vertical, metrics.rulerFontSize * 0.35)
                .background(Capsule().fill(GuideColors.rulerButton))
                .overlay(Capsule().strokeBorder(GuideColors.rulerButtonStroke))
                // Center the text in the same band as the ruler's time labels…
                .frame(height: metrics.rulerLabelBandHeight)
                // …but let the tap area run the full ruler height.
                .frame(maxHeight: .infinity, alignment: .top)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Jump to now")
        .accessibilityHint("Scrolls the guide back to the current time")
    }
}
