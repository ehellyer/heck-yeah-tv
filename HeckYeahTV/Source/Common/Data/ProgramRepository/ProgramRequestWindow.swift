//
//  ProgramRequestWindow.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation

/// The time limits every program request follows.
///
/// - The guide never looks further back than its time ruler's left edge (`guideStart`).  Programs that ended before
///   it are deleted, so a request starts no earlier than that.
/// - A program must run more than `leadingEdgeTolerance` past `guideStart` to be returned.  Guide sources don't always
///   land on the minute (e.g. a movie from 12:00:01 to 2:30:01), and a seconds-long tail at the ruler's left edge
///   would otherwise be laid out with its full frame, left of the ruler.
/// - Guide data reaches at most `maxDaysAhead` days ahead, so a request ends no later than that.
/// - A request that starts beyond that limit asks for nothing (`clip` returns `nil`).
enum ProgramRequestWindow {
    
    /// How far ahead program data reaches.
    static let maxDaysAhead = 7
    
    /// How far past the ruler's left edge (`guideStart`) a program must run to be shown.  Covers source times that are
    /// off by seconds, without hiding real overlaps.
    static let leadingEdgeTolerance: TimeInterval = 60
    
    /// The start of the half hour containing `date` (e.g. 6:42 PM → 6:30 PM).
    static func startOfHalfHour(containing date: Date, calendar: Calendar = .current) -> Date {
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        components.minute = ((components.minute ?? 0) / 30) * 30
        return calendar.date(from: components) ?? date
    }
    
    /// The guide's time ruler left edge for a guide opened at `now`: the start of the current half hour.
    ///
    /// Compute it once when the guide opens and pass it to both the timeline (as its origin) and
    /// `deletePastChannelPrograms(endingBefore:)`, so a program still on the ruler (e.g. 10:00–10:20 when the guide opens
    /// at 10:25) isn't deleted and leaves a gap at the leading edge.
    static func guideStart(now: Date = .now, calendar: Calendar = .current) -> Date {
        return startOfHalfHour(containing: now, calendar: calendar)
    }
    
    /// The latest time guide data can reach, measured from `now`.
    static func latestEnd(now: Date = .now, calendar: Calendar = .current) -> Date {
        return calendar.date(byAdding: .day, value: maxDaysAhead, to: now) ?? now.addingTimeInterval(Double(maxDaysAhead) * 86_400)
    }
    
    /// Clips `range` to `guideStart` + `leadingEdgeTolerance` … now + `maxDaysAhead` days.
    ///
    /// Programs are matched by overlap (they end after the start and start before the end), so moving the start past
    /// `guideStart` by the tolerance drops only programs that end within it.  Programs running on past it are kept.
    /// - Returns: The clipped range, or `nil` when nothing is left (the range is in the past or too far ahead).
    static func clip(_ range: DateInterval, now: Date = .now, calendar: Calendar = .current) -> DateInterval? {
        let start = max(range.start, guideStart(now: now, calendar: calendar).addingTimeInterval(leadingEdgeTolerance))
        let end = min(range.end, latestEnd(now: now, calendar: calendar))
        guard start < end else { return nil }
        return DateInterval(start: start, end: end)
    }
}
