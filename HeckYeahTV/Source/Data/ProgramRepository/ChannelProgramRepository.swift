//
//  ChannelProgramRepository.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation

/// Where the guide gets its program listings.
///
/// Each guide row asks for one channel over a time range and owns that request.  The guide never knows where the
/// data comes from.
///
/// Dev Note: - Planned EPG API
/// Today the only implementation reads SwiftData (`LocalChannelProgramRepository`).  Later, a REST API in front of a
/// database of cleaned-up program data (IPTV and HDHomeRun alike) plugs in behind this same protocol:
/// - Cache hit: SwiftData → caller.
/// - Partial hit or miss: SwiftData → caller (what's cached), then API → write to SwiftData → caller (complete).
///   That's why results come as a stream: cached data first, complete data second.
/// - Data is cached on demand, not bulk-loaded, so a time range already browsed needs no network call next time.
/// - Coverage is tracked per channel and UTC day, freshness by a server version (ETag) per channel and day.
/// - The repository batches and de-duplicates requests from many rows into a few API calls.
protocol ChannelProgramRepository: Sendable {
    
    /// The programs on `channelId` that overlap `range`, sorted by start time.
    ///
    /// The range is clipped with `ProgramRequestWindow` first.  The stream yields one or more snapshots, each a
    /// complete answer for the range so far, then finishes.  Cancelling the consuming task stops the stream.
    func programs(for channelId: ChannelId, in range: DateInterval) -> AsyncStream<[ProgramSlot]>
    
    /// What's on each of `channelIds` at `date`, keyed by channel.  Channels with nothing airing are left out.
    ///
    /// One request for many channels (Recents asks for its 10 at once), so the planned EPG API can answer it in one
    /// call.  Like `programs(for:in:)`, the stream yields one or more snapshots (cached, then complete), then finishes.
    func currentPrograms(for channelIds: [ChannelId], at date: Date) -> AsyncStream<[ChannelId: ProgramSlot]>
    
    /// The end time of the last program stored for any channel, or `nil` when there are no programs.
    /// The guide uses it to size the timeline.
    func latestProgramEnd() async -> Date?
}
