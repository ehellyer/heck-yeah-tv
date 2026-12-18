//
//  RecentsModel.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// State and actions for the Recents screen: the current time, what's on now on each recent channel, and the card
/// actions (watch, favorite, program details, remove from Recents).
@MainActor @Observable
final class RecentsModel {
    
    /// The current time, updated every minute.  Drives the progress bars and "min left".
    private(set) var now: Date = .now
    
    /// What's on now, by channel.  Channels with no guide information aren't in it.
    private(set) var currentPrograms: [ChannelId: ProgramSlot] = [:]
    
    /// Bumped whenever a favorite changes, so the cards' star badges reload.
    private(set) var favoritesRevision = 0
    
    //MARK: - Programs
    
    /// Keeps `now` and `currentPrograms` up to date for `channelIds` until the task is cancelled: loads right away,
    /// then again at the top of every minute (so a program that just ended gives way to the next one).
    func trackCurrentPrograms(for channelIds: [ChannelId]) async {
        while not(Task.isCancelled) {
            now = .now
            await loadCurrentPrograms(for: channelIds, at: now)
            let seconds = 60 - Calendar.current.component(.second, from: .now)
            try? await Task.sleep(for: .seconds(seconds))
        }
    }
    
    //MARK: - State
    
    /// True for the channel that's playing (always the first card, since picking a channel makes it the newest).
    func isPlaying(_ channelId: ChannelId) -> Bool {
        return swiftDataController.selectedChannel?.id == channelId
    }
    
    /// Whether the channel is a favorite in the selected bundle.
    func isFavorite(_ channelId: ChannelId) -> Bool {
        return swiftDataController.isFavorite(channelId: channelId, channelBundleId: appState.selectedChannelBundleId)
    }
    
    //MARK: - Actions
    
    /// Tunes to `channel` and closes the menu.  On the playing card this just closes the menu (and turns pause off).
    func watch(_ channel: Channel) {
        // Close the menu first.  Changing channel can swap the player view (VLC <-> AVPlayer) right away, and a menu
        // change made straight after that update was sometimes never drawn, leaving the menu up (B10).
        withAnimation {
            appState.showAppMenu = false
        }
        swiftDataController.selectChannel(channel, screenName: .recents)
    }
    
    /// Flips the favorite in the selected bundle and bumps `favoritesRevision` so the stars catch up.
    func toggleFavorite(_ channelId: ChannelId) {
        swiftDataController.toggleIsFavorite(channelId: channelId, channelBundleId: appState.selectedChannelBundleId)
        favoritesRevision += 1
    }
    
    /// Opens the program details carousel on `program`.
    func showDetails(_ program: ProgramSlot) {
        guard let channelProgram = swiftDataController.channelProgram(id: program.id) else { return }
        appState.showProgramDetailCarousel = channelProgram
    }
    
    /// Removes the channel from the viewing history.  Never the playing channel.
    func removeFromRecents(_ channelId: ChannelId) {
        guard not(isPlaying(channelId)) else { return }
        withAnimation {
            swiftDataController.removeRecentlyViewedChannel(channelId: channelId)
        }
    }
    
    //MARK: - Private API
    
    @ObservationIgnored private let repository: any ChannelProgramRepository = InjectedValues[\.channelProgramRepository]
    @ObservationIgnored private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @ObservationIgnored private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    
    private func loadCurrentPrograms(for channelIds: [ChannelId], at date: Date) async {
        for await programs in repository.currentPrograms(for: channelIds, at: date) {
            guard not(Task.isCancelled) else { return }
            if programs != currentPrograms {
                currentPrograms = programs
            }
        }
    }
}
