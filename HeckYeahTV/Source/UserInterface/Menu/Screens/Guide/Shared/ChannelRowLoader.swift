//
//  ChannelRowLoader.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 10/14/25.
//  Copyright © 2025 Hellyer Multimedia.
//

import Foundation
import SwiftData

@MainActor
final class ChannelRowLoader: ObservableObject {
    @Published var channelResult: ChannelResult?
    
    private var task: Task<Void, Never>?
    private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    
    /// A finished lookup, tagged with the channel ID it was for, so a reused cell can ignore results meant for its past life.
    /// A `nil` channel means the lookup came back empty.
    struct ChannelResult {
        let channelId: ChannelId
        let channel: Channel?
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
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                }
                let channel = swiftDataController.channel(for: channelId)
                try Task.checkCancellation()
                self.channelResult = ChannelResult(channelId: channelId, channel: channel)
            } catch is CancellationError {
                // Cancelled: keep the last result.
            } catch {
                self.channelResult = nil
            }
        }
    }
}
