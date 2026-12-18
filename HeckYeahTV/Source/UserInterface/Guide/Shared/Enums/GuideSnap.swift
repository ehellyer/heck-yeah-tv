//
//  GuideSnap.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import CoreGraphics

/// Where a guide scroll comes to rest: a half-hour mark at the channel column's edge, and a row's top just below the
/// time ruler.  Used by both guides (SwiftUI's scroll target behavior, and the tvOS grid's focus scrolling).
///
/// Dev Note: - Why plain multiples work
/// - Horizontal: content x = 0 is the timeline origin, which is a half-hour mark, and the channel column is pinned
///   over the leading edge.  An offset of n half-hour widths puts mark n right at the column's edge.
/// - Vertical: the ruler is pinned over the top and rows repeat every row height + gap.  An offset of n strides puts
///   row n right below the ruler, the same as the un-scrolled grid shows row 0.
/// - Ends: within one step of the end, the scroll goes all the way to the end instead.  That keeps the last row fully
///   on screen (the top row is the one cut, not the last), and keeps the last programs reachable.
enum GuideSnap {
    
    /// `offset` rounded to the nearest multiple of `step`, or `max` when that multiple is within one step of it.
    static func snap(_ offset: CGFloat, step: CGFloat, max: CGFloat) -> CGFloat {
        guard step > 0, max > 0 else {
            return offset
        }
        let snapped = (offset / step).rounded() * step
        if snapped + step > max {
            return max
        }
        return Swift.max(snapped, 0)
    }
    
    /// The vertical offset that puts row `row` about in the middle of the rows area, snapped to a whole row.
    ///
    /// Row tops sit at ruler + gap + row × stride in the content (the ruler is pinned over the top), the same in
    /// both guides.
    /// - Parameters:
    ///   - containerHeight: The grid's visible height, ruler included.
    ///   - maxOffsetY: The furthest the grid scrolls down.
    static func offsetCentering(row: Int, metrics: GuideMetrics, containerHeight: CGFloat, maxOffsetY: CGFloat) -> CGFloat {
        let stride = metrics.rowHeight + metrics.rowGap
        let rulerHeight = metrics.rulerHeight + metrics.rulerTopPadding
        let rowsAreaHeight = containerHeight - rulerHeight
        let centeredY = metrics.rowGap + CGFloat(row) * stride + metrics.rowHeight / 2 - rowsAreaHeight / 2
        return snap(centeredY, step: stride, max: maxOffsetY)
    }
}
