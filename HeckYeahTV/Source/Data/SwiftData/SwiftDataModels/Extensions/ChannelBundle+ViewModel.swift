//
//  ChannelBundle+ViewModel.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 3/22/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftData

extension ChannelBundle {
    
    /// Returns the visible channel count in the channel bundle.  Matches what the guide shows for this bundle.
    /// Note: BundleEntries are kept around after their associated channel is deleted as they hold information such as isFavorite.
    /// If the channel returns to the catalog, the existing bundleEntry will be re-associated to that channel.
    /// This happens much more on iPhone and iPad with HDHomeRunDevices where the user will frequently not be on their
    /// home network where the device is unreachable.
    /// Entries whose provider is disabled, offline, or not associated with this bundle are hidden, and hidden channels don't count.
    ///
    /// Dev note: Counted by the store, not by walking `bundleEntries`.  After a background import deletes channels, loaded entries can
    /// still point at ghost channels, and touching one is fatal.  The store always knows who's actually still around.
    var bundleChannelCount: Int {
        guard let modelContext else { return 0 }
        // Not used for the count, just read so views still refresh when entries are added or removed.
        _ = self.bundleEntries.count
        let descriptor = BundleEntryPredicate(channelBundleId: id, providerIds: Array(visibleProviderIds)).fetchDescriptor()
        return (try? modelContext.fetchCount(descriptor)) ?? 0
    }
    
    /// The visible channel count from one kind of provider, for example "98 Internet · 44 Antenna" in Settings.
    /// Counted like `bundleChannelCount`, so the two add up.
    func visibleChannelCount(providerType: ChannelProviderType) -> Int {
        guard let modelContext else { return 0 }
        // Not used for the count, just read so views still refresh when entries are added or removed.
        _ = self.bundleEntries.count
        let visibleProviderIds = self.visibleProviderIds
        let providerIds = self.providerAssociations
            .map { $0.provider }
            .filter { $0.providerType == providerType && visibleProviderIds.contains($0.id) }
            .map { $0.id }
        guard not(providerIds.isEmpty) else { return 0 }
        let descriptor = BundleEntryPredicate(channelBundleId: id, providerIds: providerIds).fetchDescriptor()
        return (try? modelContext.fetchCount(descriptor)) ?? 0
    }
    
    /// The providers whose channels are shown for this bundle: associated with the bundle, enabled, and online.
    ///
    /// Disabling, unlinking, or going offline only hides a provider's channels.  Entries (and favorites) stick around,
    /// so undoing any of those brings them right back.  These are the user's calls, and we don't make them for them.
    var visibleProviderIds: Set<ChannelProviderId> {
        let providerIds = self.providerAssociations
            .map { $0.provider }
            .filter { $0.isEnabled && !$0.isOffline }
            .map { $0.id }
        return Set(providerIds)
    }
    
    /// Checks if a `ChannelProvider` is associated with this `ChannelBundle`. Like checking your party guest list.
    ///
    /// This function peeks into the `ChannelBundleProvider` join table to see if the provider
    /// is already linked to the bundle. Returns true if they're BFFs, false if they've never met.
    ///
    /// - Parameters:
    ///   - provider: The channel provider you're curious about.
    ///
    /// - Returns: True if the provider is associated with the bundle, false otherwise.
    func isAssociated(with provider: ChannelProvider) -> Bool {
        return self.providerAssociations.contains(where: { $0.provider.id == provider.id })
    }
    
    /// True when this bundle is actually showing tuner channels: a linked tuner that's enabled and online.
    /// (A disabled or MIA tuner is linked in name only, so it doesn't count.)
    var hasVisibleTunerChannels: Bool {
        let visibleProviderIds = self.visibleProviderIds
        return self.providerAssociations.contains(where: { association in
            association.provider.providerType == .hdHomeRun && visibleProviderIds.contains(association.provider.id)
        })
    }
}
