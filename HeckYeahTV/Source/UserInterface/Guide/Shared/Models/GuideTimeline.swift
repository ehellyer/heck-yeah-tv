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
    
    /// The guide's unit of time.  Rulers tick, scrolls snap and ranges round on it.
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
    
    /// The width of a one-hour program block (its edges inset by `blockInset`).  Context menu previews of wider
    /// blocks are capped at it, so the system doesn't scale them down to a sliver.  It follows the ruler's scale, so
    /// the cap suits every screen size and orientation.
    func oneHourBlockWidth(blockInset: CGFloat) -> CGFloat {
        return max(pointsPerMinute * 60 - blockInset * 2, 1)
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
