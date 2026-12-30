//
//  Channel.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 1/30/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftData
import Hellfire

extension SchemaV1 {
    
    /// Represents an instance from the master list of all possible channels.
    @Model final class Channel: JSONSerializable {
        #Unique<Channel>([\.id])
        #Index<Channel>([\.sortHint, \.id], [\.id], [\.providerId])
        
        init(id: ChannelId,
             guideId: String?,
             sortHint: String,
             title: String,
             number: String?,
             country: CountryCodeId?,
             categories: [ProgramCategory],
             languages: [LanguageCodeId],
             url: URL,
             logoURL: URL?,
             quality: StreamQuality,
             hasDRM: Bool,
             providerId: ChannelProviderId) {
            self.id = id
            self.guideId = guideId
            self.sortHint = sortHint
            self.title = title
            self.number = number
            self.country = country
            self.categories = ProgramCategory.unique(categories)
            self.languages = languages
            self.url = url
            self.logoURL = logoURL
            self.quality = quality
            self.hasDRM = hasDRM
            self.providerId = providerId
        }
        
        // MARK: - Model Schema
        
        var id: ChannelId
        
        /// The unique identifier to link guide information from the channels originating source.
        var guideId: String?
        var sortHint: String
        var title: String
        var number: String?
        var country: CountryCodeId?
        
        /// What the channel shows, e.g. `[.news]`.  A channel's categories mean it only shows that kind of content.  Empty when unknown (always for HDHomeRun channels).  Never repeats.
        var categories: [ProgramCategory] = []
        
        var languages: [LanguageCodeId] = []
        var url: URL
        var logoURL: URL?
        var quality: StreamQuality
        var hasDRM: Bool
        
        /// The identifier of the `ChannelProvider` that supplies this channel, and the only link to it.  Join on `ChannelProvider.id`.
        /// No relationship on purpose: ~10k IPTV channels share one provider, and keeping that inverse up to date made imports crawl.  Indexed for predicates.
        var providerId: ChannelProviderId
        
        // Delete rule nullify preserves a ChannelBundle bundle entry when the corresponding channel is permanently or temporarily deleted from the channel catalog.
        @Relationship(deleteRule: .nullify, inverse: \BundleEntry.channel)
        var bundleEntries: [BundleEntry] = []
        
        // Delete rule cascade, when channel is deleted we delete corresponding channel from recently viewed entries.
        @Relationship(deleteRule: .cascade, inverse: \RecentlyViewedChannel.channel)
        var recentlyViewedEntries: [RecentlyViewedChannel] = []
        
        // MARK: - JSONSerializable Implementation (added for mock data)
        //
        // JSONSerializable implementation not automatically synthesized due to a conflict with SwiftData @Model automatic synthesis of certain behaviors.
        //
        // JSONSerializable has been added to support mock data used in previews.  Where we create an in-memory SwiftData context and load mock data from
        // a JSON file into the context.
        
        enum CodingKeys: String, CodingKey {
            case id
            case guideId
            case sortHint
            case title
            case number
            case country
            case categories
            case languages
            case url
            case logoURL
            case quality
            case hasDRM
            case providerId
        }
        
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(id, forKey: .id)
            try container.encodeIfPresent(guideId, forKey: .guideId)
            try container.encode(sortHint, forKey: .sortHint)
            try container.encode(title, forKey: .title)
            try container.encodeIfPresent(number, forKey: .number)
            try container.encodeIfPresent(country, forKey: .country)
            try container.encode(categories, forKey: .categories)
            try container.encode(languages, forKey: .languages)
            try container.encode(url, forKey: .url)
            try container.encodeIfPresent(logoURL, forKey: .logoURL)
            try container.encode(quality, forKey: .quality)
            try container.encode(hasDRM, forKey: .hasDRM)
            try container.encode(providerId, forKey: .providerId)
        }
        
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.id = try container.decode(ChannelId.self, forKey: .id)
            self.guideId = try container.decodeIfPresent(String.self, forKey: .guideId)
            self.sortHint = try container.decode(String.self, forKey: .sortHint)
            self.title = try container.decode(String.self, forKey: .title)
            self.number = try container.decodeIfPresent(String.self, forKey: .number)
            self.country = try container.decodeIfPresent(CountryCodeId.self, forKey: .country)
            self.categories = ProgramCategory.unique(try container.decodeIfPresent([ProgramCategory].self, forKey: .categories) ?? [])
            self.languages = try container.decode([LanguageCodeId].self, forKey: .languages)
            self.url = try container.decode(URL.self, forKey: .url)
            self.logoURL = try container.decodeIfPresent(URL.self, forKey: .logoURL)
            self.quality = try container.decode(StreamQuality.self, forKey: .quality)
            self.hasDRM = try container.decode(Bool.self, forKey: .hasDRM)
            self.providerId = try container.decode(ChannelProviderId.self, forKey: .providerId)
        }
    }
}
