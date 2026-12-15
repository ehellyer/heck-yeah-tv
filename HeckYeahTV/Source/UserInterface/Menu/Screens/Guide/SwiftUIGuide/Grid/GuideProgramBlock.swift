//
//  GuideProgramBlock.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// One program in the guide grid.  Its width is the program's length on the timeline, so its left edge sits on the
/// start time and its right edge on the end time.
///
/// - Airing now: tinted, with elapsed progress along the bottom edge.
/// - Started before the timeline: "‹ Title" and "Started 5:00 PM".
/// - The title sticks next to the channel column while the block scrolls off screen.
/// - Tap shows the program in the hero band (outlined while it's there).  Long-press / right-click opens the guide
///   context menu.
struct GuideProgramBlock: View {
    
    let program: ProgramSlot
    let width: CGFloat
    let metrics: GuideMetrics
    let timeline: GuideTimeline
    let now: Date
    let channel: Channel?
    let isFavorite: Bool
    /// True while the hero band shows this program.
    let isSelected: Bool
    let model: GuideModel
    
    @State private var isHovered = false
    
    var body: some View {
        let isNow = program.isAiring(at: now)
        
        GuideBlockButton(cornerRadius: metrics.cornerRadius, pinnedInsets: GuideBlockPreview.pinnedInsets(metrics: metrics)) {
            model.select(program)
        } label: {
            face(width: width, isSticky: true)
        } menuItems: {
            GuideContextMenu(channel: channel, isFavorite: isFavorite, program: program, model: model)
        } preview: { visibleRect in
            let size = GuideBlockPreview.size(visibleRect: visibleRect, blockWidth: width, rowHeight: metrics.rowHeight)
            face(width: size.width, isSticky: false)
                .frame(width: size.width, height: metrics.rowHeight)
                .guideBlockPreviewCrop(visibleRect: visibleRect, height: size.height)
        }
        .onHover { isHovered = $0 }
        .accessibilityLabel("\(program.title), \(Self.timeText(program.startTime)) to \(Self.timeText(program.endTime))\(isNow ? ", on now" : "")")
        .accessibilityHint("Shows the program above the guide")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    
    /// The block's look at `width`.  `isSticky` keeps the title next to the channel column while the block scrolls
    /// under it; the long-press preview isn't in the scroll view, so it doesn't use it.
    private func face(width: CGFloat, isSticky: Bool) -> some View {
        let isNow = program.isAiring(at: now)
        let startedEarlier = program.startTime < timeline.origin
        let shape = RoundedRectangle(cornerRadius: metrics.cornerRadius)
        
        return ZStack(alignment: .bottomLeading) {
            shape.fill(fillColor(isNow: isNow))
            
            if isNow {
                // The share of the program that has aired, as a share of the width shown.
                let elapsed = now.timeIntervalSince(program.startTime) / program.endTime.timeIntervalSince(program.startTime)
                Rectangle()
                    .fill(GuideColors.accent)
                    .frame(width: max(width * CGFloat(elapsed), 0), height: max(3, metrics.rowHeight * 0.05))
            }
            
            VStack(alignment: .leading, spacing: 1) {
                Text(startedEarlier ? "‹ \(program.title)" : program.title)
                    .font(.system(size: metrics.blockTitleSize, weight: .semibold))
                    .foregroundStyle(GuideColors.text)
                Text(subtitle(startedEarlier: startedEarlier))
                    .font(.system(size: metrics.blockSubtitleSize))
                    .foregroundStyle(GuideColors.secondaryText)
            }
            .lineLimit(1)
            .padding(.horizontal, metrics.blockTitleSize * 0.65)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            // Keep the title readable next to the channel column, but leave at least ~70 pt of title inside the block.
            .stickyLeadingEdge(inset: metrics.channelColumnWidth, maxOffset: isSticky ? width - 70 : 0)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(strokeColor, lineWidth: isSelected ? 2 : 1))
        .contentShape(shape)
    }
    
    private func fillColor(isNow: Bool) -> Color {
        if isHovered {
            return GuideColors.blockHover
        }
        return isNow ? GuideColors.blockNow : GuideColors.block
    }
    
    private var strokeColor: Color {
        if isSelected {
            return GuideColors.accent
        }
        return isHovered ? GuideColors.blockHoverStroke : GuideColors.blockStroke
    }
    
    private func subtitle(startedEarlier: Bool) -> String {
        if startedEarlier {
            return "Started \(program.startTime.formatted(date: .omitted, time: .shortened))"
        }
        return "\(Self.timeText(program.startTime)) – \(Self.timeText(program.endTime))"
    }
    
    /// "7:30" (no AM/PM; the ruler shows it).
    static func timeText(_ date: Date) -> String {
        return date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
    }
}

/// The block for a channel with no guide information (all IPTV channels today).  It spans the whole timeline.  Tap
/// shows the channel (with no program) in the hero band.
struct GuideNoProgramsBlock: View {
    
    let width: CGFloat
    let metrics: GuideMetrics
    let channel: Channel?
    let isFavorite: Bool
    /// True while the hero band shows this channel.
    let isSelected: Bool
    let model: GuideModel
    
    var body: some View {
        GuideBlockButton(cornerRadius: metrics.cornerRadius, pinnedInsets: GuideBlockPreview.pinnedInsets(metrics: metrics)) {
            model.selectNoGuide(channelId: channel?.id)
        } label: {
            face(maxOffset: width - 200)
        } menuItems: {
            GuideContextMenu(channel: channel, isFavorite: isFavorite, program: nil, model: model)
        } preview: { visibleRect in
            let size = GuideBlockPreview.size(visibleRect: visibleRect, blockWidth: width, rowHeight: metrics.rowHeight)
            face(maxOffset: 0)
                .frame(width: size.width, height: metrics.rowHeight)
                .guideBlockPreviewCrop(visibleRect: visibleRect, height: size.height)
        }
        .accessibilityLabel("No guide information for \(channel?.title ?? "this channel")")
        .accessibilityHint("Shows the channel above the guide")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    
    /// The block's look.  `maxOffset` limits how far the title sticks along (0 for the long-press preview).
    private func face(maxOffset: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: metrics.cornerRadius)
        
        return Text("No guide information")
            .font(.system(size: metrics.blockTitleSize, weight: .semibold))
            .foregroundStyle(GuideColors.secondaryText)
            .lineLimit(1)
            .padding(.horizontal, metrics.blockTitleSize * 0.65)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .stickyLeadingEdge(inset: metrics.channelColumnWidth, maxOffset: maxOffset)
            .background(shape.fill(GuideColors.noGuideBlock))
            .clipShape(shape)
            .overlay(shape.strokeBorder(isSelected ? GuideColors.accent : GuideColors.blockStroke, lineWidth: isSelected ? 2 : 1))
            .contentShape(shape)
    }
}

/// Sizing for a block's long-press preview.
enum GuideBlockPreview {
    
    /// Widest preview the system shows unscaled everywhere.  In iPhone landscape the menu sits beside the preview,
    /// leaving it only about 340 pt; anything wider is scaled down to a sliver.
    static let maxWidth: CGFloat = 320
    
    /// The scroll view edges covered by pinned views: the channel column (leading) and the time ruler (top).
    static func pinnedInsets(metrics: GuideMetrics) -> EdgeInsets {
        return EdgeInsets(top: metrics.rulerHeight + metrics.rulerTopPadding,
                          leading: metrics.channelColumnWidth,
                          bottom: 0,
                          trailing: 0)
    }
    
    /// The preview's size: the block's on-screen part, no wider than `maxWidth`.  The system centers the preview on
    /// that part, so it covers only what was already showing: no channel column, no ruler, no scaling.
    static func size(visibleRect: CGRect?, blockWidth: CGFloat, rowHeight: CGFloat) -> CGSize {
        guard let visibleRect, visibleRect.width > 0, visibleRect.height > 0 else {
            return CGSize(width: min(blockWidth, maxWidth), height: rowHeight)
        }
        return CGSize(width: min(visibleRect.width, maxWidth), height: min(visibleRect.height, rowHeight))
    }
}

extension View {
    
    /// Cuts a full-height block preview to `height`, keeping the part that's on screen: the bottom when the row's
    /// top is under the ruler, otherwise the top.
    func guideBlockPreviewCrop(visibleRect: CGRect?, height: CGFloat) -> some View {
        let isTopHidden = (visibleRect?.minY ?? 0) > 0
        return frame(height: height, alignment: isTopHidden ? .bottom : .top)
            .clipped()
    }
}
