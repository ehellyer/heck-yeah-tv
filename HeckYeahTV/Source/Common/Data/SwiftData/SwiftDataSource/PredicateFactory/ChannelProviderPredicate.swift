//
//  ChannelProviderPredicate.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/25/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftData
import Foundation

/// Query builder for `ChannelProvider` models — rounds up every source of channels, from IPTV catalogs to the tuner in the closet.
///
/// Non-nil filter criteria are AND-ed together; all must match.
struct ChannelProviderPredicate {

    /// Sets up optional filter criteria. Narrow down by type, connectivity, enabled state, or specific provider IDs.
    /// - Parameters:
    ///   - providerType: Only providers of this type.  (Matched on the populated detail model, because SwiftData and enum predicates don't get along.)
    ///   - isOffline: `true` for MIA providers, `false` for the ones actually doing their job.
    ///   - isEnabled: `true` for enabled, `false` for benched. `nil` to skip this filter.
    ///   - providerIds: Only these specific providers. Like calling roll.
    init(providerType: ChannelProviderType? = nil,
         isOffline: Bool? = nil,
         isEnabled: Bool? = nil,
         providerIds: [ChannelProviderId]? = nil) {
        self.providerType = providerType
        self.isOffline = isOffline
        self.isEnabled = isEnabled
        self.providerIds = providerIds
    }

    /// Returns a fetch descriptor sorted by `name` ascending — the polite way to list providers.
    func fetchDescriptorDefaultSort() -> FetchDescriptor<ChannelProvider> {
        var descriptor = FetchDescriptor<ChannelProvider>()
        descriptor.predicate = predicate()
        descriptor.sortBy = sortDescriptor()
        return descriptor
    }

    /// Returns a fetch descriptor with optional sorting — unsorted by default, providers can line up however they like.
    /// - Parameter sortBy: Sort descriptors to apply. Defaults to none.
    func fetchDescriptor(sortBy: [SortDescriptor<ChannelProvider>] = []) -> FetchDescriptor<ChannelProvider> {
        var descriptor = FetchDescriptor<ChannelProvider>()
        descriptor.predicate = predicate()
        descriptor.sortBy = sortBy
        return descriptor
    }

    /// Default sort: `name` ascending.
    func sortDescriptor() -> [SortDescriptor<ChannelProvider>] {
        return [SortDescriptor<ChannelProvider>(\.name, order: .forward)]
    }

    /// AND-s all non-nil criteria into one predicate. No filters? Every provider shows up.
    func predicate() -> Predicate<ChannelProvider> {

        var conditions: [Predicate<ChannelProvider>] = []

        if let providerType {
            switch providerType {
                case .iptv:
                    conditions.append(#Predicate<ChannelProvider> { $0.iptvSource != nil })
                case .hdHomeRun:
                    conditions.append(#Predicate<ChannelProvider> { $0.homeRunDevice != nil })
            }
        }

        if let isOffline {
            conditions.append(#Predicate<ChannelProvider> { $0.isOffline == isOffline })
        }

        if let isEnabled {
            conditions.append(#Predicate<ChannelProvider> { $0.isEnabled == isEnabled })
        }

        if let providerIds, not(providerIds.isEmpty) {
            if providerIds.count == 1, let providerId = providerIds.first {
                conditions.append(#Predicate<ChannelProvider> { $0.id == providerId })
            } else {
                conditions.append(
                    #Predicate<ChannelProvider> { provider in
                        providerIds.contains(provider.id)
                    }
                )
            }
        }

        // Combine conditions using '&&' (AND)
        if conditions.isEmpty {
            return #Predicate { _ in true } // Return a predicate that always evaluates to true if no predicate conditions exist.
        } else {
            let compoundPredicate = conditions.reduce(#Predicate { _ in true }) { current, next in
                #Predicate { current.evaluate($0) && next.evaluate($0) }
            }
            return compoundPredicate
        }
    }

    //MARK: - Private API

    private var providerType: ChannelProviderType?
    private var isOffline: Bool?
    private var isEnabled: Bool?
    private var providerIds: [ChannelProviderId]?

}
