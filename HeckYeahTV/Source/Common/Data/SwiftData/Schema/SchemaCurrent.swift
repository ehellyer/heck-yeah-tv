//
//  SchemaCurrent.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/29/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//


//MARK: - Type alias to identify current schema version in effect.

// Denotes the schema version currently in effect for this app.  (Used by `UpgradeSchemaMigrationPlan.swift`)
typealias HeckYeahSchema = SchemaV1

//MARK: - Type alias to point model types to HeckYeahSchema schema version.

// Model typealias definitions - Models (always point to current schema in use as defined by HeckYeahSchema typealias)
typealias BundleEntry = HeckYeahSchema.BundleEntry
typealias Channel = HeckYeahSchema.Channel
typealias ChannelBundle = HeckYeahSchema.ChannelBundle
typealias ChannelBundleProvider = HeckYeahSchema.ChannelBundleProvider
typealias ChannelProgram = HeckYeahSchema.ChannelProgram
typealias ChannelProvider = HeckYeahSchema.ChannelProvider
typealias ChannelProviderType = HeckYeahSchema.ChannelProviderType
typealias Country = HeckYeahSchema.Country
typealias HomeRunDevice = HeckYeahSchema.HomeRunDevice
typealias IPTVSource = HeckYeahSchema.IPTVSource
typealias IPTVSourceFormat = HeckYeahSchema.IPTVSourceFormat
typealias ProgramCategory = HeckYeahSchema.ProgramCategory
typealias RecentlyViewedChannel = HeckYeahSchema.RecentlyViewedChannel
typealias SchemaVersion = HeckYeahSchema.SchemaVersion
typealias StreamQuality = HeckYeahSchema.StreamQuality

//MARK: - Identifier type aliases

/// Type used as the unique identifier of a BundleEntry.  BundleEntry is an instance of a Channel associated to a ChannelBundle.  The id is a stable hash of ChannelId and ChannelBundleId.
typealias BundleEntryId = String

/// Type used as the unique identifier of a ChannelBundle.
typealias ChannelBundleId = String

/// Type used as the unique identifier of a ChannelBundleProvider.  The id is a stable hash of ChannelBundleId and ChannelProviderId.
typealias ChannelBundleProviderId = String

/// Type used as the unique identifier of a ChannelProvider.  Assigned by the app as max(id) + 1, because SwiftData doesn't do auto-increment.  These are not bulk loaded so performance cost of calculating the next id is not a factor.
typealias ChannelProviderId = Int

/// Type used as the natural key of an IPTVSource.  e.g. "iptv-org"
typealias IPTVSourceKey = String

/// Type used as the unique identifier of a Channel.  The id is a stable hash of URL and one other non-optional property of `IPStream` or `HDHomeRunChannel`.
typealias ChannelId = String

/// Type used as the unique identifier of a channel program instance.
typealias ChannelProgramId = String

/// Type used as the unique identifier of a country
typealias CountryCodeId = String

/// Type used as the unique identifier of a TV stream category
typealias CategoryId = String

/// Type used as the unique identifier of a language.
typealias LanguageCodeId = String

/// Type used as the unique identifier of the channel source.  (See enum `ChannelSourceType` for definitions)
typealias ChannelSourceId = String

/// Type used to hold an instance of a channels guide number. (e.g. HDHR: "12.1" or IPTV: "France3.fr")
typealias GuideNumber = String
