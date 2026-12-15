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
            let descriptor = ChannelProgramPredicate(channelId: channelId, overlapping: window).fetchDescriptorDefaultSort()
            return try modelContext.fetch(descriptor).map(ProgramSlot.init(program:))
        } catch {
            logError("Failed to fetch programs for channelId: \(channelId).  Error: \(error)")
            return []
        }
    }
}
