//
//  SchemaV1.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/30/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftData

/// The first (and so far only) schema.  Every `@Model` type must be listed in `models`, or SwiftData pretends it doesn't exist.
enum SchemaV1: VersionedSchema {
    
// Version 0.0.0: The self-destruct sequence. Set this and the store goes "poof" on startup. 💥
// It's like a phoenix, except instead of rising from ashes, it just... starts over with a blank slate.
//#warning("INCREMENT version 0.0.0 prior to release, else the SwiftData store will be deleted and recreated on every application cold start.")
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            BundleEntry.self,
            Channel.self,
            ChannelBundle.self,
            ChannelBundleProvider.self,
            ChannelProgram.self,
            ChannelProvider.self,
            Country.self,
            HomeRunDevice.self,
            IPTVSource.self,
            ProgramCategory.self,
            RecentlyViewedChannel.self,
            SchemaVersion.self
        ]
    }
}
