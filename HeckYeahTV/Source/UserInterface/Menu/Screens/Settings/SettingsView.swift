//
//  SettingsView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/21/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

// MARK: - Sections

/// The parts of Settings.  On tvOS they're the list on the left of the split; each one's contents show on the right.
enum SettingsSection: String, CaseIterable, Identifiable {
    case bundles
    case internetTV
    case tuners
    case about

    var id: Self { self }

    var title: String {
        switch self {
            case .bundles: return "Channel Bundles"
            case .internetTV: return "Internet TV"
            case .tuners: return "Tuners"
            case .about: return "About"
        }
    }

    var systemImage: String {
        switch self {
            case .bundles: return "square.stack.3d.up"
            case .internetTV: return "globe"
            case .tuners: return "antenna.radiowaves.left.and.right"
            case .about: return "info.circle"
        }
    }
}

#if os(iOS)
// MARK: - Settings root (iOS)

/// The Settings root on iOS: every section in one list.  tvOS uses the split and macOS the sidebar (SettingsContainerView).
struct SettingsView: View {

    @Binding var navigationPath: [SettingsDestination]

    var body: some View {
        List {
            NowWatchingSection()
            BundleListSection(navigationPath: $navigationPath)

            Section("Channel Sources") {
                NavigationLink {
                    List {
                        InternetTVSettingsContent()
                    }
                    .settingsNavigationTitle("Internet TV")
                    .trackScreen(.internetTV)
                } label: {
                    InternetTVRowLabel()
                }
                TunerRows()
            }

            Section {
                NavigationLink {
                    List {
                        AboutSettingsContent()
                    }
                    .settingsNavigationTitle("About")
                    .trackScreen(.about)
                } label: {
                    SettingsRowLabel("About Heck Yeah TV", systemImage: SettingsSection.about.systemImage, tint: .muted)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .settingsDestinations(navigationPath: $navigationPath)
        .trackScreen(.settings)
    }
}
#endif

// MARK: - Destinations

extension View {

    /// The screens pushed by value from Settings: adding a bundle, and editing one.
    func settingsDestinations(navigationPath: Binding<[SettingsDestination]>) -> some View {
        navigationDestination(for: SettingsDestination.self) { destination in
            SettingsDestinationView(destination: destination, navigationPath: navigationPath)
        }
    }
}

private struct SettingsDestinationView: View {

    let destination: SettingsDestination
    @Binding var navigationPath: [SettingsDestination]

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    var body: some View {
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
                if let bundle = swiftDataController.channelBundle(for: bundleId) {
                    BundleEditorScreen(navigationPath: $navigationPath, bundle: bundle)
                }
            case .channelPicker(let bundleId):
                if let bundle = swiftDataController.channelBundle(for: bundleId) {
                    ChannelPickerScreen(bundle: bundle)
                }
        }
    }
}

// MARK: - Now Watching

/// The bundle the guide is showing, with a menu to switch to another one.
struct NowWatchingSection: View {

    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @Injected(\.analytics) private var analytics

    @Query(sort: \ChannelBundle.name)
    private var channelBundles: [ChannelBundle]

    private var selectedBundle: ChannelBundle? {
        channelBundles.first(where: { $0.id == appState.selectedChannelBundleId })
    }

    var body: some View {
        Section("Now Watching") {
            if channelBundles.count > 1 {
                Menu {
                    ForEach(channelBundles) { bundle in
                        Button {
                            appState.selectedChannelBundleId = bundle.id
                            analytics.log(.bundleSwitched(bundleName: bundle.name, channelCount: bundle.bundleChannelCount))
                        } label: {
                            if bundle.id == appState.selectedChannelBundleId {
                                Label(bundle.name, systemImage: "checkmark")
                            } else {
                                Text(bundle.name)
                            }
                        }
                    }
                } label: {
                    HStack {
                        selectedBundleLabel
                        Spacer()
#if os(macOS)
                        Image(systemName: "chevron.down")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
#else
                        Text("Change")
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.up.chevron.down")
                            .foregroundStyle(.secondary)
#endif
                    }
                    .foregroundStyle(.primary)
                    .contentShape(Rectangle())
                }
                .nowWatchingMenuStyle()
            } else {
                // Nothing to switch to, so just say what's on.
                selectedBundleLabel
            }
        }
    }

    private var selectedBundleLabel: some View {
        SettingsRowLabel(selectedBundle?.name ?? "No Bundle",
                         systemImage: "play.fill",
                         subtitle: "\(selectedBundle?.bundleChannelCount ?? 0) channels")
    }
}

private extension View {

    /// On macOS, the Now Watching menu is drawn as a plain button in a rounded box that fits its two-line label.  (The
    /// standard macOS menu bezel is one control high, so the name and channel count spilled out of it.)
    func nowWatchingMenuStyle() -> some View {
#if os(macOS)
        menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.quinary, in: RoundedRectangle(cornerRadius: 8))
#else
        self
#endif
    }
}

// MARK: - Channel Bundles

/// Every bundle, each opening the bundle editor, and a button to make a new one.
struct BundleListSection: View {

    @Binding var navigationPath: [SettingsDestination]

    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]

    @Query(sort: \ChannelBundle.name)
    private var channelBundles: [ChannelBundle]

    // Read so the counts refresh when a bundle's providers change.
    @Query
    private var providerAssociations: [ChannelBundleProvider]

    var body: some View {
        Section("Channel Bundles") {
            ForEach(channelBundles) { bundle in
                NavigationLink(value: SettingsDestination.bundleDetail(bundleId: bundle.id)) {
                    SettingsRowLabel(bundle.name,
                                     systemImage: SettingsSection.bundles.systemImage,
                                     badge: bundle.id == appState.selectedChannelBundleId ? "WATCHING" : nil,
                                     subtitle: summary(for: bundle))
                }
            }

            Button {
                navigationPath.append(.addBundle)
            } label: {
                SettingsRowLabel("New Bundle", systemImage: "plus.circle.fill")
            }
        }
    }

    /// What's in the bundle, by source.  For example "98 Internet · 44 Antenna".
    private func summary(for bundle: ChannelBundle) -> String {
        let internet = bundle.visibleChannelCount(providerType: .iptv)
        let antenna = bundle.visibleChannelCount(providerType: .hdHomeRun)
        var parts: [String] = []
        if internet > 0 { parts.append("\(internet) Internet") }
        if antenna > 0 { parts.append("\(antenna) Antenna") }
        return parts.isEmpty ? "No channels yet" : parts.joined(separator: " · ")
    }
}

// MARK: - Internet TV

#if os(iOS)
/// The Internet TV row on the iOS Settings root.
struct InternetTVRowLabel: View {

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    @Query(sort: \ChannelProvider.name)
    private var channelProviders: [ChannelProvider]

    var body: some View {
        let provider = channelProviders.first(where: { $0.providerType == .iptv })
        SettingsRowLabel(SettingsSection.internetTV.title, systemImage: SettingsSection.internetTV.systemImage) {
            if let provider, not(provider.isEnabled) {
                Text("Turned Off")
            } else {
                Text("\(swiftDataController.totalIPChannelCatalogCount().formatted()) channels")
            }
        }
    }
}
#endif

/// Use Internet TV, refreshing the channel catalog, and a few facts about it.
struct InternetTVSettingsContent: View {

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @Injected(\.analytics) private var analytics

    @Query(sort: \ChannelProvider.name)
    private var channelProviders: [ChannelProvider]

    @State private var channelCount = 0
    @State private var countryCount = 0
    @State private var categoryCount = 0

    /// There's only ever one Internet TV source.
    private var provider: ChannelProvider? {
        channelProviders.first(where: { $0.providerType == .iptv })
    }

    var body: some View {
        Group {
            if let provider {
                Section {
                    Toggle(isOn: Binding(
                        get: { provider.isEnabled },
                        // Through the controller, so the save and the internet_tv_toggled analytics happen in one place.
                        set: { _ in swiftDataController.toggleProviderChannelLineupInclusion(provider: provider) }
                    )) {
                        SettingsRowLabel("Use Internet TV", systemImage: "power")
                    }
                } footer: {
                    Text("Turning off Internet TV removes its channels from the guide. Your bundle choices are kept and come back when you turn it on again.")
                }

                Section {
                    Button(action: refreshCatalog) {
                        SettingsRowLabel("Refresh Channel Catalog", systemImage: "arrow.clockwise", isBusy: appState.isReloadingIPTV) {
                            if let lastRefreshed = provider.lastRefreshed {
                                Text("Last updated \(lastRefreshed, format: .relative(presentation: .named))")
                            } else {
                                Text("Not loaded yet")
                            }
                        }
                    }
                    .disabled(appState.isReloadingIPTV)
                } header: {
                    Text("Catalog")
                } footer: {
                    if appState.isReloadingIPTV {
                        Text("Refreshing the channel catalog. This can take up to a minute.")
                    }
                }

                Section("Details") {
                    LabeledContent("Channels", value: channelCount.formatted())
                    LabeledContent("Countries", value: countryCount.formatted())
                    LabeledContent("Categories", value: categoryCount.formatted())
                    LabeledContent("Data Source", value: "iptv-org")
                }
            } else {
                Section {
                    Text("The Internet TV channel catalog hasn't been loaded yet.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .onAppear(perform: loadCounts)
        .onChange(of: appState.isReloadingIPTV) { _, isReloading in
            if not(isReloading) {
                loadCounts()
            }
        }
    }

    private func loadCounts() {
        channelCount = swiftDataController.totalIPChannelCatalogCount()
        countryCount = swiftDataController.countries().count
        categoryCount = swiftDataController.programCategories().count
    }

    private func refreshCatalog() {
        guard not(appState.isReloadingIPTV) else { return }
        let channelCount = self.channelCount

        Task.detached(name: "HeckYeahTV.IPTVImporter") {
            let container = await swiftDataController.container
            let importer = IPTVImporter(modelContainer: container)
            do {
                await analytics.log(.iptvRefreshRequested(channelCount: channelCount, success: true))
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
                // Importer saves on a background context, which the view context save observer ignores, so rebuild the guide map explicitly.
                swiftDataController.invalidateChannelBundleMap()
            }
        }
    }
}

// MARK: - Tuners

/// The HDHomeRun tuners, each opening its details, and a button to scan the network for more.
struct TunerRows: View {

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    @Query(sort: \ChannelProvider.name)
    private var channelProviders: [ChannelProvider]

    private var tuners: [ChannelProvider] {
        channelProviders.filter { $0.providerType == .hdHomeRun }
    }

    var body: some View {
        if tuners.isEmpty {
            SettingsRowLabel("No tuners found", systemImage: "antenna.radiowaves.left.and.right.slash", tint: .muted)
        }

        ForEach(tuners) { tuner in
            NavigationLink {
                TunerDetailScreen(provider: tuner)
            } label: {
                SettingsRowLabel(tuner.displayName,
                                 systemImage: tuner.isOffline ? "antenna.radiowaves.left.and.right.slash" : "antenna.radiowaves.left.and.right",
                                 tint: tuner.isOffline ? .offline : .online) {
                    HStack(spacing: 8) {
                        if not(tuner.isOffline) {
                            Text("\(swiftDataController.channelCountFor(providerId: tuner.id)) channels")
                            Text("·")
                        }
                        TunerStatusText(isOffline: tuner.isOffline)
                        // Turned off by the user (or 'Not Now' on the new tuner prompt).
                        if not(tuner.isEnabled) {
                            Text("·")
                            Text("Turned Off")
                        }
                    }
                }
            }
            .settingsLinkRow()
        }

        ScanForTunersButton()
    }
}

/// Scan Network for Tuners.  Looks for tuners, refreshes their lineups and guides, and offers any new ones.
struct ScanForTunersButton: View {

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @Injected(\.analytics) private var analytics

    var body: some View {
        Button(action: scanForTuners) {
            SettingsRowLabel(appState.isReloadingHomeRun ? "Scanning for Tuners…" : "Scan Network for Tuners",
                             systemImage: "magnifyingglass",
                             isBusy: appState.isReloadingHomeRun)
        }
        .disabled(appState.isReloadingHomeRun)
    }

    private func scanForTuners() {
        guard not(appState.isReloadingHomeRun) else { return }
        let tunerCount = swiftDataController.channelProviders(providerType: .hdHomeRun).count

        Task.detached(name: "HeckYeahTV.HomeRunImporter") {
            let container = await swiftDataController.container
            let importer = HomeRunImporter(modelContainer: container)
            do {
                _ = try await importer.load(targetDevice: nil, shouldFetchGuideData: true)

                await importer.deleteOrphanedTunerChannels()

                await MainActor.run {
                    swiftDataController.invalidateTunerLineUp()
                    swiftDataController.invalidateChannelBundleMap()
                    analytics.log(.homeRunRefreshRequested(deviceCount: tunerCount, success: true))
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

//MARK: - Previews

#if os(iOS)
#Preview("Settings") {
    @Previewable @State var navigationPath: [SettingsDestination] = []
    
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    
    return TVPreviewView() {
        NavigationStack(path: $navigationPath) {
            SettingsView(navigationPath: $navigationPath)
                .modelContext(swiftDataController.viewContext)
        }
    }
}
#endif
