//
//  ChannelProgramPredicate.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 4/24/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftData
import Foundation

/// Query builder for `ChannelProgram` models — your EPG's best friend.
///
/// Non-nil filter criteria are AND-ed together; all must match.
struct ChannelProgramPredicate {

    /// Sets up optional filter criteria.
    /// - Parameters:
    ///   - channelId: Only programs for this channel. Leave `nil` to get the whole TV guide.
    ///   - channelIds: Only programs for any of these channels.  Leave `nil` for every channel.
    ///   - overlapping: Only programs that are on the air at some point in this range (they end after it starts and
    ///     start before it ends).  Leave `nil` for all times.
    init(channelId: ChannelId? = nil, channelIds: [ChannelId]? = nil, overlapping: DateInterval? = nil) {
        self.channelId = channelId
        self.channelIds = channelIds
        self.overlapping = overlapping
    }

    /// Returns a fetch descriptor sorted by `startTime` ascending — because time travel isn't supported yet.
    func fetchDescriptorDefaultSort() -> FetchDescriptor<ChannelProgram> {
        var descriptor = FetchDescriptor<ChannelProgram>()
        descriptor.predicate = predicate()
        descriptor.sortBy = sortDescriptor()
        return descriptor
    }

    /// Returns a fetch descriptor with optional sorting — unsorted by default, like TV before the program guide existed.
    /// - Parameter sortBy: Sort descriptors to apply. Defaults to none — time is an illusion anyway.
    func fetchDescriptor(sortBy: [SortDescriptor<ChannelProgram>] = []) -> FetchDescriptor<ChannelProgram> {
        var descriptor = FetchDescriptor<ChannelProgram>()
        descriptor.predicate = predicate()
        descriptor.sortBy = sortBy
        return descriptor
    }

    /// Default sort: `startTime` ascending. First come, first served.
    func sortDescriptor() -> [SortDescriptor<ChannelProgram>] {
        return [SortDescriptor<ChannelProgram>(\.startTime, order: .forward)]
    }

    /// AND-s all non-nil criteria into one predicate. No channel specified? You get the whole guide.
    func predicate() -> Predicate<ChannelProgram> {

        var conditions: [Predicate<ChannelProgram>] = []

        if let channelId {
            conditions.append( #Predicate<ChannelProgram> { $0.channelId == channelId })
        }

        if let channelIds {
            conditions.append( #Predicate<ChannelProgram> { channelIds.contains($0.channelId) })
        }

        if let overlapping {
            let rangeStart = overlapping.start
            let rangeEnd = overlapping.end
            conditions.append( #Predicate<ChannelProgram> { $0.endTime > rangeStart && $0.startTime < rangeEnd })
        }

        // Combine conditions using '&&' (AND)
        if conditions.isEmpty {
            return #Predicate { _ in true } // Return a predicate that always evaluates to true if no predicate conditions exist.
        } else {
            let compoundPredicate = conditions.reduce(#Predicate { _ in true }) { current, next in
                #Predicate { current.evaluate($0) && next.evaluate($0) }
            }
            return compoundPredicate
        }
    }

    //MARK: - Private API

    private var channelId: ChannelId?
    private var channelIds: [ChannelId]?
    private var overlapping: DateInterval?
}
