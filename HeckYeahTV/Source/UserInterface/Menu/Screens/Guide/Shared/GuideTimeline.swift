//
//  GuideTimeline.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import CoreGraphics

/// Maps time to horizontal position in the guide, and back.  The time ruler, the program blocks, the now line and
/// Jump to Now all use it, so they stay lined up.
///
/// x = 0 is `origin`, the start of the half hour that was current when the guide opened.  A program block's left edge
/// is `x(for: startTime)` and its right edge `x(for: endTime)`.
struct GuideTimeline: Equatable, Sendable {
    
    /// The start of the timeline (x = 0).
    let origin: Date
    
    /// The end of the timeline (x = `contentWidth`).
    let end: Date
    
    /// Horizontal scale.
    let pointsPerMinute: CGFloat
    
    static let halfHour: TimeInterval = 30 * 60
    
    /// The time range the timeline covers.
    var range: DateInterval {
        return DateInterval(start: origin, end: end)
    }
    
    /// The width of the whole timeline, in points.
    var contentWidth: CGFloat {
        return x(for: end)
    }
    
    /// The x position of `date`.  Dates before `origin` are negative.
    func x(for date: Date) -> CGFloat {
        return CGFloat(date.timeIntervalSince(origin) / 60) * pointsPerMinute
    }
    
    /// The time at position `x`.
    func date(forX x: CGFloat) -> Date {
        return origin.addingTimeInterval(Double(x / pointsPerMinute) * 60)
    }
    
    /// Half-hour marks (6:30, 7:00, 7:30 …) that fall inside `interval`, clipped to the timeline.
    func halfHourMarks(in interval: DateInterval) -> [Date] {
        let start = max(interval.start, origin)
        let stop = min(interval.end, end)
        guard start <= stop else { return [] }
        // origin is on a half hour, so marks are origin + n half hours.
        let firstIndex = Int((start.timeIntervalSince(origin) / Self.halfHour).rounded(.up))
        var marks: [Date] = []
        var mark = origin.addingTimeInterval(Double(firstIndex) * Self.halfHour)
        while mark <= stop {
            marks.append(mark)
            mark = mark.addingTimeInterval(Self.halfHour)
        }
        return marks
    }
    
    /// Builds a timeline starting at `origin`.
    /// - Parameters:
    ///   - origin: The time ruler's left edge, from `ProgramRequestWindow.guideStart(now:)`.  The same date is passed to
    ///     the past-program cleanup, so nothing still on the ruler gets deleted.
    ///   - latestProgramEnd: The end of the last stored program.  The timeline reaches it, but never past
    ///     `ProgramRequestWindow.maxDaysAhead` days.
    ///   - minimumSpan: The shortest the timeline can be, so it always fills the visible width (even with no programs).
    ///   - pointsPerMinute: Horizontal scale.
    static func make(origin: Date,
                     latestProgramEnd: Date?,
                     minimumSpan: TimeInterval,
                     pointsPerMinute: CGFloat) -> GuideTimeline {
        let latestAllowed = ProgramRequestWindow.latestEnd(now: origin)
        var end = min(latestProgramEnd ?? origin, latestAllowed)
        end = max(end, origin.addingTimeInterval(minimumSpan))
        
        // Round up to a half hour so the ruler ends on a mark.
        let overshoot = end.timeIntervalSince(origin).truncatingRemainder(dividingBy: halfHour)
        if overshoot > 0 {
            end = end.addingTimeInterval(halfHour - overshoot)
        }
        return GuideTimeline(origin: origin, end: end, pointsPerMinute: max(pointsPerMinute, 0.1))
    }
}

/// Where a guide scroll comes to rest: a half-hour mark at the channel column's edge, and a row's top just below the
/// time ruler.  Used by both guides (SwiftUI's scroll target behavior, and the tvOS grid's focus scrolling).
///
/// Dev Note: - Why plain multiples work
/// - Horizontal: content x = 0 is the timeline origin, which is a half-hour mark, and the channel column is pinned
///   over the leading edge.  An offset of n half-hour widths puts mark n right at the column's edge.
/// - Vertical: the ruler is pinned over the top and rows repeat every row height + gap.  An offset of n strides puts
///   row n right below the ruler, the same as the unscrolled grid shows row 0.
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
