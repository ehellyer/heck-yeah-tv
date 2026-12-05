//
//  SettingsView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/21/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

struct SettingsView: View {
    
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @Injected(\.analytics) private var analytics
    @Binding var navigationPath: [SettingsDestination]
    @State private var iptvChannelCount: Int = 0
    
    @Query(sort: \ChannelBundle.name)
    private var channelBundles: [ChannelBundle]
    
    @Query(sort: \ChannelProvider.name)
    private var channelProviders: [ChannelProvider]
    
    // This query triggers view updates when provider associations change
    @Query
    private var providerAssociations: [ChannelBundleProvider]
    
    /// The HDHomeRun tuner providers.
    private var homeRunProviders: [ChannelProvider] {
        channelProviders.filter { $0.providerType == .hdHomeRun }
    }
    
    private func channelCount(for providerId: ChannelProviderId) -> Int {
        let count = swiftDataController.channelCountFor(providerId: providerId)
        return count
    }
    
    var body: some View {
        
        List {
            
            // MARK: - Active Bundle
            if channelBundles.count > 1 {
                Section {
                    let selectedName = channelBundles.first(where: { $0.id == appState.selectedChannelBundleId })?.name ?? ""
                    Menu {
                        ForEach(channelBundles) { bundle in
                            Button {
                                appState.selectedChannelBundleId = bundle.id
                                analytics.log(.bundleSwitched(bundleName: bundle.name, channelCount: bundle.bundleChannelCount))
                            } label: {
                                HStack {
                                    Text(bundle.name)
                                    if bundle.id == appState.selectedChannelBundleId {
                                        Spacer()
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Text(selectedName)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .foregroundStyle(.secondary)
                        }
                        .foregroundStyle(.primary)
                    }
                } header: {
                    Text("Active Bundle")
                        .fontWeight(.bold)
                        .foregroundStyle(.white)
                } footer: {
                    Text("The active bundle determines which channels appear in the guide.")
                        .foregroundStyle(.white)
                }
            }
            
            
            // MARK: - Manage Bundles
            Section {
                ForEach(channelBundles) { bundle in
                    NavigationLink(value: SettingsDestination.bundleDetail(bundleId: bundle.id)) {
                        
                        HStack(spacing: 20) {
                            Image(systemName: "pencil")
                                .foregroundStyle(.blue)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text(bundle.name)
                                    .font(.body)
                                
                                Text(subtext(for: bundle))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                
                Button {
                    navigationPath.append(.addBundle)
                } label: {
                    HStack(spacing: 20) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(.blue)
                        Text("Add Channel Bundle")
                            .font(.body)
                    }
                }
                .buttonStyle(.glass)
                .foregroundStyle(.primary)
                
            } header: {
                Text("Manage Bundles")
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
            } footer: {
                Text("Tap a bundle to edit its name, filters, and channels.")
                    .foregroundStyle(.white)
            }
            
            
            // MARK: - IPTV Section
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Available Channels")
                    Text("\(iptvChannelCount)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(.primary)
                
                Button {
                    reloadIPTVChannels()
                } label: {
                    HStack(spacing: 20) {
                        if appState.isReloadingIPTV {
                            ProgressView()
                                .frame(width: 20, height: 20)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .foregroundStyle(.blue)
                        }
                        Text("Reload IPTV Channels")
                            .font(.body)
                    }
                }
                .buttonStyle(.glass)
                .foregroundStyle(.primary)
                .disabled(appState.isReloadingIPTV)
            } header: {
                Text("IPTV")
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
            } footer: {
                if appState.isReloadingIPTV {
                    Text("Reloading channels, this may take up to a minute...")
                        .foregroundStyle(.white)
                }
            }
           
            
            
            // MARK: - Network Tuners Section
            Section {
                if homeRunProviders.isEmpty {
                    HStack(spacing: 20) {
                        Image(systemName: "antenna.radiowaves.left.and.right.slash")
                            .foregroundStyle(.blue)
                        Text("No tuners found")
                        Spacer()
                    }
                    .foregroundStyle(.secondary)
                } else {
                    ForEach(homeRunProviders) { provider in
                        NavigationLink {
                            DeviceDetailView(provider: provider)
                        } label: {
                            HStack(spacing: 20) {
                                if provider.isOffline {
                                    Image(systemName: "antenna.radiowaves.left.and.right.slash")
                                        .modifier(TunerStatusColor(isOffline: true))
                                } else {
                                    Image(systemName: "antenna.radiowaves.left.and.right")
                                        .modifier(TunerStatusColor(isOffline: false))
                                }
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(provider.displayName)
                                        .font(.body)
                                    
                                    HStack(spacing: 8) {
                                        Text("\(channelCount(for: provider.id)) channels")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        
                                        Text("•")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        
                                        Text(provider.isOffline ? "Offline" : "Online")
                                            .font(.caption)
                                            .modifier(TunerStatusColor(isOffline: provider.isOffline))
                                        
                                        // Deactivated by the user (or 'Not Now' on the new tuner prompt).  Gray, because red is Offline's color.
                                        if not(provider.isEnabled) {
                                            Text("•")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                            
                                            // Secondary rather than a fixed gray, which vanished on the focused (white) tvOS row.
                                            Text("Not Used")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }
                
                
                Button {
                    reloadTunerDevices()
                } label: {
                    HStack(spacing: 20) {
                        if appState.isReloadingHomeRun {
                            ProgressView()
                                .frame(width: 20, height: 20)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .foregroundStyle(.blue)
                        }
                        Text("Refresh Tuners")
                            .font(.body)
                    }
                }
                .buttonStyle(.glass)
                .foregroundStyle(.primary)
                .disabled(appState.isReloadingHomeRun)
            } header: {
                Text("Network Tuners")
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
            } footer: {
                if appState.isReloadingHomeRun {
                    Text("Searching your network for tuners...")
                        .foregroundStyle(.white)
                }
            }
        }

#if !os(tvOS)
        .scrollContentBackground(.hidden)
#endif
#if os(macOS)
        .listRowSeparator(.hidden)
        .listSectionSeparator(.hidden)
#endif
        .navigationDestination(for: SettingsDestination.self) { destination in
            switch destination {
                case .addBundle:
                    AddBundleView(navigationPath: $navigationPath, onAdd: { bundle in
                        // Copy path, edit copy to prevent redraws and strange animations, then set back.
                        var navPath = navigationPath
                        navPath.removeAll(where: { $0 == .addBundle })
                        navPath.append(.bundleDetail(bundleId: bundle.id))
                        navigationPath = navPath
                    })
                case .bundleDetail(let bundleId):
                    if let bundle = channelBundles.first(where: { $0.id == bundleId }) {
                        ChannelBundleFilterView(navigationPath: $navigationPath,
                                                bundle: bundle)
                    }
            }
        }
                  
        .trackScreen(.settings)
        .onAppear() {
            reloadIPTVChannelCount()
        }
    }
    
    // MARK: - Private View API

    private func subtext(for bundle: ChannelBundle) -> String {
        let hasTunerEnabled = bundle.hasVisibleTunerChannels
        var subtext = "\(bundle.bundleChannelCount) channels in bundle"
        subtext = subtext + ((hasTunerEnabled) ? ", (inc. Tuner Channels)." : ".")
        return subtext
    }

    private func reloadIPTVChannelCount() {
        iptvChannelCount = swiftDataController.totalIPChannelCatalogCount()
    }
    
    private func reloadIPTVChannels() {
        guard not(appState.isReloadingIPTV) else { return }
        
        Task.detached(name: "HeckYeahTV.IPTVImporter") {
            let container = await swiftDataController.container
            let importer = IPTVImporter(modelContainer: container)
            do {
                await analytics.log(.iptvRefreshRequested(channelCount: iptvChannelCount, success: true))
                _ = try await importer.load()

                // Re-link orphaned bundle entries to channels that have returned to the catalog.
                try? await SwiftDataBootTasks(container: container).reconnectOrphanedBundleEntries()
            } catch {
                logError("Reload IPTV channels failed.  Error: \(error)")
                await MainActor.run {
                    analytics.log(.iptvRefreshRequested(channelCount: 0, success: false))
                }
            }
            await MainActor.run {
                reloadIPTVChannelCount()

                // Importer saves on a background context, which the view context save observer ignores, so rebuild the guide map explicitly.
                swiftDataController.invalidateChannelBundleMap()
            }
        }
    }
    
    private func reloadTunerDevices() {
        guard not(appState.isReloadingHomeRun) else { return }
        
        Task.detached(name: "HeckYeahTV.HomeRunImporter") {
            let container = await swiftDataController.container
            let importer = HomeRunImporter(modelContainer: container)
            do {
                _ = try await importer.load(targetDevice: nil, shouldFetchGuideData: true)
                
                await importer.deleteOrphanedTunerChannels()

                await MainActor.run {
                    swiftDataController.invalidateTunerLineUp()
                    swiftDataController.invalidateChannelBundleMap()
                    analytics.log(.homeRunRefreshRequested(deviceCount: homeRunProviders.count, success: true))
                }
                
            } catch {
                logError("Reload network tuners failed.  Error: \(error)")
                await MainActor.run {
                    analytics.log(.homeRunRefreshRequested(deviceCount: 0, success: false))
                }
            }
        }
    }
}

//MARK: - Tuner status color

/// Green for Online, red for Offline.  On tvOS the focused row turns white, where bright green and red are hard to read,
/// so the focused row uses darker shades.
private struct TunerStatusColor: ViewModifier {

    let isOffline: Bool

    /// Whether the nearest focusable ancestor (the tuner row's NavigationLink) has focus.
    @Environment(\.isFocused) private var isFocused

    func body(content: Content) -> some View {
        content.foregroundStyle(color)
    }

    private var color: Color {
#if os(tvOS)
        if isFocused {
            return isOffline ? Color(red: 0.75, green: 0.0, blue: 0.0) : Color(red: 0.0, green: 0.5, blue: 0.0)
        }
#endif
        return isOffline ? .red : .green
    }
}

//MARK: - Previews

#Preview("Light Mode") {
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    @Previewable @State var navigationPath: [SettingsDestination] = []
    
    // Override the injected AppStateProvider
    InjectedValues[\.sharedAppState] = appState
    
    // Override the injected SwiftDataController
    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    
    return TVPreviewView() {
        NavigationStack(path: $navigationPath) {
            SettingsView(navigationPath: $navigationPath)
                .modelContext(swiftDataController.viewContext)
        }
    }
    .environment(\.colorScheme, .light)
}

#Preview("Dark Mode") {
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    @Previewable @State var navigationPath: [SettingsDestination] = []
    
    // Override the injected AppStateProvider
    InjectedValues[\.sharedAppState] = appState
    
    // Override the injected SwiftDataController
    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    
    return TVPreviewView() {
        NavigationStack(path: $navigationPath) {
            SettingsView(navigationPath: $navigationPath)
                .modelContext(swiftDataController.viewContext)
        }
    }
    .environment(\.colorScheme, .dark)
}
