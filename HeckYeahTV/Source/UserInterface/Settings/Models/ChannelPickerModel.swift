//
//  ChannelPickerModel.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/7/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import Observation

/// The state behind Choose Channels: the filters, the channels they match, and which of those are in the bundle.
///
/// Only Internet TV channels are chosen one by one.  Tuners bring their whole lineup (see the bundle's Sources).
@MainActor
@Observable
final class ChannelPickerModel {

    /// Which channels the list shows.
    enum Scope {
        /// Everything that matches the filters.
        case all
        /// Only the channels already in the bundle, wherever they're from.  Ignores Country and Category; Search still applies.
        case inBundle
    }

    /// The bundle being edited.
    let bundle: ChannelBundle

    /// Fresh for every visit; the filters aren't saved.
    let filter: ChannelBundleFilterViewModel

    private(set) var scope: Scope = .all
    /// The channels the list shows for the current filters and scope.
    private(set) var channels: [Channel] = []
    private(set) var countries: [Country] = []
    private(set) var categories: [ProgramCategory] = []

    /// How many Internet TV channels are in the bundle.  Not narrowed by the filters.
    private(set) var inBundleCount = 0

    init(bundle: ChannelBundle, filter: ChannelBundleFilterViewModel = ChannelBundleFilterViewModel()) {
        self.bundle = bundle
        self.filter = filter
    }

    // MARK: - Reading

    func isInBundle(_ channel: Channel) -> Bool {
        bundleChannelIds.contains(channel.id)
    }

    /// The listed channels that Add All would add.
    var addableCount: Int {
        channels.count(where: { not(isInBundle($0)) })
    }

    /// The listed channels that Remove would take out.
    var removableCount: Int {
        channels.count(where: { isInBundle($0) })
    }

    var selectedCountryName: String {
        guard let country = countries.first(where: { $0.code == filter.selectedCountry }) else {
            return filter.selectedCountry
        }
        return "\(country.flag) \(country.name)"
    }

    var selectedCategoryName: String {
        filter.selectedCategory?.displayName ?? "All"
    }

    // MARK: - Loading

    /// Loads the country and category lists, then the channels.
    func load() {
        countries = swiftDataController.countries()
        categories = ProgramCategory.allCases.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        // The device's country isn't listed when it has no channels, so start on the US instead.
        if not(countries.contains(where: { $0.code == filter.selectedCountry })) {
            filter.selectedCountry = "US"
        }
        reload()
    }

    /// Reloads the channels for the current filters and scope.
    func reload() {
        bundleChannelIds = (try? swiftDataController.bundleChannelIds(bundleId: bundle.id)) ?? []
        inBundleCount = swiftDataController.channelCountFor(bundleId: bundle.id)

        switch scope {
            case .all:
                let internetProviderIds = self.internetProviderIds
                guard not(internetProviderIds.isEmpty) else {
                    channels = []
                    return
                }
                channels = swiftDataController.channels(searchTerm: filter.trimmedSearchTerm,
                                                        countryCode: filter.selectedCountry,
                                                        category: filter.selectedCategory,
                                                        providerIds: internetProviderIds)
            case .inBundle:
                channels = swiftDataController.bundleChannels(bundleId: bundle.id,
                                                              providerIds: internetProviderIds,
                                                              searchTerm: filter.trimmedSearchTerm)
        }
    }

    func setScope(_ scope: Scope) {
        guard scope != self.scope else { return }
        self.scope = scope
        reload()
    }

    // MARK: - Changing the bundle

    /// Adds or removes one channel.  The list doesn't reload, so a channel taken out in In Bundle stays put until you leave.
    func toggle(_ channel: Channel) {
        if isInBundle(channel) {
            guard swiftDataController.removeChannels([channel], from: bundle) > 0 else { return }
            bundleChannelIds.remove(channel.id)
            inBundleCount -= 1
            analytics.log(.channelRemovedFromBundle(channelId: channel.id, channelName: channel.title, bundleName: bundle.name))
        } else {
            guard swiftDataController.addChannels([channel], to: bundle) > 0 else { return }
            bundleChannelIds.insert(channel.id)
            inBundleCount += 1
            analytics.log(.channelAddedToBundle(channelId: channel.id, channelName: channel.title, bundleName: bundle.name))
        }
    }

    /// Adds every listed channel that isn't in the bundle yet.
    func addAll() {
        let added = swiftDataController.addChannels(channels.filter { not(isInBundle($0)) }, to: bundle)
        analytics.log(.channelsBulkAdded(count: added, countryCode: filter.selectedCountry, categoryId: filter.selectedCategory?.rawValue))
        reload()
    }

    /// Removes every listed channel that's in the bundle.  The screen asks first.
    func removeAll() {
        let removed = swiftDataController.removeChannels(channels.filter { isInBundle($0) }, from: bundle)
        analytics.log(.channelsBulkRemoved(count: removed, countryCode: filter.selectedCountry, categoryId: filter.selectedCategory?.rawValue))
        reload()
    }

    // MARK: - Private API

    @ObservationIgnored @Injected(\.analytics) private var analytics

    private var swiftDataController: BaseSwiftDataController {
        InjectedValues[\.swiftDataController]
    }

    private var bundleChannelIds: Set<ChannelId> = []

    /// The Internet TV providers linked to the bundle.  Only their channels can be chosen.
    private var internetProviderIds: [ChannelProviderId] {
        bundle.providerAssociations
            .map { $0.provider }
            .filter { $0.providerType == .iptv }
            .map { $0.id }
    }
}
