//
//  GuideTimeRulerView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The time ruler along the top of the guide grid: half-hour labels and ticks on the same scale as the program
/// blocks, the red current-time pill, and a pinned corner with the date and the Now button.
///
/// The grid pins it to the top (section header) and it scrolls horizontally with the rows.
struct GuideTimeRulerView: View {
    
    let metrics: GuideMetrics
    let model: GuideModel
    
    /// The current-time pill's measured width, so it can be kept clear of the pinned corner.
    @State private var nowPillWidth: CGFloat = 0
    
    var body: some View {
        let timeline = model.timeline
        let columnWidth = metrics.channelColumnWidth
        let bandHeight = metrics.rulerLabelBandHeight
        let nowX = columnWidth + timeline.x(for: model.now)
        
        ZStack(alignment: .topLeading) {
            ForEach(timeline.halfHourMarks(in: model.visibleRange), id: \.self) { mark in
                let x = columnWidth + timeline.x(for: mark)
                let isHour = Calendar.current.component(.minute, from: mark) == 0
                let tickHeight = metrics.rulerHeight * (isHour ? 0.3 : 0.18)
                
                Rectangle()
                    .fill(Color.white.opacity(isHour ? 0.3 : 0.18))
                    .frame(width: 1, height: tickHeight)
                    .offset(x: x, y: metrics.rulerHeight - tickHeight)
                
                Text(label(for: mark, isHour: isHour))
                    .font(.system(size: metrics.rulerFontSize, weight: isHour ? .bold : .medium))
                    .foregroundStyle(isHour ? GuideColors.text : GuideColors.secondaryText)
                    .fixedSize()
                    .frame(height: bandHeight)
                    .offset(x: x + metrics.rulerFontSize * 0.4)
            }
            
            // Current time: a red pill below the labels, and the top of the now line.
            if nowX >= columnWidth {
                Rectangle()
                    .fill(GuideColors.nowLine)
                    .frame(width: 2, height: metrics.rulerHeight - bandHeight)
                    .offset(x: nowX - 1, y: bandHeight)
                
                Text(model.now.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                    .font(.system(size: metrics.rulerFontSize * 0.85, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(GuideColors.nowLine))
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { nowPillWidth = $0 }
                    .frame(width: 80, height: metrics.rulerHeight - bandHeight)
                    .offset(x: nowX - 40, y: bandHeight)
                    .visualEffect { [halfPillWidth = nowPillWidth / 2] content, proxy in
                        // `offset` doesn't move the layout frame the proxy reports (its minX is the ruler's leading
                        // edge in the scroll view), so add the line's position, nowX, back in.
                        let lineX = proxy.frame(in: .scrollView(axis: .horizontal)).minX + nowX
                        // The pill is wider than the line.  When the line nears the pinned corner, nudge the pill
                        // right so it stays fully inside the guide; hide it once the line itself is under the corner.
                        let minimumCenterX = columnWidth + halfPillWidth + 2
                        return content
                            .offset(x: max(0, minimumCenterX - lineX))
                            .opacity(lineX < columnWidth ? 0 : 1)
                    }
                    .accessibilityLabel("Current time \(model.now.formatted(date: .omitted, time: .shortened))")
            }
            
            corner
                .frame(width: columnWidth, height: metrics.rulerHeight)
                .background(GuideColors.ruler)
                .pinnedToLeadingEdge()
                .zIndex(1)
        }
        .frame(width: columnWidth + timeline.contentWidth, height: metrics.rulerHeight, alignment: .topLeading)
        // Room above the labels so the Now button's capsule isn't clipped at the grid's top edge.
        .padding(.top, metrics.rulerTopPadding)
        .background(GuideColors.ruler)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
        }
    }
    
    /// The date (wider layouts) and the Now button.
    private var corner: some View {
        HStack(alignment: .top, spacing: 4) {
            if not(metrics.isCompactColumn) {
                Text(model.now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.system(size: metrics.rulerFontSize, weight: .semibold))
                    .foregroundStyle(GuideColors.secondaryText)
                    .frame(height: metrics.rulerLabelBandHeight)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            GuideJumpToNowButton(metrics: metrics, model: model)
        }
        .padding(.horizontal, metrics.isCompactColumn ? 4 : metrics.rulerFontSize * 0.6)
        .frame(maxWidth: .infinity, alignment: .center)
    }
    
    /// "7:00 PM" on the hour, "7:30" on the half hour, and the weekday at midnight.
    private func label(for mark: Date, isHour: Bool) -> String {
        let calendar = Calendar.current
        if calendar.component(.hour, from: mark) == 0, isHour {
            return mark.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        }
        if isHour {
            return mark.formatted(.dateTime.hour().minute())
        }
        return mark.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
    }
}
