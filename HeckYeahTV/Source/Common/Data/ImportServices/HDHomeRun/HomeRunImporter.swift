//
//  HomeRunImporter.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 9/30/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

/// Imports HDHomeRun tuners, their channel lineups and their guides into SwiftData, off the main actor.
/// Each tuner gets its own `ChannelProvider`, and channels point at it via `Channel.providerId`.
@ModelActor
actor HomeRunImporter {
    
    deinit {
        logDebug("Deallocated")
    }
    
    private var batchCount: Int = 0
    private let batchSize: Int = 500
    
    /// Tuner providers this load created (first discovery), in the order we found them.  Next in line for the new tuner prompt.
    private var newlyCreatedProviderIds: [ChannelProviderId] = []

    private func fetchChannel(id: ChannelId) async throws -> Channel? {
        let chDescriptor = ChannelPredicate(fetchLimit: 1, channelId: id).fetchDescriptor()
        let model = try modelContext.fetch(chDescriptor).first
        return model
    }
    
    private func importHDHRChannels(_ tunerChannels: [HDHomeRunChannel]) async throws {
                      
        guard !tunerChannels.isEmpty else {
            logWarning("No HDHomeRun channels to import.")
            return
        }
        
        let deviceIds = Array(Set(tunerChannels.map { $0.deviceId }))
        
        // Map each device to its provider.  (`importTunerDevices` already ran, so everyone has one.)
        let providers: [HDHomeRunDeviceId: ChannelProvider] = try modelContext
            .fetch(HomeRunDevicePredicate(deviceIds: deviceIds).fetchDescriptor())
            .reduce(into: [:]) { result, device in
                result[device.deviceId] = device.provider
            }
        let providerIds = providers.values.map(\.id)
        
        let existingChannels: [Channel] = {
            guard not(providerIds.isEmpty) else { return [] }
            do {
                var descriptor = ChannelPredicate(providerIds: providerIds).fetchDescriptorDefaultSort()
                descriptor.propertiesToFetch = [\.id, \.logoURL]
                return try modelContext.fetch(descriptor)
            } catch {
                logError("Unable to fetch existing `HDHomeRun Channels` from SwiftData.")
                return []
            }
        }()
        
        // Create a map of existing channel IDs to their logo URLs for preservation
        let existingLogoURLs: [ChannelId: URL?] = existingChannels.reduce(into: [:]) { result, channel in
            result[channel.id] = channel.logoURL
        }
        
        let incomingIDs = Set(tunerChannels.map(\.idHint))
        
        // delete
        logDebug("HomeRun channel delete process starting:  (existing: \(existingChannels.count)")
        var deleteCount: Int = 0
        for channel in existingChannels where !incomingIDs.contains(channel.id) {
            modelContext.delete(channel)
            deleteCount += 1
        }
        logDebug("HomeRun channel delete process completed:  Total deleted: \(deleteCount)")
        
        // insert
        logDebug("HomeRun channel insert process starting:  (incoming: \(tunerChannels.count))... 🇺🇸")
        for src in tunerChannels {
            
            guard let provider = providers[src.deviceId] else {
                logWarning("No ChannelProvider found for HDHomeRun device \(src.deviceId).  Skipping channel \(src.titleHint).")
                continue
            }
            
            // Preserve existing logoURL if the new one is nil
            let logoURL: URL? = src.logoURLHint ?? existingLogoURLs[src.idHint] ?? nil
            
            let newChannel = Channel(
                id: src.idHint,
                guideId: src.guideIdHint,
                sortHint: src.sortHint,
                title: src.titleHint,
                number: src.numberHint,
                country: "ANY",
                categories: [],
                languages: [],
                url: src.urlHint,
                logoURL: logoURL,
                quality: src.qualityHint,
                hasDRM: src.hasDRMHint,
                providerId: provider.id
            )
            modelContext.insert(newChannel)
            
            batchCount += 1
            
            if batchCount % batchSize == 0 {
                try modelContext.save()
                await Task.yield()
            }
        }

        if modelContext.hasChanges {
            try modelContext.save()
            await Task.yield()
        }
        
        let refreshDate = Date()
        providers.values.forEach { $0.lastRefreshed = refreshDate }
        
        if modelContext.hasChanges {
            try modelContext.save()
        }
        
        logDebug("HomeRun channel insert process completed:  Total inserted: \(tunerChannels.count)... 🏁")
    }
    
    private func importTunerDevices(_ homeRunDiscovery: HomeRunDiscoveryResult) async throws {
        if homeRunDiscovery.discoveredDevices.isEmpty {
            logWarning("No devices to import. Updating local store to mark devices offline.  Channels associated with offline devices will be removed from the channel catalog.")
        }
        
        logDebug("HomeRun Device import process starting... 🇺🇸")
        
        let existingDevices: [HomeRunDevice] = {
            do {
                // If we have a target device then only return that from existing devices call.  This is so the set offline logic below works correctly when targeting a device.
                if let deviceId = homeRunDiscovery.targetedDevice?.deviceId {
                    return try modelContext.fetch(HomeRunDevicePredicate(deviceIds: [deviceId]).fetchDescriptor())
                } else {
                    return try modelContext.fetch(HomeRunDevicePredicate().fetchDescriptor())
                }
            } catch {
                logError("Unable to fetch existing `HomeRunDevice`. \(error)")
                return []
            }
        }()

        
        let discoveredDeviceIds = Set(homeRunDiscovery.devices.map(\.deviceId))
        let offlineDevices = existingDevices.filter({ not(discoveredDeviceIds.contains($0.deviceId)) })

        // Mark devices as offline if they exist in the database but were not discovered on the network.
        for device in offlineDevices {
            device.provider?.isOffline = true
        }
        
        // Insert/update discovered devices.  Known devices are matched on DeviceId and updated in place, so they keep their ChannelProvider (and its id).  No identity crises.
        for src in homeRunDiscovery.devices {
            let existingDevice = try modelContext.fetch(HomeRunDevicePredicate(deviceIds: [src.deviceId]).fetchDescriptor()).first
            if let device = existingDevice, let provider = device.provider {
                provider.name = src.friendlyName
                provider.sourceURL = src.baseURL
                provider.isOffline = false  // <-- Welcome back!  Flips isOffline back to false.
                // Dev note: isEnabled is the user's call (like BundleEntry.isFavorite).  Discovery doesn't get a vote.
                device.modelNumber = src.modelNumber
                device.firmwareName = src.firmwareName
                device.firmwareVersion = src.firmwareVersion
                device.deviceAuth = src.deviceAuth
                device.lineupURL = src.lineupURL
                device.tunerCount = src.tunerCount
            } else {
                let provider = ChannelProvider(id: try ChannelProvider.nextProviderId(in: modelContext),
                                               providerType: .hdHomeRun,
                                               name: src.friendlyName,
                                               sourceURL: src.baseURL,
                                               isEnabled: false,   // <-- Benched until the user taps Add on the new tuner prompt.
                                               isOffline: false)
                modelContext.insert(provider)
                newlyCreatedProviderIds.append(provider.id)
                modelContext.insert(
                    HomeRunDevice(deviceId: src.deviceId,
                                  modelNumber: src.modelNumber,
                                  firmwareName: src.firmwareName,
                                  firmwareVersion: src.firmwareVersion,
                                  deviceAuth: src.deviceAuth,
                                  lineupURL: src.lineupURL,
                                  tunerCount: src.tunerCount,
                                  provider: provider)
                )
                // Save now so the next new device gets the next provider id, not a copy of this one.
                try modelContext.save()

                // Only brand-new tuners count as discovered.  Known tuners show up on every scan, and that's not news.
                let channelCount = homeRunDiscovery.channels.filter { $0.deviceId == src.deviceId }.count
                let deviceId = src.deviceId
                let deviceName = src.friendlyName
                await MainActor.run {
                    InjectedValues[\.analytics].log(.tunerDiscovered(deviceId: deviceId, deviceName: deviceName, channelCount: channelCount))
                }
            }
        }
        
        if modelContext.hasChanges {
            try modelContext.save()
            await Task.yield()
        }
        
        logDebug("HomeRun Device import process completed. Total imported: \(homeRunDiscovery.devices.count) 🏁")
    }
    
    /// Hands this load's new tuners to the app, which asks the user about each one.  Politely.  (See `AppStateProvider.newTunerPromptProviderIds`)
    private func queueNewTunerPrompts() async {
        let providerIds = newlyCreatedProviderIds
        newlyCreatedProviderIds = []
        guard not(providerIds.isEmpty) else { return }
        await MainActor.run {
            var appState: AppStateProvider = InjectedValues[\.sharedAppState]
            let queued = appState.newTunerPromptProviderIds
            appState.newTunerPromptProviderIds = queued + providerIds.filter { not(queued.contains($0)) }
        }
        logDebug("Queued \(providerIds.count) newly discovered tuner(s) for the add-to-bundles prompt: \(providerIds)")
    }
    
    /// Dev note: Cleanup of the channel guides is done by time only.  A separate function will clean up any channel programs with an EndTime older than now.
    /// The cleanup function is called once on cold app launch and once every time the guide is launched.
    private func importChannelGuides( _ channelGuides: [HDHomeRunChannelGuide], guideToChannelMap: [GuideNumber: ChannelId]) async throws {
        guard not(channelGuides.isEmpty) else {
            logWarning("No channel guides to import, exiting process without changes to local store.")
            return
        }
        
        logDebug("HomeRun Channel guide import process starting... 🇺🇸")
        
        // `Filter` values with no `ProgramCategory`, logged once at the end so the mapping can grow.
        var unmappedFilterValues: Set<String> = []
        
        // insert
        for guide in channelGuides {
            if let channelId = guideToChannelMap[guide.guideNumber] {
                for program in guide.programs {
                    unmappedFilterValues.formUnion(ProgramCategoryMapper.unmappedHDHomeRun(program.filter))
                    let id: ChannelProgramId = String.stableHashHex(channelId, program.startTime.ISO8601Format())
                    modelContext.insert(
                        ChannelProgram(id: id,
                                       channelId: channelId,
                                       startTime: program.startTime,
                                       endTime: program.endTime,
                                       isNew: program.isNew,
                                       title: program.title,
                                       episodeNumber: program.episodeNumber,
                                       episodeTitle: program.episodeTitle,
                                       synopsis: program.synopsis,
                                       originalAirDate: program.originalAirdate,
                                       programImageURL: program.imageURL,
                                       recordingRule: program.recordingRule,
                                       categories: ProgramCategoryMapper.fromHDHomeRun(program.filter))
                    )
                    
                    batchCount += 1
                    
                    if batchCount % batchSize == 0 {
                        try modelContext.save()
                        await Task.yield()
                    }
                }
            }
        }
        
        if modelContext.hasChanges {
            try modelContext.save()
            await Task.yield()
        }
        
        if not(unmappedFilterValues.isEmpty) {
            logDebug("HDHomeRun Filter values with no program category: \(unmappedFilterValues.sorted())")
        }
        
        logDebug("HomeRun Channel guide import process completed. Total guides imported for \(channelGuides.count) channels. 🏁")
    }
    
    /// Updates the last guide fetch timestamp to the current date/time.
    /// Call this after successfully fetching and importing guide data.
    private func updateHomeRunChannelProgramFetchDate() async {
        await MainActor.run {
            let updatedDate = Date()
            var actorAppState: AppStateProvider = InjectedValues[\.sharedAppState]
            actorAppState.dateLastHomeRunChannelProgramFetch = updatedDate
            logDebug("Updated appState.dateLastHomeRunChannelProgramFetch to: \(updatedDate)")
        }
    }
    
    //MARK: - Internal API
    
    /// When a guide fetch was last attempted this session.  (In memory only, so a fresh launch can always fetch.)
    @MainActor private static var lastGuideFetchAttemptDate: Date?
    
    /// Minimum gap between attempts when a tuner has no guide at all.  If the guide service keeps coming back empty, we don't re-probe on every return to the foreground.
    private static let noGuideRetryInterval: TimeInterval = 15 * 60
    
    /// True when the tuner guide needs a top-up: some tuner with channels in the catalog has less than `hoursAhead` of future programs (or none),
    /// or no tuner has channels yet (first launch, or a new tuner on the way).
    ///
    /// Based on what's actually stored, not on when we last fetched.  Offline tuners are skipped, since their channels are out of the catalog
    /// and there's nobody to fetch a guide from.
    ///
    /// A guide that's running low refreshes right away (a good fetch tops it up for 24 hours).  No guide at all waits at least 15 minutes
    /// between attempts, because "still nothing" can repeat forever.
    func needsGuideRefresh(hoursAhead: Double = 6) async -> Bool {
        do {
            let tuners = try modelContext.fetch(ChannelProviderPredicate(providerType: .hdHomeRun).fetchDescriptor())
            let threshold = Date().addingTimeInterval(hoursAhead * 3600)
            var hasTunerChannels = false
            var hasTunerWithNoGuide = false
            
            for tuner in tuners {
                var channelDescriptor = ChannelPredicate(providerIds: [tuner.id]).fetchDescriptor()
                channelDescriptor.propertiesToFetch = [\.id]
                let channelIds = try modelContext.fetch(channelDescriptor).map(\.id)
                guard not(channelIds.isEmpty) else { continue }
                hasTunerChannels = true
                
                var programDescriptor = FetchDescriptor<ChannelProgram>(predicate: #Predicate { program in
                    channelIds.contains(program.channelId)
                }, sortBy: [SortDescriptor(\.endTime, order: .reverse)])
                programDescriptor.fetchLimit = 1
                
                guard let latestEndTime = try modelContext.fetch(programDescriptor).first?.endTime else {
                    hasTunerWithNoGuide = true   // Decided below, after the retry gap.
                    continue
                }
                if latestEndTime < threshold {
                    logDebug("Tuner \(tuner.displayName) has guide data until \(latestEndTime).  Time for a guide refresh.")
                    return true
                }
            }
            
            // No guide at all (or no tuner channels yet): only retry once the gap has passed.
            guard hasTunerWithNoGuide || not(hasTunerChannels) else { return false }
            let lastAttempt = await MainActor.run { Self.lastGuideFetchAttemptDate }
            if let lastAttempt, Date().timeIntervalSince(lastAttempt) < Self.noGuideRetryInterval {
                logDebug("No tuner guide yet, but we tried \(Int(Date().timeIntervalSince(lastAttempt) / 60)) min ago.  Waiting out the 15 min gap.")
                return false
            }
            return true
        } catch {
            logError("Unable to check tuner guide coverage, refreshing to be safe.  Error: \(error)")
            return true
        }
    }
    
    /// Removes channels whose tuner is offline or gone.
    // A tuner device might go offline, be removed, or the application host device itself might be on a network that can no longer reach the tuner device.
    // This removes tuner channels from the catalog while their provider is offline, or once they've lost their provider altogether.  (Bundle entries stay put, so favorites survive the trip.)
    func deleteOrphanedTunerChannels() async {
        do {
            logDebug("Starting cleanup of orphaned tuner channels...")
            
            // Step 1: Round up all known providers, and the tuners that are currently MIA.
            let allProviderIds = try modelContext.fetch(ChannelProviderPredicate().fetchDescriptor()).map(\.id)
            let offlineTunerProviderIds = try modelContext.fetch(ChannelProviderPredicate(providerType: .hdHomeRun, isOffline: true).fetchDescriptor()).map(\.id)
            
            logDebug("Found \(allProviderIds.count) providers, \(offlineTunerProviderIds.count) offline tuner provider(s): \(offlineTunerProviderIds)")
            
            // Step 2: Delete channels of MIA tuners, and channels whose provider no longer exists.
            let deleteChannelPredicate = #Predicate<Channel> { channel in
                offlineTunerProviderIds.contains(channel.providerId) || !allProviderIds.contains(channel.providerId)
            }
            
            // One at a time on purpose: a batch delete skips the delete rules and never tells the main context, which leaves bundle entries
            // pointing at ghost channels.  Tuner lineups are small, so the slow lane is still fast.
            let orphanedChannels = try modelContext.fetch(FetchDescriptor<Channel>(predicate: deleteChannelPredicate))
            guard not(orphanedChannels.isEmpty) else {
                logDebug("No orphaned channels found. ✅")
                return
            }

            orphanedChannels.forEach { modelContext.delete($0) }

            if modelContext.hasChanges {
                try modelContext.save()
            }

            logDebug("Successfully deleted \(orphanedChannels.count) orphaned channels. 🤘🏻 🏁")
        } catch {
            logError("Failed to delete orphaned tuner channels. Error: \(error)")
        }
    }
    
    /// Discovers tuners, then imports devices, channels and (optionally) guides.  Returns early with an empty summary if a load is already running.
    /// - Parameters:
    ///   - targetDevice: Just this tuner, or `nil` for everybody on the network.
    ///   - shouldFetchGuideData: Also fetch program guides.
    func load(targetDevice: HDHomeRunDiscovery?, shouldFetchGuideData: Bool) async throws -> FetchSummary {
        
        // Guard against concurrent execution (aka race condition), by using a check and set MainActor pattern.
        let isAlreadyLoading = await MainActor.run {
            if not(InjectedValues[\.sharedAppState].isReloadingHomeRun) {
                InjectedValues[\.sharedAppState].isReloadingHomeRun = true
                return false
            }
            return true
        }
        
        guard !isAlreadyLoading else {
            logWarning("HomeRun import already in progress, skipping concurrent execution")
            return FetchSummary()
        }
        
        defer {
            Task { @MainActor in
                var appState: AppStateProvider = InjectedValues[\.sharedAppState]
                appState.isReloadingHomeRun = false
            }
        }

        var summary = FetchSummary()
        
        if shouldFetchGuideData {
            await MainActor.run { Self.lastGuideFetchAttemptDate = Date() }
        }
        
        let homeRunController: HomeRunController = HomeRunController()
        let homeRunDiscovery = await homeRunController.fetchAll(targetDevice: targetDevice, includeGuideData: shouldFetchGuideData)
        summary.mergeSummary(homeRunDiscovery.summary)
        
        if not(summary.failures.isEmpty) {
            logError("\(summary.failures.count) failure(s) in HDHomeRun tuner fetch: \(summary.failures)")
        }
        
        try await self.importTunerDevices(homeRunDiscovery)
        try await self.importHDHRChannels(homeRunDiscovery.channels)
        
        // First-time tuners were saved disabled.  Queue them up for the one-time new tuner prompt.
        // Nothing gets linked to bundles here.  Only the user's Add (or creating a bundle) links a tuner.
        await self.queueNewTunerPrompts()

        if homeRunDiscovery.channelGuides.isEmpty == false {
            do {
                // Match programs per tuner.  Two tuners on the same antenna share guide numbers ("7.1"), but each has its own channels,
                // and a single guideNumber -> channel map would hand all the programs to whichever tuner was listed last.
                for (deviceId, guides) in homeRunDiscovery.channelGuides {
                    let channelGuideIndex: [GuideNumber : ChannelId] = homeRunDiscovery.channels
                        .filter { $0.deviceId == deviceId }
                        .reduce(into: [:]) { accumulator, channel in
                            accumulator[channel.guideNumber] = channel.id
                        }
                    try await self.importChannelGuides(guides, guideToChannelMap: channelGuideIndex)
                }
                await self.updateHomeRunChannelProgramFetchDate()
            } catch {
                logError("Failed to import channel guides: \(error)")
                throw error
            }
        }

        return summary
    }
}
