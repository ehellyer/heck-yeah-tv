//
//  ChannelProvider.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/25/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftData
import Hellfire

extension SchemaV1 {
    
    /// Where channels come from.  e.g. an IPTV catalog, or the HDHomeRun tuner humming away in the closet.
    ///
    /// Holds the attributes every provider has.  The type specific stuff lives in a 1:1 detail model (`homeRunDevice` or `iptvSource`).
    @Model final class ChannelProvider: JSONSerializable {
        #Unique<ChannelProvider>([\.id])
        #Index<ChannelProvider>([\.id], [\.isEnabled, \.id])
        
        init(id: ChannelProviderId,
             providerType: ChannelProviderType,
             name: String,
             providerDescription: String? = nil,
             sourceURL: URL,
             isEnabled: Bool,
             isOffline: Bool,
             dateAdded: Date = Date(),
             lastRefreshed: Date? = nil) {
            self.id = id
            self.providerType = providerType
            self.name = name
            self.providerDescription = providerDescription
            self.sourceURL = sourceURL
            self.isEnabled = isEnabled
            self.isOffline = isOffline
            self.dateAdded = dateAdded
            self.lastRefreshed = lastRefreshed
        }
        
        /// The unique identifier of the provider.  Assigned by the app on insert (see `ChannelProvider.nextProviderId(in:)`).  SwiftData has no auto-increment, so we count for ourselves.
        var id: ChannelProviderId
        
        /// The kind of provider.  Determines which detail model is populated.
        var providerType: ChannelProviderType
        
        /// The display name of the provider.  e.g. "HDHomeRun FLEX 4K" or "IPTV-org"
        var name: String
        
        /// An optional description of the provider.  (Not `description`, which `CustomStringConvertible` already called dibs on.)
        var providerDescription: String?
        
        /// The base URL of the provider.  e.g. "http://192.168.1.210" or "https://iptv-org.github.io/api/"
        var sourceURL: URL
        
        /// True when the provider is enabled for use in Heck Yeah TV.  The user's call, so nobody else touches it.
        var isEnabled: Bool
        
        /// True when the provider can't be reached right now.  Usually temporary (the user left the house).
        var isOffline: Bool
        
        /// The date the provider was first added to the store.
        var dateAdded: Date
        
        /// The date the provider's channel lineup was last refreshed.
        var lastRefreshed: Date?
        
        // Delete rule cascade: delete a provider and its channels go with it.  (Bundle entries survive, thanks to the Channel nullify rule.)
        @Relationship(deleteRule: .cascade, inverse: \Channel.provider)
        var channels: [Channel] = []
        
        /// HDHomeRun specific attributes.  Populated when `providerType == .hdHomeRun`.
        @Relationship(deleteRule: .cascade, inverse: \HomeRunDevice.provider)
        var homeRunDevice: HomeRunDevice?
        
        /// IPTV specific attributes.  Populated when `providerType == .iptv`.
        @Relationship(deleteRule: .cascade, inverse: \IPTVSource.provider)
        var iptvSource: IPTVSource?
        
        /// Relationship to bundle associations (cascade on delete to clean up join entries when provider is deleted)
        @Relationship(deleteRule: .cascade)
        var bundleAssociations: [ChannelBundleProvider] = []
        
        // MARK: - JSONSerializable Implementation (added for mock data)
        //
        // JSONSerializable implementation not automatically synthesized due to a conflict with SwiftData @Model automatic synthesis of certain behaviors.
        //
        // JSONSerializable has been added to support mock data used in previews.  Where we create an in-memory SwiftData context and load mock data from
        // a JSON file into the context.
        
        enum CodingKeys: String, CodingKey {
            case id
            case providerType
            case name
            case providerDescription
            case sourceURL
            case isEnabled
            case isOffline
            case dateAdded
            case lastRefreshed
            case homeRunDevice
            case iptvSource
        }
        
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(id, forKey: .id)
            try container.encode(providerType, forKey: .providerType)
            try container.encode(name, forKey: .name)
            try container.encodeIfPresent(providerDescription, forKey: .providerDescription)
            try container.encode(sourceURL, forKey: .sourceURL)
            try container.encode(isEnabled, forKey: .isEnabled)
            try container.encode(isOffline, forKey: .isOffline)
            try container.encode(dateAdded, forKey: .dateAdded)
            try container.encodeIfPresent(lastRefreshed, forKey: .lastRefreshed)
            try container.encodeIfPresent(homeRunDevice, forKey: .homeRunDevice)
            try container.encodeIfPresent(iptvSource, forKey: .iptvSource)
        }
        
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.id = try container.decode(ChannelProviderId.self, forKey: .id)
            self.providerType = try container.decode(ChannelProviderType.self, forKey: .providerType)
            self.name = try container.decode(String.self, forKey: .name)
            self.providerDescription = try container.decodeIfPresent(String.self, forKey: .providerDescription)
            self.sourceURL = try container.decode(URL.self, forKey: .sourceURL)
            self.isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
            self.isOffline = try container.decode(Bool.self, forKey: .isOffline)
            self.dateAdded = try container.decodeIfPresent(Date.self, forKey: .dateAdded) ?? Date()
            self.lastRefreshed = try container.decodeIfPresent(Date.self, forKey: .lastRefreshed)
            self.homeRunDevice = try container.decodeIfPresent(HomeRunDevice.self, forKey: .homeRunDevice)
            self.iptvSource = try container.decodeIfPresent(IPTVSource.self, forKey: .iptvSource)
        }
    }
}
