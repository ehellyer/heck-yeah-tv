//
//  GuideProgramStore.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/15/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation

/// The tvOS guide's program listings, one list per channel, loaded from the program repository as rows come on
/// screen and kept while the guide is open.
///
/// Each list covers the timeline's range.  When the range changes (the timeline grew once the guide data's end was
/// read), `reset(range:)` drops everything and rows load again.
@MainActor
final class GuideProgramStore {

    /// Called with each list that arrives.  The grid stores it with `setPrograms(_:for:)` inside a batch update, so
    /// its item counts change together with the data.
    var onLoad: ((ChannelId, [ProgramSlot]) -> Void)?

    /// The range every list covers.  `nil` until the timeline is known.
    private(set) var range: DateInterval?

    /// The programs on `channelId`, sorted by start time.  `nil` until loaded; empty for a channel with no guide
    /// information.
    func programs(for channelId: ChannelId) -> [ProgramSlot]? {
        return programsByChannel[channelId]
    }

    /// Stores a loaded list.
    func setPrograms(_ programs: [ProgramSlot], for channelId: ChannelId) {
        programsByChannel[channelId] = programs
    }

    /// Starts loading `channelId`'s programs, unless they're loaded or loading.
    func loadIfNeeded(_ channelId: ChannelId) {
        guard let range, programsByChannel[channelId] == nil, loadTasks[channelId] == nil else { return }
        loadTasks[channelId] = Task { [weak self, repository] in
            for await programs in repository.programs(for: channelId, in: range) {
                guard not(Task.isCancelled), let self, self.range == range else { return }
                if programs != self.programsByChannel[channelId] {
                    self.onLoad?(channelId, programs)
                }
            }
            // After a reset, a newer load may own this slot.
            if let self, not(Task.isCancelled), self.range == range {
                self.loadTasks[channelId] = nil
            }
        }
    }

    /// Drops every list and pending load; lists load again for `range`.
    func reset(range: DateInterval) {
        loadTasks.values.forEach { $0.cancel() }
        loadTasks.removeAll()
        programsByChannel.removeAll()
        self.range = range
    }

    //MARK: - Private API

    private let repository: any ChannelProgramRepository = InjectedValues[\.channelProgramRepository]
    private var programsByChannel: [ChannelId: [ProgramSlot]] = [:]
    private var loadTasks: [ChannelId: Task<Void, Never>] = [:]
}
