//
//  IPTVImporter.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 9/30/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

/// Imports the iptv-org catalog (countries, categories, channels) into SwiftData, off the main actor.
/// All IPTV channels belong to the one iptv-org `ChannelProvider`.
@ModelActor
actor IPTVImporter {
    
    deinit {
        logDebug("Deallocated")
    }
    
    private var batchCount: Int = 0
    private let batchSize: Int = 500
    
    private func importChannels(feeds: [IPFeed],
                                channels: [IPChannel],
                                streams: [ChannelId : IPStream]) async throws {
        
        //Clean up the streams, remove streams with duplicate identifiers (due to real duplicates in the source)
        var streams = streams.map { $0.value }
        let remove = Array(Dictionary(grouping: streams, by: \.id).filter({ $1.count > 1 }).keys)
        streams.removeAll(where: { remove.contains($0.id) })
        
        try await self.importIPChannels(ipFeeds: feeds,
                                        ipChannels: channels,
                                        ipStreams: streams)
    }
    
    private func importIPChannels(ipFeeds: [IPFeed],
                                  ipChannels: [IPChannel],
                                  ipStreams: [IPStream]) async throws {
        
        guard !ipStreams.isEmpty else {
            logWarning("No IP channels to import.")
            return
        }
        
        logDebug("IP channel import process Starting  (incoming: \(ipStreams.count))... 🇺🇸")
        
        // Dev note: The pre-import boot task normally creates the provider.  This is just the safety net.
        let provider = try ChannelProvider.iptvOrgProvider(in: modelContext)
        
        let existingChannels: [Channel] = {
            do {
                var descriptor = ChannelPredicate(providerIds: [provider.id]).fetchDescriptorDefaultSort()
                descriptor.propertiesToFetch = [\.id]
                return try modelContext.fetch(descriptor)
            } catch {
                logError("Unable to fetch existing `IPTV channels` from SwiftData.")
                return []
            }
        }()
        
        let existingIDs = Set(existingChannels.map(\.id))
        let incomingIDs = Set(ipStreams.map(\.idHint))
        let removeIDs = existingIDs.subtracting(incomingIDs)
        
        // delete
        logDebug("Existing IPTV channels to delete: \(removeIDs.count)")
        for channel in existingChannels where removeIDs.contains(channel.id) {
            modelContext.delete(channel)
        }
        
        //Build import indexes
        let existingCategories: [ProgramCategory] = {
            do {
                return try modelContext.fetch(FetchDescriptor<ProgramCategory>())
            } catch {
                logError("Unable to fetch existing program categories.  Error: \(error)")
                return []
            }
        }()
        let feeds: [ChannelId: (StreamQuality, [LanguageCodeId])] = ipFeeds.reduce(into: [:]) { result, feed in
            result[feed.channelId] = (StreamQuality.convertToStreamQuality(feed.format), feed.languages)
        }
        let ipChannels: [ChannelId: (CountryCodeId, [ProgramCategory]?)] = ipChannels.reduce(into: [:]) { result, channel in
            result[channel.channelId] = (channel.country, existingCategories.filter( { channel.categories?.contains($0.categoryId) == true }))
        }
        
        // insert
        for src in ipStreams {
            
            let iptvChannelId: String? = src.channelId
            
            let feed = (iptvChannelId == nil) ? nil : feeds[iptvChannelId!]
            let format = (src.qualityHint != .unknown) ? src.qualityHint : (feed?.0 ?? .unknown) //Use src hint if not .unknown, else use feed hint, defaulting to .unknown.
            let languages = feed?.1 ?? []
            let country = (iptvChannelId == nil) ? "US" : ipChannels[iptvChannelId!]?.0 ?? "US"
            let categories = (iptvChannelId == nil) ? [] : ipChannels[iptvChannelId!]?.1 ?? []
            
            let newChannel = Channel(
                id: src.idHint,
                guideId: src.guideIdHint,
                sortHint: src.sortHint,
                title: src.titleHint,
                number: src.numberHint,
                country: country,
                categories: categories,
                languages: languages,
                url: src.urlHint,
                logoURL: src.logoURLHint,
                quality: format,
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
        
        provider.lastRefreshed = Date()
        
        if modelContext.hasChanges {
            try modelContext.save()
            await Task.yield()
        }
        
        logDebug("Channel import process completed. Total imported: \(ipStreams.count) 🏁")
    }
    
    private func importCountries(_ countries: [IPCountry]) async throws {
        guard !countries.isEmpty else {
            logWarning("No countries to import, exiting process without changes to local store.")
            return
        }
        
        logDebug("Country import process starting... 🇺🇸")
        
        // insert or update
        for src in countries {
            modelContext.insert(
                Country(name: src.name,
                        code: src.code,
                        languages: src.languages,
                        flag: src.flag)
            )
        }
        
        if modelContext.hasChanges {
            try modelContext.save()
        }
        
        logDebug("Country import process completed. Total imported: \(countries.count) 🏁")
    }
    
    private func importCategories(_ categories: [IPCategory]) async throws {
        guard !categories.isEmpty else {
            logWarning("No categories to import, exiting process without changes to local store.")
            return
        }
        
        // No smut category.
        let categories = categories.filter({ $0.categoryId != "xxx" })
        
        logDebug("Category import process starting... 🇺🇸")
        
        // insert or update
        for src in categories {
            modelContext.insert(
                ProgramCategory(categoryId: src.categoryId,
                             name: src.name,
                             categoryDescription: src.description)
            )
        }
        
        if modelContext.hasChanges {
            try modelContext.save()
        }
        
        logDebug("Categories import process completed. Total imported: \(categories.count) 🏁")
    }
    
    /// Fetches everything from iptv-org and imports it.  Returns early with an empty summary if a load is already running.
    func load() async throws -> FetchSummary {
        
        // Guard against concurrent execution (aka race condition), by using a check and set MainActor pattern.
        let isAlreadyLoading = await MainActor.run {
            if not(InjectedValues[\.sharedAppState].isReloadingIPTV) {
                InjectedValues[\.sharedAppState].isReloadingIPTV = true
                return false
            }
            return true
        }
        
        guard !isAlreadyLoading else {
            logWarning("IPTV import already in progress, skipping concurrent execution")
            return FetchSummary()
        }
        
        
        defer {
            Task { @MainActor in
                var appState: AppStateProvider = InjectedValues[\.sharedAppState]
                appState.isReloadingIPTV = false
            }
        }
        
        var summary = FetchSummary()
        
        let iptvController: IPTVController = IPTVController()
        
        let iptvSummary = await iptvController.fetchAll()
        
        summary.mergeSummary(iptvSummary)
        
        if summary.failures.isEmpty == false {
            logError("\(summary.failures.count) failure(s) in IPTVImporter data fetch: \(summary.failures)")
        }
        
        // These two can be inserted concurrently.  Categories must complete prior to the channels import.
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                let countries = await iptvController.countries
                try await self.importCountries(countries)
            }
            group.addTask {
                let categories = await iptvController.categories
                try await self.importCategories(categories)
            }
            
            try await group.waitForAll()
        }
        
        let feeds = await iptvController.feeds
        let channels = await iptvController.channels
        let streams = await iptvController.indexedStreams
        
        try await self.importChannels(feeds: feeds,
                                      channels: channels,
                                      streams: streams)
        
        await MainActor.run {
            InjectedValues[\.sharedAppState].dateLastIPTVChannelFetch = Date()
        }
        
        return summary
    }
}
