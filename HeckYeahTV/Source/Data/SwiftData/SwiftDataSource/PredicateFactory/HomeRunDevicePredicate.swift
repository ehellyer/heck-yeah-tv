//
//  HomeRunDevicePredicate.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 3/22/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftData
import Foundation

/// Query builder for `HomeRunDevice` models — tracks down your HDHomeRun hardware like a bloodhound.
///
/// Non-nil filter criteria are AND-ed together; all must match.
struct HomeRunDevicePredicate {

    /// Sets up optional filter criteria. Connectivity and enabled state live on `ChannelProvider` now (see `ChannelProviderPredicate`).
    /// - Parameters:
    ///   - deviceIds: Only these specific devices. Like calling roll.
    init(deviceIds: [HDHomeRunDeviceId]? = nil) {
        self.deviceIds = deviceIds
    }

    /// Returns a fetch descriptor sorted by the provider's `name` (the HDHomeRun friendly name) ascending — the polite way to list devices.
    func fetchDescriptorDefaultSort() -> FetchDescriptor<HomeRunDevice> {
        var descriptor = FetchDescriptor<HomeRunDevice>()
        descriptor.predicate = predicate()
        descriptor.sortBy = sortDescriptor()
        return descriptor
    }

    /// Returns a fetch descriptor with optional sorting — unsorted by default, let the devices fend for themselves.
    /// - Parameter sortBy: Sort descriptors to apply. Defaults to none — survival of the fittest.
    func fetchDescriptor(sortBy: [SortDescriptor<HomeRunDevice>] = []) -> FetchDescriptor<HomeRunDevice> {
        var descriptor = FetchDescriptor<HomeRunDevice>()
        descriptor.predicate = predicate()
        descriptor.sortBy = sortBy
        return descriptor
    }

    /// Default sort: friendly name ascending.  The name moved to `ChannelProvider.name`, so the sort takes a detour through `provider`.
    func sortDescriptor() -> [SortDescriptor<HomeRunDevice>] {
        return [SortDescriptor<HomeRunDevice>(\.provider?.name, order: .forward)]
    }

    /// AND-s all non-nil criteria into one predicate. No filters? Every device on the network shows up.
    func predicate() -> Predicate<HomeRunDevice> {

        var conditions: [Predicate<HomeRunDevice>] = []

        if let deviceIds, not(deviceIds.isEmpty) {
            if deviceIds.count == 1, let deviceId = deviceIds.first {
                conditions.append(#Predicate<HomeRunDevice> { $0.deviceId == deviceId })
            } else {
                conditions.append(
                    #Predicate<HomeRunDevice> { device in
                        deviceIds.contains(device.deviceId)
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

    private var deviceIds: [HDHomeRunDeviceId]?

}
