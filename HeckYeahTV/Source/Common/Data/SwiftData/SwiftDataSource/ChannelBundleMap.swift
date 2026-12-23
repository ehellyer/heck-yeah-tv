//
//  ChannelBundleMap.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 10/21/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import Observation

/// Index on ChannelId to return the associated BundleEntryId
typealias ChannelMap = [ChannelId: BundleEntryId]

/// The guide's table of contents: the visible channels of the selected bundle, in guide order, plus a lookup to
/// their bundle entries.  Rows load lazily from these ids, so a 10,000-channel bundle costs a list of strings, not 10,000 models.
@Observable final class ChannelBundleMap {
    
    init(channelBundleId: ChannelBundleId,
         map: ChannelMap,
         channelIds: [ChannelId]) {
        self.channelBundleId = channelBundleId
        self.map = map
        self.channelIds = channelIds
        self.mapCount = channelIds.count
    }
    
    private(set) var channelBundleId: ChannelBundleId
    private(set) var map: ChannelMap
    private(set) var mapCount: Int
    private(set) var channelIds: [ChannelId]
    
    /// Swaps in a freshly built map, in place, so observers keep the same object.
    func update(channelBundleId: ChannelBundleId,
                map: ChannelMap,
                channelIds: [ChannelId]) {
        self.channelBundleId = channelBundleId
        self.map = map
        self.channelIds = channelIds
        self.mapCount = channelIds.count
    }
}
