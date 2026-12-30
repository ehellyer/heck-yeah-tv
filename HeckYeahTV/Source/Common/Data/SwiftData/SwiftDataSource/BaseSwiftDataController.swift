//
//  BaseSwiftDataController.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/10/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftData
import Observation

/// The `SwiftDataProvider` that does the real work on the main `viewContext`.  Method docs live on `ChannelManageable`
/// and `ChannelFilterable`.  It also keeps `channelBundleMap` fresh by rebuilding it (debounced) after relevant saves
/// and bundle switches.
@MainActor @Observable
class BaseSwiftDataController: SwiftDataProvider {
    
    //MARK: - BaseSwiftDataController lifecycle
    
    @ObservationIgnored @Injected(\.analytics) private var analytics
    
    deinit {
        rebuildTask?.cancel()
        didSaveObserverTask?.cancel()
        selectedBundleObserverTask?.cancel()
    }
    
    init(viewContext: ModelContext, container: ModelContainer) {
        self.viewContext = viewContext
        self.container = container
        self.bootStrap()
    }
    
    //MARK: - Internal API - ChannelManageable protocol implementation
    
    private var _cachedSelectedChannel: Channel?
    
    /// The currently selected channel that should be played on app launch.
    var selectedChannel: Channel? {
        get {
            access(keyPath: \.selectedChannel)
            do {
                guard _cachedSelectedChannel == nil else { return _cachedSelectedChannel }
                let fetchDescriptor = RecentlyViewedChannelPredicate(fetchLimit: 1).fetchDescriptorDefaultSort()
                let recentlyViewed = try viewContext.fetch(fetchDescriptor).first
                _cachedSelectedChannel = recentlyViewed?.channel
                return recentlyViewed?.channel
            } catch {
                logError("Failed to fetch selectedChannel: \(error)")
            }
            return nil
        }
        set {
            withMutation(keyPath: \.selectedChannel) {
                do {
                    _cachedSelectedChannel = newValue
                    if let channel = newValue {
                        addRecentlyViewedChannel(channel: channel)
                        try viewContext.saveChangesIfNeeded()
                    }
                } catch {
                    logError("Failed to save selectedChannel: \(error)")
                }
            }
        }
    }

    /// Plays the channel the user picked and logs `channel_viewed` with the screen it was picked from.
    /// Passing `nil` clears the selection and logs nothing.
    ///
    /// Turns pause off first, so the picked channel plays.  The players read the pause state when they load a channel,
    /// so it has to be cleared before `selectedChannel` changes.
    func selectChannel(_ channel: Channel?, screenName: ScreenName) {
        var appState: AppStateProvider = InjectedValues[\.sharedAppState]
        if appState.isPlayerPaused {
            appState.isPlayerPaused = false
        }
        selectedChannel = channel
        if let channel {
            analytics.log(.channelViewed(channelId: channel.id, channelName: channel.title, screenName: screenName))
        }
    }
    
    private(set) var channelBundleMap: ChannelBundleMap = ChannelBundleMap(channelBundleId: "", map: [:], channelIds: [])
    
    var hasIPTVChannelsInStore: Bool {
        do {
            let iptvProviderIds = try ChannelProvider.providerIds(of: .iptv, in: viewContext)
            guard not(iptvProviderIds.isEmpty) else { return false }
            let fetchDescriptor = ChannelPredicate(fetchLimit: 1, providerIds: iptvProviderIds).fetchDescriptor()
            let count: Int = try viewContext.fetchCount(fetchDescriptor)
            return count > 0
        } catch {
            logError("Unable to determine total channel count (IPTV channels + HDHomeRun channels. Error: \(error)")
            return false
        }
    }
    
    func totalIPChannelCatalogCount() -> Int {
        do {
            let iptvProviderIds = try ChannelProvider.providerIds(of: .iptv, in: viewContext)
            guard not(iptvProviderIds.isEmpty) else { return 0 }
            let fetchDescriptor = ChannelPredicate(providerIds: iptvProviderIds).fetchDescriptor()
            let count: Int = try viewContext.fetchCount(fetchDescriptor)
            return count
        } catch {
            logError("Unable to determine total channel count (IPTV channels + HDHomeRun channels. Error: \(error)")
            return 0
        }
    }
    
    func channelCountFor(bundleId: ChannelBundleId) -> Int {
        do {
            let iptvProviderIds = try ChannelProvider.providerIds(of: .iptv, in: viewContext)
            let descriptor = BundleEntryPredicate(channelBundleId: bundleId, providerIds: iptvProviderIds).fetchDescriptor()
            let count: Int = try viewContext.fetchCount(descriptor)
            return count
        } catch {
            logError("Unable to determine channel count for bundleId: \(bundleId) Error: \(error)")
            return 0
        }
    }
    
    func channelCountFor(providerId: ChannelProviderId) -> Int {
        do {
            let fetchDescriptor = ChannelPredicate(providerIds: [providerId]).fetchDescriptor()
            let count: Int = try viewContext.fetchCount(fetchDescriptor)
            return count
        } catch {
            logError("Unable to determine total channel count for channel provider \(providerId). Error: \(error)")
            return 0
        }
    }
    
    func channelProviders(providerType: ChannelProviderType? = nil) -> [ChannelProvider] {
        do {
            let fetchDescriptor = ChannelProviderPredicate(providerType: providerType).fetchDescriptorDefaultSort()
            let providers = try viewContext.fetch(fetchDescriptor)
            return providers
        } catch {
            logError("Unable to fetch ChannelProvider(s). Error: \(error)")
            return []
        }
    }
    
    func delete(channelProvider: ChannelProvider) {
        do {
            // One at a time on purpose: a batch delete skips the delete rules, leaving bundle entries pointing at ghost channels.
            // A tuner's lineup is small, so this costs next to nothing.
            let predicate = ChannelPredicate(providerIds:[channelProvider.id]).predicate()
            let channels = try viewContext.fetch(FetchDescriptor<Channel>(predicate: predicate))
            channels.forEach { viewContext.delete($0) }
            viewContext.delete(channelProvider)
            
            try viewContext.saveChangesIfNeeded()
        } catch {
            logError("Unable to delete ChannelProvider. Error: \(error)")
        }
    }
    
    func toggleProviderChannelLineupInclusion(provider: ChannelProvider) {
        do {
            provider.isEnabled.toggle()
            try viewContext.saveChangesIfNeeded()
            switch provider.providerType {
                case .hdHomeRun:
                    if let deviceId = provider.homeRunDevice?.deviceId {
                        analytics.log(.tunerToggled(deviceId: deviceId, isEnabled: provider.isEnabled))
                    }
                case .iptv:
                    analytics.log(.internetTVToggled(isEnabled: provider.isEnabled))
            }
        } catch {
            logError("Unable to toggle ChannelProvider isEnabled property. Error: \(error)")
        }
    }
    
    func countries() -> [Country] {
        do {
            // Only countries with at least one Internet TV channel.  The iptv-org list has every country, many with no channels.
            let iptvProviderIds = try ChannelProvider.providerIds(of: .iptv, in: viewContext)
            guard not(iptvProviderIds.isEmpty) else { return [] }
            var channelDescriptor = ChannelPredicate(providerIds: iptvProviderIds).fetchDescriptor()
            channelDescriptor.propertiesToFetch = [\.country]
            let codes: Set<CountryCodeId> = Set(try viewContext.fetch(channelDescriptor).compactMap(\.country))
            let codeList = Array(codes)

            let sort = [SortDescriptor<Country>(\.name, order: .forward)]
            let fetchDescriptor = FetchDescriptor<Country>(predicate: #Predicate { codeList.contains($0.code) }, sortBy: sort)
            let models = try viewContext.fetch(fetchDescriptor)
            return models
        } catch {
            logError("Unable to fetch countries. Error: \(error)")
            return []
        }
    }
    
    func channel(for channelId: ChannelId) -> Channel? {
        do {
            let fetchDescriptor = ChannelPredicate(fetchLimit: 1, channelId: channelId).fetchDescriptor()
            guard let channel = try viewContext.fetch(fetchDescriptor).first else {
                throw GuideStoreError.noChannelFoundForId(channelId)
            }
            return channel
        } catch {
            logError("Unable to fetch channel for channelId: \(channelId). Error: \(error)")
            return nil
        }
    }
    
    func channels(searchTerm: String?,
                  countryCode: CountryCodeId,
                  category: ProgramCategory?,
                  providerIds: [ChannelProviderId]?) -> [Channel] {
        do {
            let fetchDescriptor = ChannelPredicate(searchTerm: searchTerm,
                                                   countryCode: countryCode,
                                                   providerIds: providerIds).fetchDescriptorDefaultSort()
            let channels = try viewContext.fetch(fetchDescriptor)
            // `#Predicate` can't search the categories array, so the category filter runs here.  (One country's channels, so it's a short list.)
            guard let category else { return channels }
            return channels.filter { $0.categories.contains(category) }
        } catch {
            logError("Unable to fetch channels. searchTerm: \"\(searchTerm ?? "nil")\" countryCode: \"\(countryCode)\" category: \"\(category?.rawValue ?? "nil")\". Error: \(error)")
            return []
        }
    }
    
    func bundleChannels(bundleId: ChannelBundleId,
                        providerIds: [ChannelProviderId],
                        searchTerm: String?) -> [Channel] {
        do {
            // Only the bundle's own entries, so the fetch stays small even when the catalog is huge.
            let fetchDescriptor = BundleEntryPredicate(channelBundleId: bundleId,
                                                       providerIds: providerIds,
                                                       hasChannel: true).fetchDescriptorDefaultSort()
            var channels = try viewContext.fetch(fetchDescriptor).compactMap(\.channel)
            if let searchTerm, not(searchTerm.isEmpty) {
                channels = channels.filter { $0.title.localizedStandardContains(searchTerm) }
            }
            return channels.sorted { $0.sortHint < $1.sortHint }
        } catch {
            logError("Unable to fetch channels in bundle \(bundleId). Error: \(error)")
            return []
        }
    }
    
    @discardableResult
    func addChannels(_ channels: [Channel], to bundle: ChannelBundle) -> Int {
        do {
            let existingChannelIds = try bundleChannelIds(bundleId: bundle.id)
            let newChannels = channels.filter { not(existingChannelIds.contains($0.id)) }
            for channel in newChannels {
                viewContext.insert(BundleEntry(channel: channel, channelBundle: bundle, isFavorite: false))
            }
            // One save for the lot, however many channels came along.
            try viewContext.saveChangesIfNeeded()
            invalidateChannelBundleMap()
            return newChannels.count
        } catch {
            logError("Unable to add \(channels.count) channels to bundle \(bundle.name). Error: \(error)")
            viewContext.rollback()
            return 0
        }
    }
    
    @discardableResult
    func removeChannels(_ channels: [Channel], from bundle: ChannelBundle) -> Int {
        do {
            let channelIds = Set(channels.map(\.id))
            let entriesDescriptor = BundleEntryPredicate(channelBundleId: bundle.id, hasChannel: true).fetchDescriptor()
            let entries = try viewContext.fetch(entriesDescriptor).filter { channelIds.contains($0.channelId) }
            // One at a time on purpose: a batch delete skips the delete rules.
            entries.forEach { viewContext.delete($0) }
            try viewContext.saveChangesIfNeeded()
            invalidateChannelBundleMap()
            return entries.count
        } catch {
            logError("Unable to remove \(channels.count) channels from bundle \(bundle.name). Error: \(error)")
            viewContext.rollback()
            return 0
        }
    }
    
    func bundleChannelIds(bundleId: ChannelBundleId) throws -> Set<ChannelId> {
        // `channelId` lives on the entry itself, so this never touches a Channel.
        let entriesDescriptor = BundleEntryPredicate(channelBundleId: bundleId, hasChannel: true).fetchDescriptor()
        let entries = try viewContext.fetch(entriesDescriptor)
        return Set(entries.map(\.channelId))
    }
    
    func channelBundles() -> [ChannelBundle] {
        do {
            let fetchDescriptor = ChannelBundlePredicate().fetchDescriptorDefaultSort()
            let models = try viewContext.fetch(fetchDescriptor)
            return models
        } catch {
            logError("Unable to fetch channel bundles. Error: \(error)")
            return []
        }
    }
    
    func addChannelBundle(name: String) -> ChannelBundle? {
        do {
            let newBundle = ChannelBundle(id: UUID().uuidString,
                                          name: name,
                                          bundleEntries: [])
            viewContext.insert(newBundle)
            
            // New bundles get the IPTV providers, so their channels can be picked.  (No IPTV channels sneak in on their own.)
            for provider in channelProviders(providerType: .iptv) {
                viewContext.insert(ChannelBundleProvider(bundle: newBundle, provider: provider))
            }
            
            // Every enabled tuner comes along too (offline ones included), lineups and all.
            // Disabled tuners (including the 'Not Now' crowd) stay home.
            for tuner in channelProviders(providerType: .hdHomeRun) where tuner.isEnabled {
                viewContext.insert(ChannelBundleProvider(bundle: newBundle, provider: tuner))
            }
            
            try updateChannelBundleWithIncludedChannels()
            try viewContext.saveChangesIfNeeded()
            return newBundle
        } catch {
            logError("Unable to create new channel bundle: \(name). Error: \(error)")
            return nil
        }
    }
    
    func channelBundle(for bundleId: ChannelBundleId) -> ChannelBundle? {
        do {
            let fetchDescriptor = ChannelBundlePredicate(fetchLimit: 1, bundleId: bundleId).fetchDescriptor()
            guard let model = try viewContext.fetch(fetchDescriptor).first else {
                throw GuideStoreError.noChannelBundleFoundForId(bundleId)
            }
            return model
        } catch {
            logError("Unable to fetch channel bundle for channelBundleId: \(bundleId). Error: \(error)")
            return nil
        }
    }
    
    func bundleEntry(for bundleEntryId: BundleEntryId?) -> BundleEntry? {
        guard let bundleEntryId else { return nil }
        do {
            let fetchDescriptor = BundleEntryPredicate(fetchLimit: 1, bundleEntryIds: [bundleEntryId]).fetchDescriptor()
            let bundleEntry: BundleEntry? = try viewContext.fetch(fetchDescriptor).first
            return bundleEntry
        } catch {
            logError("Unable to fetch BundleEntry for bundleEntryId: \(bundleEntryId). Error: \(error)")
            return nil
        }
    }
    
    func bundleEntry(for channelId: ChannelId?, channelBundleId: ChannelBundleId) -> BundleEntry? {
        guard let channelId else { return nil }
        do {
            let fetchDescriptor = BundleEntryPredicate(fetchLimit: 1, channelId: channelId, channelBundleId: channelBundleId).fetchDescriptor()
            let bundleEntry: BundleEntry? = try viewContext.fetch(fetchDescriptor).first
            return bundleEntry
        } catch {
            logError("Unable to fetch BundleEntry for channelId: \(channelId), channelBundleId: \(channelBundleId). Error: \(error)")
            return nil
        }
    }
    
    func isFavorite(channelId: ChannelId?, channelBundleId: ChannelBundleId) -> Bool {
        guard let channelId else { return false }
        let bundleEntry = bundleEntry(for: channelId, channelBundleId: channelBundleId)
        return bundleEntry?.isFavorite ?? false
    }
    
    func toggleIsFavorite(channelId: ChannelId?, channelBundleId: ChannelBundleId) {
        guard let channelId else { return }
        do {
            let bundleEntry = bundleEntry(for: channelId, channelBundleId: channelBundleId)
            bundleEntry?.isFavorite.toggle()
            try viewContext.saveChangesIfNeeded()
            if let bundleEntry {
                let channelName = bundleEntry.channel?.title ?? ""
                analytics.log(bundleEntry.isFavorite
                              ? .channelFavorited(channelId: channelId, channelName: channelName)
                              : .channelUnfavorited(channelId: channelId, channelName: channelName))
            }
            logDebug("isFavorite toggled on \(bundleEntry?.channel?.title ?? "🚨 <Channel Not Found> 🚨") for channelId \(channelId)")
        } catch {
            logError("Failed to save favorite toggle for channelId: \(channelId), channelBundleId: \(channelBundleId). Error: \(error)")
        }
    }
    
    @discardableResult
    func removeChannel(channelId: ChannelId?, channelBundleId: ChannelBundleId) -> Bool {
        guard let channelId, let bundleEntry = bundleEntry(for: channelId, channelBundleId: channelBundleId) else { return false }
        // Read before the delete, while the entry still has its channel and bundle.
        let channelName = bundleEntry.channel?.title ?? ""
        let bundleName = bundleEntry.channelBundle.name
        do {
            viewContext.delete(bundleEntry)
            try viewContext.saveChangesIfNeeded()
            invalidateChannelBundleMap()
            analytics.log(.channelRemovedFromBundle(channelId: channelId, channelName: channelName, bundleName: bundleName))
            return true
        } catch {
            logError("Unable to remove channelId: \(channelId) from channelBundleId: \(channelBundleId). Error: \(error)")
            viewContext.rollback()
            return false
        }
    }
    
    /// Rebuilds the ChannelBundleMap which drives the guide UI lazy loading.
    func invalidateChannelBundleMap() {
        scheduleChannelBundleMapRebuild()
    }
    
    /// Adds bundle entries to the channel bundles as needed.
    /// A `BundleEntry` gets added when its channel's tuner is enabled and associated with the bundle.
    /// Entries are never removed here.  A disabled, unlinked, or offline provider only hides its channels (see `ChannelBundle.visibleProviderIds`).
    func invalidateTunerLineUp() {
        do {
            try updateChannelBundleWithIncludedChannels()
        } catch {
            logError("Failed to synchronize tuner device channel lineup with all channel bundles.")
        }
    }
    
    func channelPrograms(for channelId: ChannelId) -> [ChannelProgram] {
        do {
            let fetchDescriptor = ChannelProgramPredicate(channelIds: [channelId]).fetchDescriptorDefaultSort()
            let _programs = try viewContext.fetch(fetchDescriptor)
            return _programs
        } catch {
            logError("Failed to fetch channel programs for channelId: \(channelId).  Error \(error)")
            return []
        }
    }
    
    /// The program with `id`, from the main context.  The guide gets `ProgramSlot` snapshots from the background
    /// repository; views that need the real model (the program details carousel) look it up here.
    func channelProgram(id: ChannelProgramId) -> ChannelProgram? {
        do {
            var fetchDescriptor = FetchDescriptor<ChannelProgram>(predicate: #Predicate { $0.id == id })
            fetchDescriptor.fetchLimit = 1
            return try viewContext.fetch(fetchDescriptor).first
        } catch {
            logError("Failed to fetch channel program id: \(id).  Error \(error)")
            return nil
        }
    }
    
    func addRecentlyViewedChannel(channel: Channel) {
        let recentlyViewed = RecentlyViewedChannel(channel: channel, viewedAt: Date())
        viewContext.insert(recentlyViewed)
        // Cleanup old entries if we've exceeded the max count
        cleanupOldRecentlyViewedChannels(maxCount: 5000)
    }
    
    func removeRecentlyViewedChannel(channelId: ChannelId) {
        // The newest entry is the playing channel (it's what plays at launch), so it stays.
        guard channelId != selectedChannel?.id else { return }
        do {
            var fetchDescriptor = FetchDescriptor<RecentlyViewedChannel>(predicate: #Predicate { $0.channelId == channelId })
            fetchDescriptor.fetchLimit = 1
            guard let entry = try viewContext.fetch(fetchDescriptor).first else { return }
            viewContext.delete(entry)
            try viewContext.saveChangesIfNeeded()
        } catch {
            logError("Failed to remove channelId: \(channelId) from the recently viewed history.  Error: \(error)")
        }
    }
    
    // MARK: - Delete / clean up operations
    
    func deletePastChannelPrograms(endingBefore cutoff: Date) {
        guard not(PreviewDetector.isRunningInPreview) else { return }
        do {
            logDebug("Deleting program data for programs that ended before \(cutoff).")
            let oldProgramsPredicate = #Predicate<ChannelProgram> { program in
                program.endTime < cutoff
            }
            try viewContext.delete(model: ChannelProgram.self, where: oldProgramsPredicate)
            try viewContext.saveChangesIfNeeded()
        } catch {
            logError("Failed to delete past channel programs.  Error \(error)")
        }
    }
    
    func cleanupOldRecentlyViewedChannels(maxCount: Int = 5000) {
        // A negative cap means "keep nothing", same as 0.  (Never hand SwiftData a negative fetchOffset.)
        let maxCount = max(0, maxCount)
        do {
            // Count only (no models loaded).  Order doesn't matter for a count, so the unsorted descriptor is used.
            let predicate = RecentlyViewedChannelPredicate()
            let entryCount = try viewContext.fetchCount(predicate.fetchDescriptor())
            
            guard entryCount > maxCount else {
                logDebug("There are \(entryCount) RecentlyViewedChannel entries.  We are not at max count, therefore nothing to delete.")
                return
            }
            
            // Newest first: skip the keepers, fetch only the entries past the cap.
            var fetchDescriptor = predicate.fetchDescriptorDefaultSort()
            fetchDescriptor.fetchOffset = maxCount
            let expiredEntries = try viewContext.fetch(fetchDescriptor)
            expiredEntries.forEach { viewContext.delete($0) }
            
            try viewContext.saveChangesIfNeeded()
            logDebug("Cleaned up \(expiredEntries.count) old RecentlyViewedChannel entries.")
        } catch {
            logError("Failed to cleanup old RecentlyViewedChannel entries. Error: \(error)")
        }
    }
    
    //MARK: - Internal API - ChannelFilterable protocol implementation Properties
    
    /// Only show the good channels. Life's too short for the rest.
    var showFavoritesOnly: Bool {
        get {
            access(keyPath: \.showFavoritesOnly)
            return UserDefaults.showFavoritesOnly
        }
        set {
            if showFavoritesOnly != newValue {
                scheduleChannelBundleMapRebuild()
                analytics.log(.favoritesFilterToggled(isEnabled: newValue))
            }
            withMutation(keyPath: \.showFavoritesOnly) {
                UserDefaults.showFavoritesOnly = newValue
            }
            // The guide filters are mutually exclusive.
            if newValue {
                guideCategory = nil
            }
        }
    }

    /// Only channels with something in this category on now.  Kept in memory only, so each launch starts with every category.
    var guideCategory: ProgramCategory? = nil {
        didSet {
            guard guideCategory != oldValue else { return }
            // The guide filters are mutually exclusive.
            if guideCategory != nil {
                showFavoritesOnly = false
            }
            scheduleChannelBundleMapRebuild()
            analytics.log(.guideCategoryFilterApplied(categoryId: guideCategory?.rawValue ?? "all"))
        }
    }
    
    func addProviderToBundle(provider: ChannelProvider, bundle: ChannelBundle) {
        do {
            // Check if already associated
            guard not(bundle.isAssociated(with: provider)) else {
                logDebug("Provider \(provider.displayName) is already associated with bundle \(bundle.name)")
                return
            }
            
            // Create the association
            let association = ChannelBundleProvider(bundle: bundle, provider: provider)
            viewContext.insert(association)
            
            try viewContext.saveChangesIfNeeded()
            logDebug("Added provider \(provider.displayName) to bundle \(bundle.name)")
        } catch {
            logError("Failed to add provider to bundle. Error: \(error)")
        }
    }
    
    func addNewTunerToBundles(provider: ChannelProvider) {
        do {
            provider.isEnabled = true
            for bundle in channelBundles() where not(bundle.isAssociated(with: provider)) {
                viewContext.insert(ChannelBundleProvider(bundle: bundle, provider: provider))
            }
            try viewContext.saveChangesIfNeeded()
            logDebug("Enabled new tuner \(provider.displayName) and added it to all channel bundles")
        } catch {
            logError("Failed to add new tuner \(provider.displayName) to channel bundles. Error: \(error)")
        }
        invalidateTunerLineUp()
    }
    
    func removeProviderFromBundle(provider: ChannelProvider, bundle: ChannelBundle) {
        do {
            // Remove the association with this bundle only.  The other bundles didn't ask for this.
            for association in provider.bundleAssociations where association.bundle.id == bundle.id {
                viewContext.delete(association)
            }
            
            try viewContext.saveChangesIfNeeded()
            logDebug("Removed provider \(provider.displayName) from bundle \(bundle.name)")
        } catch {
            logError("Failed to remove provider from bundle. Error: \(error)")
        }
    }
    
    /// Rebuilds `channelBundleMap` right now, no debounce.  For when "in a moment" is too late (boot, mostly).
    func rebuildChannelBundleMapImmediately() {
        do {
            try rebuildChannelBundleMap()
        } catch {
            logError("Failed to build initial channel map: \(error)")
        }
    }
    
    //MARK: - Internal API - SwiftDataProvider protocol Implementation
    
    @ObservationIgnored
    var viewContext: ModelContext
    
    @ObservationIgnored
    var container: ModelContainer
    
    //MARK: - Private API Properties
    
    @ObservationIgnored
    private var rebuildTask: Task<Void, Never>?
    
    @ObservationIgnored
    private var didSaveObserverTask: Task<Void, Never>?

    /// While a guide category is set, rebuilds the map when the next program ends, so rows come and go as programs change.
    @ObservationIgnored
    private var categoryRefreshTask: Task<Void, Never>?
    
    @ObservationIgnored
    private var selectedBundleObserverTask: Task<Void, Never>?
    
    //MARK: - Private API - Functions
    
    private func bootStrap() {
        do {
            try rebuildChannelBundleMap()
        } catch {
            logError("Failed to build initial channel map: \(error)")
        }
        observeContextDidSave()
        observeSelectedChannelBundle()
    }
    
    /// Rebuilds the channel map whenever the view context saves, catches bundle channel membership changes
    /// (channels added/removed from a bundle) that wouldn't be caught by filter property changes.
    private func observeContextDidSave() {
        didSaveObserverTask = Task { @MainActor in
            let notifications = NotificationCenter.default.notifications(named: ModelContext.didSave)
            for await notification in notifications {
                guard !Task.isCancelled else { return }
                // -- Filter to the viewContext only. --
                // Background importer contexts also post this notification and we
                // don't want their saves triggering a map rebuild.
                guard (notification.object as? ModelContext) === self.viewContext else { continue }
                
                // Check if the save contains changes that affect the channel bundle map
                if self.shouldRebuildMapForSave(notification: notification) {
                    logDebug("Main Context did save detected with relevant changes - scheduling rebuild.")
                    self.scheduleChannelBundleMapRebuild()
                } else {
                    logDebug("Main Context did save detected but no relevant changes - skipping rebuild.")
                }
            }
        }
    }
    
    /// Determines if a save notification contains changes that require rebuilding the channel bundle map.
    ///
    /// Only changes to these models affect the guide UI and require a rebuild:
    /// - `Channel`: new channels, deletions, property changes
    /// - `ChannelBundle`: bundle creation, deletion, modification
    /// - `BundleEntry`: channels added/removed, favorite toggles
    /// - `ChannelBundleProvider`: provider-to-bundle associations
    /// - `ChannelProvider`: enabled/disabled and offline state changes
    ///
    /// Changes to these models are ignored:
    /// - `RecentlyViewedChannel`: view history and current playback tracking
    /// - `ChannelProgram`: guide data, doesn't affect channel list
    ///
    /// - Parameter notification: The `ModelContext.didSave` notification
    /// - Returns: `true` if the map should be rebuilt, `false` otherwise
    private func shouldRebuildMapForSave(notification: Notification) -> Bool {
        // Get the changed objects - SwiftData provides these as arrays of identifiers
        let dataChanges = notification.dataChanges
        
        // Combine all changes
        let allChangedIDs = dataChanges.inserted.union(dataChanges.updated).union(dataChanges.deleted)
        
        // Check if any of the changed objects are types that affect the channel bundle map
        for identifier in allChangedIDs {
            let entityName = identifier.entityName
            
            // Types that require a rebuild
            if entityName == String(describing: Channel.self) ||
               entityName == String(describing: ChannelBundle.self) ||
               entityName == String(describing: BundleEntry.self) ||
               entityName == String(describing: ChannelBundleProvider.self) ||
               entityName == String(describing: ChannelProvider.self) {
                return true
            }
        }
        
        // No relevant changes found
        return false
    }
    
    /// Rebuilds the channel map whenever the active channel bundle selection changes.  A new bundle starts unfiltered:
    /// Favorites Only off and every category.
    private func observeSelectedChannelBundle() {
        selectedBundleObserverTask = Task { @MainActor in
            let appState: AppStateProvider = InjectedValues[\.sharedAppState]
            var lastBundleId = appState.selectedChannelBundleId
            while !Task.isCancelled {
                await withCheckedContinuation { continuation in
                    withObservationTracking {
                        _ = appState.selectedChannelBundleId
                    } onChange: {
                        continuation.resume()
                    }
                }
                guard !Task.isCancelled else { return }
                let newBundleId = appState.selectedChannelBundleId
                if newBundleId != lastBundleId {
                    lastBundleId = newBundleId
                    self.showFavoritesOnly = false
                    self.guideCategory = nil
                    try? self.updateChannelBundleWithIncludedChannels()
                    self.scheduleChannelBundleMapRebuild()
                }
            }
        }
    }
    
    /// Schedules a channel map rebuild with debouncing to prevent excessive rebuilds.
    ///
    /// This method cancels any pending rebuild and schedules a new one after a 300ms delay.
    private func scheduleChannelBundleMapRebuild() {
        // Cancel any existing rebuild task
        rebuildTask?.cancel()
        
        // Schedule a new rebuild after debounce delay
        rebuildTask = Task { @MainActor in
            // Wait for debounce period
            try? await Task.sleep(nanoseconds: codeDebounceNanoseconds)
            guard !Task.isCancelled else { return }
            do {
                try rebuildChannelBundleMap()
            } catch {
                logError("Failed to rebuild channel map: \(error)")
            }
        }
    }
    
    private func channelsFor(providerIds: [ChannelProviderId]) throws -> [Channel] {
        guard not(providerIds.isEmpty) else { return [] }
        let fetchDescriptor = ChannelPredicate(providerIds: providerIds).fetchDescriptorDefaultSort()
        do {
            let channels = try viewContext.fetch(fetchDescriptor)
            return channels
        } catch {
            logError("Error fetching channels for providerId(s) \(providerIds).  Error: \(error)")
            throw error
        }
    }
    
    private func providerChannelBundles() -> [ChannelBundleProvider] {
        do {
            let bundleProviderDescriptor = FetchDescriptor<ChannelBundleProvider>()
            let bundleProviders = try viewContext.fetch(bundleProviderDescriptor)
            return bundleProviders
        } catch {
            logError("Unable to fetch channel bundle providers. [ChannelBundleProvider].  Error: \(error)")
        }
        return []
    }
    
    /// Synchronize the `BundleEntry`(s) in the `ChannelBundle`(s) with the lineups of the enabled tuner providers associated to each bundle.
    ///
    /// Only providers that sync their full lineup (HDHomeRun tuners) add bundle entries here.  IPTV channels are hand picked per bundle.
    ///
    /// Entries are only ever added (upserted, `isFavorite` preserved), never removed.  Enabled state and bundle links are the user's calls:
    /// a disabled, unlinked, or offline provider only hides its channels (see `ChannelBundle.visibleProviderIds` and `rebuildChannelBundleMap`),
    /// so undoing the change brings the entries (and favorites) right back.
    private func updateChannelBundleWithIncludedChannels() throws {
        logDebug("Starting sync task for provider(s) channel lineup... 🇺🇸")
        
        // Fetch all channel bundles
        let allBundles = channelBundles()
        
        // Process each bundle individually
        for bundle in allBundles {
            // Get enabled full lineup providers associated with this bundle
            let enabledFullLineupProviderIds = bundle.providerAssociations
                .map { $0.provider }
                .filter { $0.isEnabled && $0.providerType.syncsFullLineup }
                .map { $0.id }
            
            // Get channels for the enabled providers associated with this bundle, and add them
            let channelsToAdd = try channelsFor(providerIds: enabledFullLineupProviderIds)
            try addBundleEntries(for: channelsToAdd, to: bundle)
        }
        
        try viewContext.saveChangesIfNeeded()
        
        logDebug("Completed sync task for provider(s) channel lineup... 🏁")
    }
    
    private func addBundleEntries(for channels: [Channel], to bundle: ChannelBundle) throws {
        guard !channels.isEmpty else { return }
        
        // Upsert BundleEntry
        for channel in channels {
            let existingBundleEntry = bundleEntry(for: channel.id, channelBundleId: bundle.id)
            
            let bundleEntry = BundleEntry(channel: channel,
                                          channelBundle: bundle,
                                          isFavorite: existingBundleEntry?.isFavorite ?? false)
            viewContext.insert(bundleEntry)
        }
    }
    
    private func rebuildChannelBundleMap() throws {
        
        let context = self.viewContext
        
        if context.hasChanges {
            logWarning("Unsaved changes prior to building channel map, saving...")
            try context.save()
        }
        
        logDebug("Building Channel Map... 🇺🇸")
        
        let appState: AppStateProvider = InjectedValues[\.sharedAppState]
        let channelBundleId = appState.selectedChannelBundleId
        
        // Channels are shown only when their provider is associated with the bundle, enabled, and online.
        // (Hidden entries are kept, so favorites survive.)
        // Fetched directly (not via channelBundle(for:)) so a not-yet-created bundle on first launch is a quiet nil, not an error in the log.
        let bundleDescriptor = ChannelBundlePredicate(fetchLimit: 1, bundleId: channelBundleId).fetchDescriptor()
        let visibleProviderIds = try context.fetch(bundleDescriptor).first?.visibleProviderIds ?? []
        
        let channelsDescriptor = BundleEntryPredicate(channelBundleId: channelBundleId,
                                                      hasChannel: true,
                                                      showFavoritesOnly: showFavoritesOnly).fetchDescriptorDefaultSort()
        let bundleEntries: [BundleEntry] = (try context.fetch(channelsDescriptor))
        
        // BundleEntries whose provider is visible for this bundle.
        var onlineBundleEntries: [BundleEntry] = bundleEntries.filter({ visibleProviderIds.contains($0.channel!.providerId) })

        categoryRefreshTask?.cancel()
        if let guideCategory {
            onlineBundleEntries = try entries(onlineBundleEntries, matching: guideCategory, in: context)
        }

        let channelIds = onlineBundleEntries.compactMap { $0.channel?.id }
        let map: ChannelMap =  onlineBundleEntries.reduce(into: [:]) { result, bundleEntry in
            // Create a mapping index mapping `Channel` identifier to the `BundleEntry` identifier.
            // Note: Can force unwrap channelId here because of the filtering above.
            result[bundleEntry.channel!.id] = bundleEntry.id
        }
        
        channelBundleMap.update(channelBundleId: channelBundleId,
                                map: map,
                                channelIds: channelIds)
        
        logDebug("Channel map built.  Total Channels: \(channelBundleMap.mapCount) 🏁")
    }

    /// The entries whose channel has `category` on now: in the channel's own categories (a channel's categories mean it
    /// only shows that kind of content), or else in the categories of the program it's airing.
    ///
    /// Also schedules the next rebuild for when the first of those programs ends, or the next half hour, whichever is
    /// sooner (a channel with no program now might start one then).
    private func entries(_ bundleEntries: [BundleEntry], matching category: ProgramCategory, in context: ModelContext) throws -> [BundleEntry] {
        // `#Predicate` can't search the categories arrays, so the matching happens here.
        let byProgramIds = bundleEntries.compactMap(\.channel).filter { not($0.categories.contains(category)) }.map(\.id)

        let now = Date()
        var programEnds: [Date] = []
        var programMatchIds: Set<ChannelId> = []
        if not(byProgramIds.isEmpty) {
            // A one-second range starting now, so a program that starts exactly now counts as on now.
            let instant = DateInterval(start: now, duration: 1)
            let programs = try context.fetch(ChannelProgramPredicate(channelIds: byProgramIds, overlapping: instant).fetchDescriptor())
            programEnds = programs.map(\.endTime)
            programMatchIds = Set(programs.filter { $0.categories.contains(category) }.map(\.channelId))
        }

        scheduleCategoryRefresh(at: ([Self.nextHalfHour(after: now)] + programEnds).min() ?? Self.nextHalfHour(after: now))

        return bundleEntries.filter { entry in
            guard let channel = entry.channel else { return false }
            return channel.categories.contains(category) || programMatchIds.contains(channel.id)
        }
    }

    /// Rebuilds the map at `date` (plus a second, so the program that starts then is on now).
    private func scheduleCategoryRefresh(at date: Date) {
        categoryRefreshTask = Task { @MainActor [weak self] in
            let delay = max(date.timeIntervalSinceNow, 0) + 1
            try? await Task.sleep(for: .seconds(delay))
            guard let self, not(Task.isCancelled) else { return }
            self.scheduleChannelBundleMapRebuild()
        }
    }

    /// The next :00 or :30 after `date`, when most programs change.
    private static func nextHalfHour(after date: Date) -> Date {
        let calendar = Calendar.current
        let minute = calendar.component(.minute, from: date)
        let startOfHour = calendar.dateInterval(of: .hour, for: date)?.start ?? date
        return startOfHour.addingTimeInterval(minute < 30 ? 30 * 60 : 60 * 60)
    }
}
