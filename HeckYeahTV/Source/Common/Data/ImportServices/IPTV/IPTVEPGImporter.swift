//
//  IPTVEPGImporter.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/28/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftData

/// Imports IPTV program guide (EPG) data from the Heck Yeah TV guide service into SwiftData, off the main actor.
///
/// Requests programs for every IPTV channel in the store, from the guide's time ruler start
/// (`ProgramRequestWindow.guideStart()`) to `fetchSpan` later.  `IPTVEPGController` makes the network calls in batches,
/// and each batch is saved here on this actor's background context as soon as it arrives.
///
/// Dev note: The guide reads programs through `LocalChannelProgramRepository`, which fetches from the store, so programs
/// saved here show up the next time a row loads.  No main context refresh is needed.
@ModelActor
actor IPTVEPGImporter {
    
    deinit {
        logDebug("Deallocated")
    }
    
    /// How far past the guide's time ruler start to request programs.
    static let fetchSpan: TimeInterval = 48 * 3600
    
    /// How long a successful fetch counts as fresh.  After this, the next launch or return to the foreground fetches everything again.
    static let refreshInterval: TimeInterval = 3 * 3600
    
    //MARK: - Private API
    
    /// Guide ids (`Channel.guideId`) of every IPTV channel in the store.  Several streams can share a guide id, and
    /// `IPTVEPGController` drops the duplicates.
    private func iptvGuideIds() -> [String] {
        do {
            let providerIds = try ChannelProvider.providerIds(of: .iptv, in: modelContext)
            guard not(providerIds.isEmpty) else { return [] }
            var descriptor = ChannelPredicate(providerIds: providerIds).fetchDescriptor()
            descriptor.propertiesToFetch = [\.guideId]
            return try modelContext.fetch(descriptor).compactMap(\.guideId)
        } catch {
            logError("Unable to fetch IPTV channel guide ids.  Error: \(error)")
            return []
        }
    }
    
    /// Saves one batch of guide service programs as `ChannelProgram`s (insert or update, keyed on `ChannelProgram.id`).
    ///
    /// Programs are matched to channels by `guideId` (`Channel.guideId`) and stored under `Channel.id`, which is what the guide
    /// looks up.  A guide id that matches several channels gets one row per channel.  Programs with no matching channel are skipped.
    ///
    /// - Returns: The number of `ChannelProgram` rows inserted or updated.
    private func save(_ programs: [EPGProgram]) throws -> Int {
        guard not(programs.isEmpty) else { return 0 }
        
        // Which channels carry these guide ids?  (Usually one each, but a guide id can be shared.)
        let guideIds = Array(Set(programs.map(\.guideId)))
        var channelDescriptor = FetchDescriptor<Channel>(predicate: #Predicate { channel in
            channel.guideId.flatMap { guideIds.contains($0) } ?? false
        })
        channelDescriptor.propertiesToFetch = [\.id, \.guideId]
        let channelIdsByGuideId: [String: [ChannelId]] = try modelContext.fetch(channelDescriptor)
            .reduce(into: [:]) { result, channel in
                guard let guideId = channel.guideId else { return }
                result[guideId, default: []].append(channel.id)
            }
        
        // Insert.  ChannelProgram.id is #Unique, so a program already in the store is updated in place.
        var importCount = 0
        for program in programs {
            for channelId in channelIdsByGuideId[program.guideId] ?? [] {
                modelContext.insert(program.channelProgram(channelId: channelId))
                importCount += 1
            }
        }
        
        try modelContext.saveChangesIfNeeded()
        return importCount
    }
    
    //MARK: - Internal API
    
    /// True when no fetch has succeeded within the last `refreshInterval` (or ever).
    static func needsRefresh(now: Date = .now) async -> Bool {
        let lastFetch = await MainActor.run { InjectedValues[\.sharedAppState].dateLastIPTVProgramFetch }
        guard let lastFetch else { return true }
        return now.timeIntervalSince(lastFetch) >= refreshInterval
    }
    
    /// Fetches and stores programs for every IPTV channel, from the guide's time ruler start to `fetchSpan` later.
    ///
    /// Only one load runs at a time, app wide (`AppStateProvider.isReloadingEPG`).  Progress and the result are published
    /// to `AppStateProvider.epgLoadStatus`.
    /// - Returns: How it went, under `ImportStage.iptvEPGPrograms`.  Empty if a load is already running.
    func load() async -> FetchSummary {
        
        // Guard against concurrent execution (aka race condition), by using a check and set MainActor pattern.
        let isAlreadyLoading = await MainActor.run {
            var appState: AppStateProvider = InjectedValues[\.sharedAppState]
            guard not(appState.isReloadingEPG) else { return true }
            appState.isReloadingEPG = true
            appState.epgLoadStatus = "Checking the guide service…"
            return false
        }
        
        guard not(isAlreadyLoading) else {
            logWarning("IPTV EPG import already in progress, skipping concurrent execution")
            return FetchSummary()
        }
        
        let from = ProgramRequestWindow.guideStart()
        let to = from.addingTimeInterval(Self.fetchSpan)
        let guideIds = iptvGuideIds()
        
        let summary = await IPTVEPGController().importPrograms(guideIds: guideIds, from: from, to: to) { programs in
            try await self.save(programs)
        } progress: { finished, total in
            await Self.publish(status: "Fetching programs… \(finished.formatted()) of \(total.formatted()) batches")
        }
        
        let results = [summary.successes[.iptvEPGPrograms], summary.failures[.iptvEPGPrograms]].compactMap { $0 }
        let finalStatus = results.isEmpty ? "No programs found." : results.joined(separator: "\n")
        logDebug("IPTV EPG load: \(finalStatus)")
        
        // The job is all or nothing: it only counts as a success when every batch succeeded.  (The controller reports a failure otherwise.)
        let didSucceed = summary.failures[.iptvEPGPrograms] == nil && summary.successes[.iptvEPGPrograms] != nil
        await Self.publish(status: finalStatus, isFinished: true, didSucceed: didSucceed)
        return summary
    }
    
    /// Updates the shared load status.  When the load is finished, clears `isReloadingEPG`, and records the fetch date if it succeeded.
    @MainActor private static func publish(status: String, isFinished: Bool = false, didSucceed: Bool = false) {
        var appState: AppStateProvider = InjectedValues[\.sharedAppState]
        appState.epgLoadStatus = status
        if isFinished {
            if didSucceed {
                appState.dateLastIPTVProgramFetch = Date()
            }
            appState.isReloadingEPG = false
        }
    }
}
