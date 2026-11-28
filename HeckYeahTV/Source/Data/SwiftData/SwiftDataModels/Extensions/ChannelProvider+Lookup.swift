//
//  ChannelProvider+Lookup.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/25/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftData

extension ChannelProvider {
    
    /// The natural key of the iptv-org IPTV source.  Our one and only IPTV source, for now.
    static let iptvOrgSourceKey: IPTVSourceKey = "iptv-org"
    
    /// Returns the next available provider identifier (max(id) + 1).  SwiftData has no auto-increment, so we roll our own.
    ///
    /// Dev note: Don't create providers from two contexts at once, or they'll both grab the same id.  Awkward.
    /// The IPTV provider is made by a pre-import boot task, and tuners only by `HomeRunImporter`, which refuses to run twice at once.
    static func nextProviderId(in context: ModelContext) throws -> ChannelProviderId {
        var descriptor = FetchDescriptor<ChannelProvider>(sortBy: [SortDescriptor(\.id, order: .reverse)])
        descriptor.fetchLimit = 1
        descriptor.propertiesToFetch = [\.id]
        let maxId = try context.fetch(descriptor).first?.id ?? 0
        return maxId + 1
    }
    
    /// Returns the identifiers of all providers of the given type.
    static func providerIds(of providerType: ChannelProviderType, in context: ModelContext) throws -> [ChannelProviderId] {
        var descriptor = ChannelProviderPredicate(providerType: providerType).fetchDescriptor()
        descriptor.propertiesToFetch = [\.id]
        return try context.fetch(descriptor).map(\.id)
    }
    
    /// Returns the iptv-org provider, creating it (and its `IPTVSource` detail) if it does not exist yet.
    @discardableResult
    static func iptvOrgProvider(in context: ModelContext) throws -> ChannelProvider {
        let sourceKey = iptvOrgSourceKey
        var descriptor = FetchDescriptor<IPTVSource>(predicate: #Predicate { $0.sourceKey == sourceKey })
        descriptor.fetchLimit = 1
        if let provider = try context.fetch(descriptor).first?.provider {
            return provider
        }
        
        let provider = ChannelProvider(id: try nextProviderId(in: context),
                                       providerType: .iptv,
                                       name: "IPTV-org",
                                       providerDescription: "Publicly available IPTV channels from all over the world.",
                                       sourceURL: URL(string: "https://iptv-org.github.io/api/")!,
                                       isEnabled: true,
                                       isOffline: false)
        context.insert(provider)
        
        let iptvSource = IPTVSource(sourceKey: sourceKey,
                                    format: .iptvOrgAPI,
                                    playlistURL: IPTVDataSources.Endpoint.streams.url,
                                    guideURL: IPTVDataSources.Endpoint.guides.url,
                                    provider: provider)
        context.insert(iptvSource)
        try context.saveChangesIfNeeded()
        
        return provider
    }
    
    /// The name to show users.  Tuners get their Device ID tacked on, so two "HDHomeRun FLEX 4K"s can be told apart.  e.g. "HDHomeRun FLEX 4K (1053ABCD)"
    var displayName: String {
        guard let deviceId = homeRunDevice?.deviceId else { return name }
        return "\(name) (\(deviceId))"
    }
    
    /// True when the provider is an IPTV source.
    var isIPTV: Bool {
        providerType == .iptv
    }
}
