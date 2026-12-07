//
//  ChannelManagementView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 3/14/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Screen for adding/removing channels from a bundle based on current filter criteria
struct ChannelManagementView: View {
    
    @Bindable var bundle: ChannelBundle
    
    /// The filters set in the bundle editor.
    let filter: ChannelBundleFilterViewModel
    
    /// Only channels from these providers are listed.  `nil` lists channels from every provider.
    var providerIds: [ChannelProviderId]? = nil
    
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @Injected(\.analytics) private var analytics
    @State private var filteredChannels: [Channel] = []
    @State private var isLoading = true

    /// Ids of the channels in this bundle, straight from the store.  (Walking `bundle.bundleEntries` can trip over ghost channels a
    /// background import just deleted.)
    @State private var bundleChannelIds: Set<ChannelId> = []
    
    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading channels...")
            } else if filteredChannels.isEmpty {
                ContentUnavailableView(
                    "No Channels Found",
                    systemImage: "tv.slash",
                    description: Text("Try adjusting your filter criteria")
                )
            } else {
                channelList
            }
        }
        .settingsNavigationTitle("Manage Channels")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .task {
            await loadChannels()
        }
        .onChange(of: filter.searchTerm) { _, _ in
            Task {
                await loadChannels()
            }
        }
        .onChange(of: filter.selectedCountry) { _, _ in
            Task {
                await loadChannels()
            }
        }
        .onChange(of: filter.selectedCategory) { _, _ in
            Task {
                await loadChannels()
            }
        }
    }
    
    // MARK: - Subviews
    
    private var channelList: some View {
        List {
            Section {
                ForEach(filteredChannels) { channel in
                    //channelRow(for: channel)
                    ChannelRow(channel: channel,
                               isInBundle: isChannelInBundle(channel)) {
                        toggleChannel(channel)
                    }
                }
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(filteredChannels.count) channels")
                        .foregroundStyle(.white)
                    Text("Tap a channel to add or remove it from this bundle")
                        .foregroundStyle(.secondary)

                }
            }
        }
        
        // Also clips the top and bottom, which the old `.clipped()` was here for.
        .settingsFocusRoom()
#if os(iOS)
        .listStyle(.insetGrouped)
#endif
    }
    
    // MARK: - Helper Methods
    
    private func isChannelInBundle(_ channel: Channel) -> Bool {
        bundleChannelIds.contains(channel.id)
    }

    private func toggleChannel(_ channel: Channel) {
        let entryDescriptor = BundleEntryPredicate(fetchLimit: 1,
                                                   channelId: channel.id,
                                                   channelBundleId: bundle.id,
                                                   hasChannel: true).fetchDescriptor()
        if let removeBundleEntry = try? swiftDataController.viewContext.fetch(entryDescriptor).first {
            // Remove from bundle
            swiftDataController.viewContext.delete(removeBundleEntry)
            bundleChannelIds.remove(channel.id)
            analytics.log(.channelRemovedFromBundle(
                channelId: channel.id,
                channelName: channel.title,
                bundleName: bundle.name
            ))
        } else {
            // Add to bundle
            let bundleEntry = BundleEntry(
                channel: channel,
                channelBundle: bundle,
                isFavorite: false
            )
            swiftDataController.viewContext.insert(bundleEntry)
            bundleChannelIds.insert(channel.id)
            analytics.log(.channelAddedToBundle(
                channelId: channel.id,
                channelName: channel.title,
                bundleName: bundle.name
            ))
        }
        
        // Save changes
        if swiftDataController.viewContext.hasChanges {
            try? swiftDataController.viewContext.save()
            swiftDataController.invalidateChannelBundleMap()
        }
    }
    
    private func loadChannels() async {
        isLoading = true
        
        // Fetch filtered channels using current filter state
        filteredChannels = swiftDataController.channels(searchTerm: filter.trimmedSearchTerm,
                                                        countryCode: filter.selectedCountry,
                                                        categoryId: filter.selectedCategory,
                                                        providerIds: providerIds)
        bundleChannelIds = (try? swiftDataController.bundleChannelIds(bundleId: bundle.id)) ?? []

        isLoading = false
    }
}

// MARK: - Previews

#Preview("Light Mode") {
    let appState: AppStateProvider = MockSharedAppState()
    InjectedValues[\.sharedAppState] = appState
    
    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    
    let channelBundle = swiftDataController.channelBundles().first!
    
    return TVPreviewView {
        NavigationStack {
            ChannelManagementView(bundle: channelBundle, filter: ChannelBundleFilterViewModel(defaultCountry: "US"))
        }
    }
    .environment(\.colorScheme, .light)
}

#Preview("Dark Mode") {
    let appState: AppStateProvider = MockSharedAppState()
    InjectedValues[\.sharedAppState] = appState
    
    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    
    let channelBundle = swiftDataController.channelBundles().first!
    
    return TVPreviewView {
        NavigationStack {
            ChannelManagementView(bundle: channelBundle, filter: ChannelBundleFilterViewModel(defaultCountry: "US"))
        }
    }
    .environment(\.colorScheme, .dark)
}
