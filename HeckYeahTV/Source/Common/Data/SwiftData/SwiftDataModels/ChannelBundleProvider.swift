//
//  ChannelBundleProvider.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 3/12/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftData
import Hellfire

extension SchemaV1 {

    /// Join model linking a `ChannelProvider` to a `ChannelBundle`.  The guest list, basically.
    ///
    /// Tuners (HDHomeRun) bring their whole lineup to the party.
    /// IPTV providers just get their channels on the menu: pickable for the bundle, and shown in the guide.
    @Model final class ChannelBundleProvider: JSONSerializable {
        #Unique<ChannelBundleProvider>([\.id])
        #Index<ChannelBundleProvider>([\.id])

        init(bundle: ChannelBundle,
             provider: ChannelProvider) {
            self.id = Self.newChannelBundleProviderId(channelBundleId: bundle.id, providerId: provider.id)
            self.bundle = bundle
            self.provider = provider
        }

        /// Unique identifier of a ChannelBundleProvider.  (Used so that SwiftData can detect existing instances)
        var id: ChannelBundleProviderId

        /// Relationship to the ChannelBundle - required for this join entry to exist
        @Relationship(deleteRule: .nullify, inverse: \ChannelBundle.providerAssociations)
        var bundle: ChannelBundle

        /// Relationship to the ChannelProvider - required for this join entry to exist
        @Relationship(deleteRule: .nullify, inverse: \ChannelProvider.bundleAssociations)
        var provider: ChannelProvider

        static func newChannelBundleProviderId(channelBundleId: ChannelBundleId, providerId: ChannelProviderId) -> ChannelBundleProviderId {
            return String.stableHashHex(channelBundleId, String(providerId))
        }

        // MARK: - JSONSerializable Implementation (added for mock data)
        //
        // JSONSerializable implementation not automatically synthesized due to a conflict with SwiftData @Model automatic synthesis of certain behaviors.
        //
        // JSONSerializable has been added to support mock data used in previews.  Where we create an in-memory SwiftData context and load mock data from
        // a JSON file into the context.

        enum CodingKeys: String, CodingKey {
            case id
            case bundle
            case provider
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(id, forKey: .id)
            try container.encode(bundle, forKey: .bundle)
            try container.encode(provider, forKey: .provider)
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.id = try container.decode(ChannelBundleProviderId.self, forKey: .id)
            self.bundle = try container.decode(ChannelBundle.self, forKey: .bundle)
            self.provider = try container.decode(ChannelProvider.self, forKey: .provider)
        }
    }
}
