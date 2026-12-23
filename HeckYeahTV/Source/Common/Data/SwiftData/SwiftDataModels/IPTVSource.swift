//
//  IPTVSource.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/25/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftData
import Hellfire

extension SchemaV1 {
    
    /// The format of the catalog an `IPTVSource` is imported from.
    enum IPTVSourceFormat: String, JSONSerializable {
        
        /// The iptv-org JSON API.  (https://iptv-org.github.io/api/)
        case iptvOrgAPI
        
        /// An M3U playlist.
        case m3u
    }
    
    /// IPTV specific attributes of a `ChannelProvider`.  (1:1 detail model)
    @Model final class IPTVSource: JSONSerializable {
        #Unique<IPTVSource>([\.sourceKey])
        #Index<IPTVSource>([\.sourceKey])
        
        init(sourceKey: IPTVSourceKey,
             format: IPTVSourceFormat,
             playlistURL: URL,
             guideURL: URL?,
             provider: ChannelProvider?) {
            self.sourceKey = sourceKey
            self.format = format
            self.playlistURL = playlistURL
            self.guideURL = guideURL
            self.provider = provider
        }
        
        /// The natural key of the IPTV source.  e.g. "iptv-org".  Lets importers find the provider again without making a twin.
        var sourceKey: IPTVSourceKey
        
        /// The format of the source catalog.
        var format: IPTVSourceFormat
        
        /// The URL of the channel catalog or playlist.  e.g. "https://iptv-org.github.io/api/streams.json"
        var playlistURL: URL
        
        /// The URL of the electronic program guide, when the source provides one.
        var guideURL: URL?
        
        /// The provider this detail belongs to.  (Inverse of `ChannelProvider.iptvSource`)
        var provider: ChannelProvider?
        
        // MARK: - JSONSerializable Implementation (added for mock data)
        //
        // JSONSerializable implementation not automatically synthesized due to a conflict with SwiftData @Model automatic synthesis of certain behaviors.
        //
        // JSONSerializable has been added to support mock data used in previews.  Where we create an in-memory SwiftData context and load mock data from
        // a JSON file into the context.
        
        enum CodingKeys: String, CodingKey {
            case sourceKey
            case format
            case playlistURL
            case guideURL
        }
        
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(sourceKey, forKey: .sourceKey)
            try container.encode(format, forKey: .format)
            try container.encode(playlistURL, forKey: .playlistURL)
            try container.encodeIfPresent(guideURL, forKey: .guideURL)
        }
        
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.sourceKey = try container.decode(IPTVSourceKey.self, forKey: .sourceKey)
            self.format = try container.decode(IPTVSourceFormat.self, forKey: .format)
            self.playlistURL = try container.decode(URL.self, forKey: .playlistURL)
            self.guideURL = try container.decodeIfPresent(URL.self, forKey: .guideURL)
        }
    }
}
