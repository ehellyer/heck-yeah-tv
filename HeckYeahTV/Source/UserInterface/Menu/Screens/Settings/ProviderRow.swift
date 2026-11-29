//
//  ProviderRow.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/29/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Displays a provider row component used in settings > manage bundle.
struct ProviderRow: View {
    let provider: ChannelProvider
    let isAssociated: Bool
    let onToggle: () -> Void
    
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    
    var body: some View {
        Button(action: onToggle) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(provider.displayName)
                        .font(.body)
                        .foregroundStyle(.primary)
                    
                    HStack(spacing: 8) {
                        Text(providerTypeName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        
                        Text("•")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        
                        Text("\(channelCount) channels")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        
                        Text("•")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        
                        Text(provider.isOffline ? "Offline" : "Online")
                            .font(.caption)
                            .foregroundStyle(provider.isOffline ? .red : .green)
                    }
                }
                
                Spacer()
                
                Image(systemName: isAssociated ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isAssociated ? .blue : .secondary)
                    .font(.title2)
                    .contentTransition(.symbolEffect(.replace))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }
    
    private var providerTypeName: String {
        switch provider.providerType {
            case .iptv: return "IPTV"
            case .hdHomeRun: return "HDHomeRun"
        }
    }
    
    private var channelCount: Int {
        swiftDataController.channelCountFor(providerId: provider.id)
    }
}
