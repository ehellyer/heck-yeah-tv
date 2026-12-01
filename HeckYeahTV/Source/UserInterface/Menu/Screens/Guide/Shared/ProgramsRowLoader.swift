//
//  ProgramsRowLoader.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/30/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftData

@MainActor
final class ProgramsRowLoader: ObservableObject {
    @Published var programResult: ProgramsResult?
    
    private var task: Task<Void, Never>?
    private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    
    /// A finished program load, tagged with the channel ID it was for, so a reused cell can ignore results meant for its past life.
    struct ProgramsResult {
        let channelId: ChannelId
        let programs: [ChannelProgram]
    }
    
    func cancel() {
        task?.cancel()
        task = nil
    }
    
    func load(channelId: ChannelId) {
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            do {
                // Simulate loading delay in preview mode
                if PreviewDetector.isRunningInPreview {
                    try await Task.sleep(nanoseconds: 2_500_000_000)
                }
                let programs = swiftDataController.channelPrograms(for: channelId)
                try Task.checkCancellation()
                self.programResult = ProgramsResult(channelId: channelId, programs: programs)
            } catch is CancellationError {
                // Cancelled: keep the last result.
            } catch {
                self.programResult = nil
            }
        }
    }
}
