//
//  ChannelManageable.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/10/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftData

/// The control center for wrangling your SwiftData channel collection.
///
/// Queries, counts, and bundle housekeeping for channels, providers, programs, and viewing history.
/// The filters live next door in `ChannelFilterable`; `SwiftDataProvider` invites them both to the same party.
///
/// Conforming types live on the `@MainActor` because they work through the main `viewContext`,
/// and a `ModelContext` doesn't like being passed around between threads.
@MainActor
protocol ChannelManageable {

    /// Maps the selected bundle's channel IDs to their bundle entry IDs, which drives guide lazy loading.
    ///
    /// Only includes entries whose provider is linked to the bundle, enabled, and online (and only favorites when
    /// `showFavoritesOnly` is on). Empty bundle, empty map. No channels, no surfing.
    var channelBundleMap: ChannelBundleMap { get }

    /// The most recently viewed channel, so it's the one that plays at launch.  Setting it records a new view,
    /// so your history picks up every channel you flip to.
    ///
    /// Setting it directly doesn't log analytics, so app code (boot, reset) can set it without counting as a view.
    /// When the user picks a channel, call `selectChannel(_:screenName:)` instead.
    var selectedChannel: Channel? { get set }

    /// Plays the channel the user picked and logs `channel_viewed` with the screen it was picked from.
    /// Passing `nil` clears the selection and logs nothing.
    func selectChannel(_ channel: Channel?, screenName: ScreenName)
    
    /// A no-nonsense flag: `true` if the catalog has even one IPTV channel.
    var hasIPTVChannelsInStore: Bool { get }
    
    /// Returns the total number of IPTV channels in the catalog. Yes, all of them. Every. Single. One.
    func totalIPChannelCatalogCount() -> Int
    
    /// Counts the IPTV channels hand picked for a bundle. Tuner channels don't count here, they came free with the antenna.
    func channelCountFor(bundleId: ChannelBundleId) -> Int
    
    /// Counts channels for a specific channel provider. Because sometimes you need to know if that dusty HDHomeRun was worth the money.
    func channelCountFor(providerId: ChannelProviderId) -> Int

    /// Returns your channel providers, optionally only those of one type.  IPTV catalogs, and the tuners sitting on your network silently judging your cable cutting choices.
    ///
    /// Ordered by provider name ascending.
    func channelProviders(providerType: ChannelProviderType?) -> [ChannelProvider]
    
    /// Deletes the `ChannelProvider` and all of its `Channel`s. When the provider goes, the channels go with it.
    func delete(channelProvider: ChannelProvider)
    
    /// Toggles the provider's `isEnabled`, which shows or hides its channels in every bundle. Bundle entries and favorites are kept.
    /// For the IPTV provider this is the Use Internet TV switch: the channels stay in the store, just hidden.
    func toggleProviderChannelLineupInclusion(provider: ChannelProvider)
    
    /// Returns the countries that have at least one Internet TV channel, sorted by name. For when you want to pretend you're watching TV in Iceland.
    func countries() -> [Country]
    
    /// Fetches all program categories. Sports, news, reality TV, and that weird subcategory for cooking shows about desserts.
    func programCategories() -> [ProgramCategory]
    
    /// Returns the channels that match the filter. The survivors.
    ///
    /// - Parameters:
    ///   - searchTerm: Case-insensitive title search.  `nil` or empty for any title.
    ///   - countryCode: Required, to keep the result to one country's worth of channels.
    ///   - categoryId: Only channels in this category.  `nil` for every category.
    ///   - providerIds: Only channels from these providers.  `nil` for channels from every provider.
    func channels(searchTerm: String?,
                  countryCode: CountryCodeId,
                  categoryId: CategoryId?,
                  providerIds: [ChannelProviderId]?) -> [Channel]
    
    /// Returns the channels already in a bundle, from the given providers, in guide order.
    ///
    /// Ignores country and category, so every chosen channel shows, wherever it's from.  Hidden providers' channels
    /// are included too: this is for managing the bundle, not for the guide.
    ///
    /// - Parameters:
    ///   - bundleId: The bundle.
    ///   - providerIds: Only channels from these providers.
    ///   - searchTerm: Case-insensitive title search.  `nil` or empty for any title.
    func bundleChannels(bundleId: ChannelBundleId,
                        providerIds: [ChannelProviderId],
                        searchTerm: String?) -> [Channel]
    
    /// Adds channels to a bundle in one save.  Channels already in the bundle are skipped.
    ///
    /// - Returns: How many channels were added.
    @discardableResult
    func addChannels(_ channels: [Channel], to bundle: ChannelBundle) -> Int
    
    /// Removes channels from a bundle in one save.  Channels not in the bundle are ignored.
    ///
    /// Deletes their bundle entries, favorites included.  This is the user removing channels, not a provider being hidden.
    ///
    /// - Returns: How many channels were removed.
    @discardableResult
    func removeChannels(_ channels: [Channel], from bundle: ChannelBundle) -> Int
    
    /// The ids of the channels in a bundle, straight from the store.  (Walking `bundle.bundleEntries` can trip over
    /// ghost channels a background import just deleted.)
    func bundleChannelIds(bundleId: ChannelBundleId) throws -> Set<ChannelId>
    
    /// Grabs all your channel bundles. Think of them as playlists, but for live TV.
    ///
    /// Ordered by channel bundle name ascending.
    func channelBundles() -> [ChannelBundle]
    
    /// Creates a new channel bundle and links every IPTV provider and every enabled tuner to it, so the tuner lineups come pre-installed.
    ///
    /// Returns `nil` if the save fails, which means no bundle for you.
    func addChannelBundle(name: String) -> ChannelBundle?
    
    /// Fetches a specific channel bundle by ID. Returns nil if you're making up IDs again.
    func channelBundle(for bundleId: ChannelBundleId) -> ChannelBundle?
    
    /// Looks up a bundle entry by its ID. The entry that connects a channel to a bundle. Relationship status: it's complicated.
    func bundleEntry(for bundleEntryId: BundleEntryId?) -> BundleEntry?
    
    /// Fetches a bundle entry for a specific channel in a specific bundle. Because one lookup method is never enough.
    func bundleEntry(for channelId: ChannelId?, channelBundleId: ChannelBundleId) -> BundleEntry?
    
    /// Checks if a channel is starred as a favorite. The VIP section of your channel lineup.
    func isFavorite(channelId: ChannelId?, channelBundleId: ChannelBundleId) -> Bool
    
    /// Toggles favorite status. Love it or hate it, there's a button for that.
    func toggleIsFavorite(channelId: ChannelId?, channelBundleId: ChannelBundleId)
    
    /// Removes one channel from a bundle right away (the guide's Remove from Bundle), and logs
    /// `channelRemovedFromBundle`.  Deletes its bundle entry, favorite included.  Recents and playback aren't touched.
    ///
    /// - Returns: `true` when the channel was in the bundle and is now gone.
    @discardableResult
    func removeChannel(channelId: ChannelId?, channelBundleId: ChannelBundleId) -> Bool
    
    /// Schedules a debounced rebuild of `channelBundleMap`. A rapid burst of calls produces one rebuild, not a stampede.
    func invalidateChannelBundleMap()
    
    /// Syncs tuner lineups into the bundles they're linked to (enabled tuners only).  Never removes entries: disabled, unlinked, or offline providers just hide their channels.
    func invalidateTunerLineUp()
    
    /// Fetches a single channel from the database by its ID, or gracefully returns nil.
    ///
    /// This is your "get me that specific channel, and I mean NOW" function. It dives into
    /// SwiftData, retrieves the exact channel you asked for, and returns it... or shrugs and
    /// gives you nil if that channel ID was made up, deleted, or living in a parallel
    /// universe where your database schema is slightly different.
    ///
    /// Perfect for when you know exactly what you want and you're not in the mood for
    /// "suggestions" or "alternatives."
    ///
    /// - Parameter channelId: The unique identifier of the channel you're hunting for.
    ///
    /// - Returns: The `Channel` object you requested, or nil if it's nowhere to be found.
    func channel(for channelId: ChannelId) -> Channel?
    
    /// Retrieves the program schedule for a channel, because you need to know what's on.
    ///
    /// This function fetches all the `ChannelProgram` entries associated with a specific channel,
    /// sorted chronologically so you can see what's on now, what's coming up next, and what you'll
    /// be binge-watching at 3 AM when you should be sleeping.
    ///
    /// If the channel doesn't have any programs yet (maybe it's new, maybe the guide data hasn't
    /// loaded, or maybe it's one of those mysterious channels that just plays static), you'll get
    /// an empty array. Not `nil`, an actual empty array. Because sometimes "nothing on" is still
    /// a valid answer, and Swift wants you to handle it without all those pesky optional unwraps.
    ///
    /// - Parameter channelId: The ID of the channel whose schedule you're stalking.
    ///
    /// - Returns: An array of `ChannelProgram` objects, ordered by start time. Could be empty
    ///            if the channel is fresh out of content or still waiting for its TV Guide moment.
    func channelPrograms(for channelId: ChannelId) -> [ChannelProgram]
    
    /// Purges old channel programs from the database like they're expired leftovers in the fridge.
    ///
    /// This function hunts down and deletes all `ChannelProgram` entries whose end times are
    /// firmly in the past. You know, the shows you missed, the news that's no longer new, and
    /// that infomercial you definitely weren't going to watch anyway.
    ///
    /// Why delete them? Because your database isn't a digital hoarder's paradise, and nobody
    /// needs to know what was on at 3 AM last Tuesday. Plus, keeping ancient program data around
    /// is like saving every TV Guide from the '90s nostalgic maybe, but ultimately just clutter.
    ///
    /// This is your database's Marie Kondo moment: "Does this program spark joy? No? It ended
    /// four hours ago? Then it's time to let it go."
    ///
    /// Doesn't throw. Errors are logged, not shared. Skipped in SwiftUI previews, where the leftovers are just for show.
    ///
    /// - Parameter cutoff: Programs whose end time is before this are deleted.  The guide passes its time ruler's left
    ///   edge (`ProgramRequestWindow.guideStart(now:)`), so programs still shown at the leading edge are kept.
    func deletePastChannelPrograms(endingBefore cutoff: Date)
    
    /// Saves a batch of guide service programs as `ChannelProgram`s (insert or update, keyed on `ChannelProgram.id`).
    ///
    /// Programs are matched to channels by `guideId` (`Channel.guideId`) and stored under `Channel.id`, which is what the guide
    /// looks up.  A guide id that matches several channels gets one row per channel.  Programs with no matching channel are skipped.
    ///
    /// - Parameter programs: One batch from `IPTVEPGController`.
    /// - Returns: The number of `ChannelProgram` rows inserted or updated.
    /// - Throws: If the channel lookup or the save fails.
    @discardableResult
    func importEPGPrograms(_ programs: [EPGProgram]) throws -> Int
    
    /// Adds a channel to the recently viewed list with the current timestamp.
    ///
    /// Leaves a timestamped breadcrumb in your viewing history, then trims the history to 5000 entries.
    /// Don't count on the insert staying unsaved: once the history is over the cap, the cleanup saves the context.
    ///
    /// - Parameter channel: The channel you just started watching (or pretending to watch
    ///                      while scrolling social media).
    func addRecentlyViewedChannel(channel: Channel)
    
    /// Removes one channel from the viewing history (Recents' "Remove from Recents").  Only the history entry is
    /// deleted; the channel, its favorite and its bundle entries are untouched.  The playing channel is the newest
    /// entry, so it is never removed (the call does nothing for it).
    ///
    /// - Parameter channelId: The channel to forget you ever watched.
    func removeRecentlyViewedChannel(channelId: ChannelId)
    
    /// Trims the recently viewed list down to size when it gets too long.
    ///
    /// This function keeps your viewing history from becoming a digital hoarder's paradise.
    /// It deletes the oldest entries when the total count exceeds the specified maximum,
    /// ensuring your database doesn't fill up with ancient viewing history that nobody
    /// (including you) cares about anymore.
    ///
    /// Think of it as the bouncer at an exclusive club: only the most recent `maxCount`
    /// entries get to stay, everyone else gets shown the door.
    ///
    /// - Parameter maxCount: The maximum number of recently viewed entries to keep.
    ///                      Anything older than this threshold gets deleted without mercy.
    ///                      `0` clears the whole history (negative values count as `0`).
    func cleanupOldRecentlyViewedChannels(maxCount: Int)
    
    /// Links a provider to a bundle. Does nothing if they're already linked.
    ///
    /// This only creates the link. For tuners, the lineup is added on the next `invalidateTunerLineUp()`.
    /// IPTV channels can then be picked for the bundle.
    ///
    /// - Parameters:
    ///   - provider: The channel provider.
    ///   - bundle: The bundle that's about to get a whole lot more crowded.
    func addProviderToBundle(provider: ChannelProvider, bundle: ChannelBundle)
    
    /// The 'Add' button on the new tuner prompt: enables the tuner and adds its lineup to every channel bundle.  Welcome aboard.
    ///
    /// - Parameter provider: The newly discovered tuner provider.
    func addNewTunerToBundles(provider: ChannelProvider)
    
    /// Unlinks a provider from one bundle. Other bundles keep the provider.
    ///
    /// The provider's channels are hidden in the bundle.  Their bundle entries (and favorites) are kept, so re-associating restores them.
    ///
    /// - Parameters:
    ///   - provider: The provider getting the boot.
    ///   - bundle: The bundle saying goodbye to all those channels (for now).
    func removeProviderFromBundle(provider: ChannelProvider, bundle: ChannelBundle)
}
