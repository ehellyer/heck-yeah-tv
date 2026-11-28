//
//  DeviceSelectionView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 3/19/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

struct DeviceSelectionView: View {
    
    @Bindable var bundle: ChannelBundle
    
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var providers: [ChannelProvider] = []
    
    var body: some View {
        List {
            Section {
                if enabledProviders.isEmpty {
                    Text("No enabled channel providers found")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(enabledProviders, id: \.id) { provider in
                        ProviderRow(
                            provider: provider,
                            isAssociated: bundle.isAssociated(with: provider),
                            onToggle: {
                                toggleProvider(provider)
                            }
                        )
                    }
                }
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Channel Providers")
                        .padding(.top, 20)
                        .fontWeight(.bold)
                        .foregroundStyle(.white)
                    Text("Select a tuner to include its channel lineup in the channel bundle.  Select an IPTV provider to make its channels available to pick for the channel bundle.")
                        .fontWeight(.regular)
                        .font(.caption2)
                        .foregroundStyle(.white)
                        .padding(.bottom, 20)
                }
            }
        }
#if os(iOS)
        .listStyle(.insetGrouped)
#endif
        .navigationTitle("Channel Provider Selection")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .task {
            await loadProviders()
        }
    }
    
    // MARK: - Computed Properties
    
    private var enabledProviders: [ChannelProvider] {
        providers.filter { $0.isEnabled }
    }
    
    // MARK: - Actions
    
    private func loadProviders() async {
        providers = swiftDataController.channelProviders()
    }
    
    private func toggleProvider(_ provider: ChannelProvider) {
        let isCurrentlyAssociated = bundle.isAssociated(with: provider)
        
        if isCurrentlyAssociated {
            swiftDataController.removeProviderFromBundle(provider: provider, bundle: bundle)
        } else {
            swiftDataController.addProviderToBundle(provider: provider, bundle: bundle)
        }
        
        swiftDataController.invalidateTunerLineUp()
    }
}

// MARK: - Provider Row Component

fileprivate struct ProviderRow: View {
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

// MARK: - Preview

#Preview("Light Mode") {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    InjectedValues[\.sharedAppState] = appState
    
    // Override the injected SwiftDataController
    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    
    let bundle = swiftDataController.channelBundles()[0]
    
    return TVPreviewView() {
        NavigationStack {
            DeviceSelectionView(bundle: bundle)
        }
        .background(.clear)
#if os(iOS)
        .toolbarBackground(.hidden, for: .navigationBar)
        .containerBackground(.clear, for: .navigation)
#endif
    }
    .environment(\.colorScheme, .light)
}

#Preview("Dark Mode") {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    InjectedValues[\.sharedAppState] = appState
    
    // Override the injected SwiftDataController
    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    
    let bundle = swiftDataController.channelBundles()[0]
    
    return TVPreviewView() {
        NavigationStack {
            DeviceSelectionView(bundle: bundle)
        }
        .background(.clear)
#if os(iOS)
        .toolbarBackground(.hidden, for: .navigationBar)
        .containerBackground(.clear, for: .navigation)
#endif
    }
    .environment(\.colorScheme, .dark)
}
