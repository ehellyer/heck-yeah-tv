//
//  ChannelBundle+ViewModel.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 3/22/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

extension ChannelBundle {
    
    /// Returns the visible channel count in the channel bundle.  Matches what the guide shows for this bundle.
    /// Note: BundleEntries are kept around after their associated channel is deleted as they hold information such as isFavorite.
    /// If the channel returns to the catalog, the existing bundleEntry will be re-associated to that channel.
    /// This happens much more on iPhone and iPad with HDHomeRunDevices where the user will frequently not be on their
    /// home network where the device is unreachable.
    /// Entries whose provider is disabled, offline, or not associated with this bundle are hidden, and hidden channels don't count.
    var bundleChannelCount: Int {
        let visibleProviderIds = self.visibleProviderIds
        return self.channelEntries.filter({ entry in
            guard let channel = entry.channel else { return false }
            return visibleProviderIds.contains(channel.providerId)
        }).count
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
