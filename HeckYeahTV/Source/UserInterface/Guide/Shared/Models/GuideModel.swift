//
//  GuideModel.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Shared state for one open guide: the timeline, the current time, which part of the timeline is on screen, and the
/// actions rows and the hero band trigger (watch, favorite, details, jump to now).
///
/// Used by the SwiftUI guide (iOS, macOS) and the UIKit guide (tvOS).
@MainActor @Observable
final class GuideModel {
    
    /// Maps time to x.  Rebuilt when the scale or the amount of guide data changes.
    private(set) var timeline: GuideTimeline
    
    /// The current time, updated every minute.  Drives the now line, progress bars and the clock.
    private(set) var now: Date = .now
    
    /// The part of the timeline on screen, widened by a buffer and snapped to half hours.  Rows draw only the program
    /// blocks in this range.  Snapping means it changes only when scrolling crosses a half hour, not on every frame.
    private(set) var visibleRange: DateInterval
    
    /// Bumped whenever a favorite changes, so star badges reload.
    private(set) var favoritesRevision = 0
    
    /// Bumped by Jump to Now.  The grid watches it and scrolls back to the start of the timeline.
    private(set) var jumpToNowRequest = 0
    
    /// What the hero band shows: a channel, and the program picked on it.
    struct HeroSelection: Equatable {
        let channelId: ChannelId
        /// `nil` when the channel has no guide information (its "No guide information" block was tapped, or nothing is
        /// on now).  The hero then shows the channel only.
        let program: ProgramSlot?
    }
    
    /// Starts as what's on now on the playing channel; tapping a block in the grid replaces it.  `nil` until loaded,
    /// or when no channel is playing.
    private(set) var heroSelection: HeroSelection?
    
    /// - Parameter origin: The time ruler's left edge (`ProgramRequestWindow.guideStart(now:)`).  It stays fixed while
    ///   the guide is open, so blocks don't jump while you look at them.
    init(origin: Date) {
        let timeline = GuideTimeline.make(origin: origin, latestProgramEnd: nil, minimumSpan: 3 * 3600, pointsPerMinute: 3)
        self.timeline = timeline
        self.visibleRange = timeline.range
    }
    
    //MARK: - Timeline
    
    /// Reads how far the stored guide data reaches, then rebuilds the timeline.
    func loadLatestProgramEnd() async {
        latestProgramEnd = await repository.latestProgramEnd()
        rebuildTimeline()
    }
    
    /// The grid's width from the last `updateLayout` call.
    var lastViewportWidth: CGFloat {
        return viewportWidth
    }
    
    /// Sets the scale and minimum span from the grid's visible width.
    /// - Parameters:
    ///   - viewportWidth: The grid's visible width, channel column included.
    ///   - channelColumnWidth: The pinned channel column's width (the timeline starts at its trailing edge).
    ///   - pointsPerMinute: Horizontal scale, usually `GuideMetrics.pointsPerMinute(viewportWidth:)`.
    func updateLayout(viewportWidth: CGFloat, channelColumnWidth: CGFloat, pointsPerMinute: CGFloat) {
        self.viewportWidth = viewportWidth
        let visibleMinutes = Double(max(viewportWidth - channelColumnWidth, 0) / pointsPerMinute)
        let minimumSpan = max(visibleMinutes * 60, GuideTimeline.halfHour)
        guard pointsPerMinute != self.pointsPerMinute
                || minimumSpan != self.minimumSpan
                || channelColumnWidth != self.channelColumnWidth else { return }
        self.pointsPerMinute = pointsPerMinute
        self.minimumSpan = minimumSpan
        self.channelColumnWidth = channelColumnWidth
        rebuildTimeline()
    }
    
    /// Updates the current time.  Called once a minute.
    func tick(_ date: Date = .now) {
        now = date
    }
    
    /// Called as the grid scrolls.  `minX` and `width` describe the visible rect in scroll content coordinates.
    func updateVisibleRect(minX: CGFloat, width: CGFloat) {
        lastVisibleMinX = minX
        lastVisibleWidth = width
        updateVisibleRange()
    }
    
    //MARK: - Actions
    
    /// Tunes to `channel` and closes the menu.
    func watch(_ channel: Channel?) {
        guard let channel else { return }
        withAnimation {
            appState.showAppMenu = false
        }
        swiftDataController.selectChannel(channel, screenName: .guide)
    }
    
    /// Whether the channel is a favorite in the selected bundle.  (Favorites are per bundle, so yes, you can love a
    /// channel in one bundle and ghost it in another.)
    func isFavorite(_ channelId: ChannelId?) -> Bool {
        return swiftDataController.isFavorite(channelId: channelId, channelBundleId: appState.selectedChannelBundleId)
    }

    /// Flips the favorite in the selected bundle and bumps `favoritesRevision` so the stars catch up.
    func toggleFavorite(_ channelId: ChannelId?) {
        swiftDataController.toggleIsFavorite(channelId: channelId, channelBundleId: appState.selectedChannelBundleId)
        favoritesRevision += 1
    }
    
    /// The selected bundle's name, for the Remove from Bundle item and its confirmation.
    var selectedBundleName: String? {
        return swiftDataController.channelBundle(for: appState.selectedChannelBundleId)?.name
    }
    
    /// Remove from Bundle is offered for Internet TV channels only.  Tuner lineups are synced whole into the bundle,
    /// and stay managed by the tuner's link in Settings.
    func canRemoveFromBundle(_ channel: Channel?) -> Bool {
        return channel?.isIPTV ?? false
    }
    
    /// A channel waiting on the Remove from Bundle confirmation.
    struct RemovalRequest: Equatable {
        let channelId: ChannelId
        let channelTitle: String
    }
    
    /// Set by the iOS / macOS menu's Remove from Bundle; GuideView shows the confirmation while it's set.  (tvOS asks
    /// with its own alert, see GuideViewController.)
    var pendingRemoval: RemovalRequest?
    
    /// Asks for confirmation before `removeFromBundle(_:)` (iOS / macOS).
    func requestRemoveFromBundle(_ channel: Channel?) {
        guard let channel, canRemoveFromBundle(channel) else { return }
        pendingRemoval = RemovalRequest(channelId: channel.id, channelTitle: channel.title)
    }
    
    /// Takes the channel out of the selected bundle (the user already confirmed).  Its row leaves the guide when the
    /// bundle map rebuilds.  A playing channel keeps playing, and stays in Recents.
    ///
    /// - Returns: `true` when the channel was removed.
    @discardableResult
    func removeFromBundle(_ channelId: ChannelId?) -> Bool {
        return swiftDataController.removeChannel(channelId: channelId, channelBundleId: appState.selectedChannelBundleId)
    }
    
    /// Starts the hero on what's on now on the playing channel, unless a block has already been tapped.
    func selectPlayingChannel() async {
        guard heroSelection == nil, let channelId = swiftDataController.selectedChannel?.id else { return }
        let now = self.now
        var current: ProgramSlot?
        for await programs in repository.programs(for: channelId, in: DateInterval(start: now, duration: 60)) {
            current = programs.first { $0.isAiring(at: now) }
        }
        // A block tapped while this loaded wins.
        guard heroSelection == nil, not(Task.isCancelled) else { return }
        heroSelection = HeroSelection(channelId: channelId, program: current)
    }
    
    /// Shows `program` in the hero (a program block was tapped, or on tvOS took focus).
    func select(_ program: ProgramSlot) {
        let selection = HeroSelection(channelId: program.channelId, program: program)
        if selection != heroSelection {
            heroSelection = selection
        }
    }
    
    /// Shows the channel, with no program, in the hero (a "No guide information" block was tapped).
    func selectNoGuide(channelId: ChannelId?) {
        guard let channelId else { return }
        heroSelection = HeroSelection(channelId: channelId, program: nil)
    }
    
    /// Shows a channel and `program` (or the channel alone) in the hero.  tvOS: a channel cell took focus, and the
    /// hero shows what's on it now.
    func selectChannel(_ channelId: ChannelId, program: ProgramSlot?) {
        let selection = HeroSelection(channelId: channelId, program: program)
        if selection != heroSelection {
            heroSelection = selection
        }
    }
    
    /// Opens the program details carousel on `program` (from the hero band, or a block's context menu).
    func showDetails(_ program: ProgramSlot) {
        guard let channelProgram = swiftDataController.channelProgram(id: program.id) else { return }
        appState.showProgramDetailCarousel = channelProgram
    }
    
    /// Asks the grid to scroll back to now.  For when you've time-traveled too far into next Tuesday.
    func jumpToNow() {
        jumpToNowRequest += 1
    }
    
    //MARK: - Private API
    
    @ObservationIgnored private let repository: any ChannelProgramRepository = InjectedValues[\.channelProgramRepository]
    @ObservationIgnored private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @ObservationIgnored private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    
    @ObservationIgnored private var latestProgramEnd: Date?
    @ObservationIgnored private var pointsPerMinute: CGFloat = 3
    @ObservationIgnored private var minimumSpan: TimeInterval = 3 * 3600
    @ObservationIgnored private var channelColumnWidth: CGFloat = 0
    @ObservationIgnored private var viewportWidth: CGFloat = 0
    @ObservationIgnored private var lastVisibleMinX: CGFloat = 0
    @ObservationIgnored private var lastVisibleWidth: CGFloat = 0
    
    /// The origin stays where it was when the guide opened, so blocks don't jump while you look at them.
    private func rebuildTimeline() {
        let rebuilt = GuideTimeline.make(origin: timeline.origin,
                                         latestProgramEnd: latestProgramEnd,
                                         minimumSpan: minimumSpan,
                                         pointsPerMinute: pointsPerMinute)
        if rebuilt != timeline {
            timeline = rebuilt
        }
        updateVisibleRange()
    }
    
    /// Recomputes `visibleRange` from the last visible rect.  Only publishes when the snapped range actually changes.
    private func updateVisibleRange() {
        // The grid's visible x range (the channel column covers the leading part of the visible rect).
        let gridMinX = lastVisibleMinX
        let gridMaxX = lastVisibleMinX + max(lastVisibleWidth - channelColumnWidth, 0)
        
        // Buffer of an hour on each side, snapped outward to half hours.
        let buffer: TimeInterval = 3600
        let half = GuideTimeline.halfHour
        let start = timeline.date(forX: gridMinX).addingTimeInterval(-buffer)
        let end = timeline.date(forX: gridMaxX).addingTimeInterval(buffer)
        let snappedStart = timeline.origin.addingTimeInterval((start.timeIntervalSince(timeline.origin) / half).rounded(.down) * half)
        let snappedEnd = timeline.origin.addingTimeInterval((end.timeIntervalSince(timeline.origin) / half).rounded(.up) * half)
        let range = DateInterval(start: snappedStart, end: max(snappedEnd, snappedStart))
        if range != visibleRange {
            visibleRange = range
        }
    }
}
