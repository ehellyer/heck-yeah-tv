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
    @Injected(\.analytics) private var analytics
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
        .settingsNavigationTitle("Channel Provider Selection")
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
        // Logged here rather than in the controller, which also links providers on its own (new bundles, new tuners).
        analytics.log(.bundleSourceToggled(providerType: provider.providerType, isIncluded: not(isCurrentlyAssociated)))
        
        swiftDataController.invalidateTunerLineUp()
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
