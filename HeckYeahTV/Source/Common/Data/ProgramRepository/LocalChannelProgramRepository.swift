//
//  LocalChannelProgramRepository.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftData

/// Reads program listings from SwiftData on a background context.
///
/// Each request yields once and finishes.  The fetch runs off the main actor so scrolling the guide stays smooth, and
/// returns `ProgramSlot` value snapshots because `@Model` objects can't leave the context that fetched them.
@ModelActor
actor LocalChannelProgramRepository: ChannelProgramRepository {
    
    nonisolated func programs(for channelId: ChannelId, in range: DateInterval) -> AsyncStream<[ProgramSlot]> {
        return AsyncStream { continuation in
            guard let window = ProgramRequestWindow.clip(range) else {
                continuation.yield([])
                continuation.finish()
                return
            }
            let task = Task {
                let programs = await self.fetchPrograms(channelId: channelId, in: window)
                if not(Task.isCancelled) {
                    continuation.yield(programs)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
    
    nonisolated func currentPrograms(for channelIds: [ChannelId], at date: Date) -> AsyncStream<[ChannelId: ProgramSlot]> {
        return AsyncStream { continuation in
            guard not(channelIds.isEmpty) else {
                continuation.yield([:])
                continuation.finish()
                return
            }
            let task = Task {
                let programs = await self.fetchCurrentPrograms(channelIds: channelIds, at: date)
                if not(Task.isCancelled) {
                    continuation.yield(programs)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
    
    func latestProgramEnd() -> Date? {
        var descriptor = FetchDescriptor<ChannelProgram>(sortBy: [SortDescriptor(\.endTime, order: .reverse)])
        descriptor.fetchLimit = 1
        do {
            return try modelContext.fetch(descriptor).first?.endTime
        } catch {
            logError("Failed to fetch the latest program end time.  Error: \(error)")
            return nil
        }
    }
    
    //MARK: - Private API
    
    private func fetchPrograms(channelId: ChannelId, in window: DateInterval) -> [ProgramSlot] {
        do {
            let descriptor = ChannelProgramPredicate(channelIds: [channelId], overlapping: window).fetchDescriptorDefaultSort()
            return try modelContext.fetch(descriptor).map(ProgramSlot.init(program:))
        } catch {
            logError("Failed to fetch programs for channelId: \(channelId).  Error: \(error)")
            return []
        }
    }
    
    /// One fetch for all the channels: programs on the air at `date` (started at or before it, ending after it).
    private func fetchCurrentPrograms(channelIds: [ChannelId], at date: Date) -> [ChannelId: ProgramSlot] {
        do {
            // A one-second range starting at `date`, so a program that starts exactly at `date` counts as on now.
            let instant = DateInterval(start: date, duration: 1)
            let descriptor = ChannelProgramPredicate(channelIds: channelIds, overlapping: instant).fetchDescriptorDefaultSort()
            var current: [ChannelId: ProgramSlot] = [:]
            for program in try modelContext.fetch(descriptor) {
                // Sorted by start time, so if guide data ever overlaps, the later start (the newer listing) wins.
                current[program.channelId] = ProgramSlot(program: program)
            }
            return current
        } catch {
            logError("Failed to fetch current programs for \(channelIds.count) channels.  Error: \(error)")
            return [:]
        }
    }
}
