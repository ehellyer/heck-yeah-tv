//
//  Heck_Yeah_TVApp.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/18/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData
import FirebaseCore

//------------------------------------------------------------------------------------------------------------------------
//       __    __                      __              __      __                    __              ________  __     __
//      |  \  |  \                    |  \            |  \    /  \                  |  \            |        \|  \   |  \
//      | $$  | $$  ______    _______ | $$   __        \$$\  /  $$______    ______  | $$____         \$$$$$$$$| $$   | $$
//      | $$__| $$ /      \  /       \| $$  /  \        \$$\/  $$/      \  |      \ | $$    \          | $$   | $$   | $$
//      | $$    $$|  $$$$$$\|  $$$$$$$| $$_/  $$         \$$  $$|  $$$$$$\  \$$$$$$\| $$$$$$$\         | $$    \$$\ /  $$
//      | $$$$$$$$| $$    $$| $$      | $$   $$           \$$$$ | $$    $$ /      $$| $$  | $$         | $$     \$$\  $$
//      | $$  | $$| $$$$$$$$| $$_____ | $$$$$$\           | $$  | $$$$$$$$|  $$$$$$$| $$  | $$         | $$      \$$ $$
//      | $$  | $$ \$$     \ \$$     \| $$  \$$\          | $$   \$$     \ \$$    $$| $$  | $$         | $$       \$$$
//       \$$   \$$  \$$$$$$$  \$$$$$$$ \$$   \$$           \$$    \$$$$$$$  \$$$$$$$ \$$   \$$          \$$        \$
//
//------------------------------------------------------------------------------------------------------------------------

/// Creates a function for not (!) for code readability..
let not = (!)

/// Non-breakable space
let nonBreakingSpace = "\u{00a0}"

/// A value in nanoseconds representing 0.01s or 10ms.
///
/// This is the time to sleep before executing a task, providing a small delay for
/// the the task to be cancelled because it was replaced by a similar subsequent
/// programmatically triggered task.
let codeDebounceNanoseconds: UInt64 = 10_000_000 //0.01 seconds

/// A value in nanoseconds representing 0.2s or 200ms.
///
/// This is the time to sleep before executing a task, providing a small delay for
/// the task to be cancelled because it was replaced by a similar subsequent
/// human triggered task. (Such as time between keystrokes when typing, double tapping, etc)
let humanDebounceNanoseconds: UInt64 = 200_000_000 //0.2 seconds

/// A value in nanoseconds representing 15s.
///
/// This is the time without user activity before the app menu (and any screen it is hosting) is
/// automatically dismissed.  (See `MenuInactivityMonitor`)
///
/// Dev note: Keep this above ~4s.  After fast scrolling the guide, focus takes over 1s to return to the visible rows.
let menuAutoDismissNanoseconds: UInt64 = 15_000_000_000 //15 seconds

/// A value in nanoseconds representing 60s.
///
/// `menuAutoDismissNanoseconds`, but while Settings is the selected section.  Settings takes more reading and typing
/// (with the tvOS keyboard, one letter at a time), so it gets longer.
let menuAutoDismissSettingsNanoseconds: UInt64 = 60_000_000_000 //60 seconds

/// A value in nanoseconds representing 120s.
///
/// `menuAutoDismissNanoseconds`, but while the program details carousel is displayed.  Program descriptions take
/// time to read, so they get the longest delay.
let menuAutoDismissProgramDetailsNanoseconds: UInt64 = 120_000_000_000 //2 minutes

/// A GUID that is used as the PK to look up the schema version of the SwiftData schema.
///
/// Dev note: changed 12/29/26 when `ProgramCategory` became an enum, so stores from before that are deleted and rebuilt.
let swiftDataSchemaVersionPK = UUID(uuidString: "3d1f6b2e-8c47-4a9e-b5d0-6e2a91c47f38")!

/// Where it all begins: one window (macOS) or window group (iOS, tvOS), the boot sequence (first import, tuner scan
/// prompt, default channels), and the new tuner prompt.  Always dark mode; the video needs it.
@main
struct Heck_Yeah_TVApp: App {
    
    // Register the legacy app delegate for Firebase initialization.
#if canImport(UIKit)
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
#elseif canImport(AppKit)
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
#endif
    
    
    @Environment(\.scenePhase) private var scenePhase
    @State private var isBootComplete = false
    @State private var bootTask: Task<Void, Never>? = nil
    @State private var isTunerPromptPresented = false
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    
    // Holds the continuation while the tuner-scan alert is displayed.
    // Wrapped in a class so it can be mutated from within the SwiftUI struct.
    @State private var tunerPromptContinuationBox = TunerPromptContinuationBox()
    
    @State private var needsDefaultChannels: Bool = false
    
    var body: some Scene {
#if os(macOS)
        Window("Heck Yeah TV", id: "main") {
            content()
        }
#else
        WindowGroup {
            content()
        }
#endif
    }
    
    private func content() -> some View {
        RootView(isBootComplete: $isBootComplete)
            .preferredColorScheme(.dark) // Using transparency with transparent black requires us to lock into dark theme else text will not be contrasted enough to read.
            .task {
                await performBootSequence()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    bootTask?.cancel()
                } else if isBootComplete {
                    // Back in the foreground.  Apps get resumed for days (looking at you, tvOS), so top up the tuner guide if it's running low,
                    // and the IPTV guide if it's gone stale.
                    Task {
                        await refreshHomeRunGuideIfNeeded()
                    }
                    Task.detached(name: "HYTV-iptv-epg-refresh") {
                        await refreshIPTVGuideIfNeeded()
                    }
                }
            }
            .alert("Scan for HDHomeRun Tuners?", isPresented: $isTunerPromptPresented) {
                Button("Yes, Scan for Tuners") {
                    resumeTunerPromptContinuation(returning: true)
                }
                Button("No Thanks", role: .cancel) {
                    resumeTunerPromptContinuation(returning: false)
                }
            } message: {
                Text("Heck Yeah TV can scan your local network for HDHomeRun tuner devices and include their live TV channels in your guide.\n\nIf you don't know what an HDHomeRun is, or you're sure you don't have one, tap No Thanks - you can always enable this later in Settings.")
            }
            // On iOS the app menu is a fullScreenCover, and covers hog the spotlight, so the cover shows this prompt itself while it's up.  (See MainAppContentView)
            .newTunerPrompt(isActive: isBootComplete && not(isAppMenuCoverPresented))
    }
    
    /// True when the iOS app menu's fullScreenCover is up, sitting on this view's alerts like a cat on a keyboard.
    private var isAppMenuCoverPresented: Bool {
#if os(iOS)
        return appState.showAppMenu
#else
        return false
#endif
    }
    
    private func performBootSequence() async {
        
        // Reset if first launch because the UserDefaults are not sandboxed on MacOS. (This code is inert for other platforms).
        if appState.isFirstLaunch {
            let multilineMessage: NSString = """
            ⚠️ Resetting some appState values on first launch...

            appState.showAppMenu = false
            appState.showProgramDetailCarousel = nil
            appState.scanForTuners = nil
            appState.dateLastHomeRunChannelProgramFetch = nil
            appState.dateLastIPTVChannelFetch = nil
            appState.dateLastIPTVProgramFetch = nil
            UserDefaults.lastLANAuthorizationStatus = .notDetermined
            """

            appState.showAppMenu = false
            appState.showProgramDetailCarousel = nil
            appState.scanForTuners = nil
            appState.dateLastHomeRunChannelProgramFetch = nil
            appState.dateLastIPTVChannelFetch = nil
            appState.dateLastIPTVProgramFetch = nil
            UserDefaults.lastLANAuthorizationStatus = .notDetermined
            
            logDebug(multilineMessage)
        }
        
        
        logDebug("🔔 Ask to scan for tuners, which may prompt for network access.")
        await promptToScanForTunersIfNeeded()
        
        if appState.scanForTuners == true {
            logDebug("🔔 User has chosen to scan for tuners. Requesting local network access.")
            let localNetworkAuthorization = LocalNetworkAuthorization()
            let authorizationStatus = await localNetworkAuthorization.requestAuthorization()
            UserDefaults.lastLANAuthorizationStatus = authorizationStatus
        } else {
            logDebug("🔔 User has chosen not to scan for tuners.")
        }
        
        await startBackgroundBootTasks()
    }
    
    private func promptToScanForTunersIfNeeded() async {
#if !os(tvOS)
        if appState.scanForTuners == nil {
            let wantsToScan = await withCheckedContinuation { continuation in
                tunerPromptContinuationBox.continuation = continuation
                isTunerPromptPresented = true
            }
            appState.scanForTuners = wantsToScan
        }
#else
        // tvOS does not support local network privacy.
        appState.scanForTuners = true
#endif
    }
    
    private func resumeTunerPromptContinuation(returning: Bool) {
        tunerPromptContinuationBox.continuation?.resume(returning: returning)
        tunerPromptContinuationBox.continuation = nil
    }
    
    private func startBackgroundBootTasks() async {
        logDebug("Starting boot tasks on detached thread...")
        bootTask?.cancel()
        bootTask = Task.detached(name: "HYTV-background-bootstrap-tasks", priority: .high) {
            await runPreImportBootTasks()
            
            await withTaskGroup(of: Void.self) { group in
                
                // Determine if we need to block on IPTV fetch
                // If we have no channels at all, we MUST wait for IPTV import to complete
                // Otherwise, we can proceed immediately and refresh in the background
                let hasExistingIPTVChannels = await swiftDataController.hasIPTVChannelsInStore
                if not(hasExistingIPTVChannels) {
                    logDebug("No existing IPTV channels - blocking boot to fetch initial catalog")
                    group.addTask {
                        await importIPTV()
                    }
                } else {
                    logDebug("Loading IPTV channels in the background, without blocking the boot sequence.")
                    Task {
                        await importIPTV()
                    }
                }
                
                group.addTask {
                    await importHDHomeRun()
                }
                
                // Wait for all background tasks to complete
                await group.waitForAll()
            }

            // Run essential boot tasks that must complete before showing UI
            await runPostImportBootTasks()

            await MainActor.run {
                // Complete boot - UI can now be shown
                initializeUIState()
                
                // Update state variable that boot up processes are completed.
                isBootComplete = true
            }
            
            // The channels are in, so fetch the IPTV guide if it's stale.  Doesn't hold up the UI.
            Task.detached(name: "HYTV-iptv-epg-refresh") {
                await refreshIPTVGuideIfNeeded()
            }
        }
    }
    
    private func importIPTV() async {
        logDebug("Import IPTV: Starting IPTV catalog refresh.")
        let container = InjectedValues[\.swiftDataController].container
        let iptvImporter = IPTVImporter(modelContainer: container)
        let _ = try? await iptvImporter.load()
        logDebug("🏁 Import IPTV: Completed IPTV catalog refresh.")
    }
    
    private func importHDHomeRun() async {
        let appState: AppStateProvider = InjectedValues[\.sharedAppState]
        let scanForTuners = appState.scanForTuners ?? false
        
        if scanForTuners && UserDefaults.lastLANAuthorizationStatus == .granted {
            logDebug("Import HDHomeRun: Starting HDHomeRun tuner scan and import.")
            
            let container = InjectedValues[\.swiftDataController].container
            let homeRunImporter = HomeRunImporter(modelContainer: container)
            
            // Fetch the guide when what's stored is running low (or missing), not on a timer.  A timestamp can't tell that a new tuner has no programs yet.
            let shouldFetchGuideData = await homeRunImporter.needsGuideRefresh()
            
            let _ = try? await homeRunImporter.load(targetDevice: nil, shouldFetchGuideData: shouldFetchGuideData)
            
            // After tuner imports or removals, run the channel cleanup.
            await homeRunImporter.deleteOrphanedTunerChannels()
            
            logDebug("🏁 Import HDHomeRun: Completed HDHomeRun tuner scan and import.")
        }
    }

    /// Re-runs the tuner import (probe, lineup and guide) when the stored guide is running low.  Called when the app returns to the foreground.
    private func refreshHomeRunGuideIfNeeded() async {
        let container = InjectedValues[\.swiftDataController].container
        let homeRunImporter = HomeRunImporter(modelContainer: container)
        guard await homeRunImporter.needsGuideRefresh() else { return }
        logDebug("Tuner guide is running low after returning to the foreground.  Refreshing.")
        await importHDHomeRun()
    }

    /// Fetches the IPTV program guide when no fetch has succeeded within `IPTVEPGImporter.refreshInterval`.  Called after boot and
    /// when the app returns to the foreground.  If a load is already running, the importer skips this one.
    private func refreshIPTVGuideIfNeeded() async {
        guard await IPTVEPGImporter.needsRefresh() else { return }
        logDebug("IPTV guide is stale.  Refreshing.")
        let container = InjectedValues[\.swiftDataController].container
        _ = await IPTVEPGImporter(modelContainer: container).load()
    }

    private func runPreImportBootTasks() async {
        logDebug("Pre Import Task: Starting pre import boot tasks")
        let container = InjectedValues[\.swiftDataController].container
        let bootTasks = SwiftDataBootTasks(container: container)
        try? await bootTasks.createIPTVProviderIfNeeded()
        let didCreateDefaultBundle = (try? await bootTasks.createDefaultChannelBundleIfNeeded()) ?? false
        self.needsDefaultChannels = didCreateDefaultBundle
        logDebug("Needs default channels?  \(self.needsDefaultChannels ? "Yes" : "No")")
    }

    private func runPostImportBootTasks() async {
        logDebug("Post Import Task: Starting post import boot tasks")
        let container = InjectedValues[\.swiftDataController].container
        let bootTasks = SwiftDataBootTasks(container: container)
        try? await bootTasks.resetSelectedChannelBundleIdIfMissing()
        try? await bootTasks.reconnectOrphanedBundleEntries()
        logDebug("Adding default channels?  \(self.needsDefaultChannels ? "Yes" : "No")")
        if self.needsDefaultChannels {
            try? await bootTasks.addDefaultChannelsToDefaultBundle()
        }
        logDebug("🏁 Post Import Task: Completed post import boot tasks")
    }
    
    private func initializeUIState() {
        let swiftDataController = InjectedValues[\.swiftDataController]
        swiftDataController.invalidateTunerLineUp()
        swiftDataController.rebuildChannelBundleMapImmediately()
        
        let hasNoChannels = swiftDataController.channelBundleMap.channelIds.isEmpty
        
        if HeckYeahSchema.versionIdentifier == Schema.Version(0, 0, 0) {
            // DB was deleted as part of a hard reset, so clear out some app state to match.
            swiftDataController.selectedChannel = nil
            appState.isPlayerPaused = false
            swiftDataController.cleanupOldRecentlyViewedChannels(maxCount: 0)
        }
        
        // Record this install so the next launch isn't treated as a first launch.
        UserDefaults.markFirstLaunchComplete()
        
        // Always dismiss channel programs carousel
        appState.showProgramDetailCarousel = nil
        
        // Determine if should show menu.
        appState.showAppMenu = hasNoChannels
        
        // If shown, determine default tab.
        appState.selectedTab = (hasNoChannels) ? .settings : .guide
        
        // If there is no current channel selected (as would be for first launch), select the first available channel.
        if swiftDataController.selectedChannel == nil, let channelId = swiftDataController.channelBundleMap.channelIds.first, let channel = swiftDataController.channel(for: channelId) {
            swiftDataController.selectedChannel = channel
        }
        
        logDebug("All bootstrap tasks completed, starting up main UI... ✅")
    }
}

//MARK: - New tuner prompt

/// The one-time "Add its channels to your bundles?" prompt for tuners we've never met before.
///
/// HomeRunImporter saves a first-time tuner with isEnabled = false and drops it in
/// `AppStateProvider.newTunerPromptProviderIds`.  One alert per tuner, single file please:
/// - Add: enables the tuner and invites its whole lineup to every channel bundle.
/// - Not Now: the tuner stays disabled and we never ask again.  No means no.  The user can still enable it in Device Detail and
///   link it in a bundle's provider selection.
struct NewTunerPromptModifier: ViewModifier {
    
    /// False while the hosting view is covered (or the app is still booting), so only one view gets to pop the question.
    let isActive: Bool
    
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    
    /// The tuner the alert is showing right now.  Its own state (not "is anything queued?"), because SwiftUI only presents
    /// an alert when its binding flips to true.  A binding that stays true from one tuner to the next never shows the second alert.
    @State private var presentedProviderId: ChannelProviderId?
    
    func body(content: Content) -> some View {
        content
            .alert("New Tuner Found", isPresented: isPresented, presenting: presentedProvider) { provider in
                Button("Add to Bundles") {
                    swiftDataController.addNewTunerToBundles(provider: provider)
                    dequeue(provider.id)
                }
                Button("Not Now", role: .cancel) {
                    dequeue(provider.id)
                }
            } message: { provider in
                Text("Found \(provider.displayName). Add its channels to your channel bundles?\n\nIf you choose Not Now, the tuner is marked Not Used. You can activate it later in Settings.")
            }
            // Re-runs whenever the queue, the active state, or the shown alert changes, and queues up the next tuner.
            .task(id: PromptTrigger(isActive: isActive,
                                    queuedIds: appState.newTunerPromptProviderIds,
                                    presentedProviderId: presentedProviderId)) {
                await presentNextTunerIfNeeded()
            }
    }
    
    private struct PromptTrigger: Equatable {
        let isActive: Bool
        let queuedIds: [ChannelProviderId]
        let presentedProviderId: ChannelProviderId?
    }
    
    private var presentedProvider: ChannelProvider? {
        guard let presentedProviderId else { return nil }
        return swiftDataController.channelProviders(providerType: .hdHomeRun).first(where: { $0.id == presentedProviderId })
    }
    
    private var isPresented: Binding<Bool> {
        Binding(
            get: { presentedProviderId != nil },
            set: { isShown in
                if not(isShown) { presentedProviderId = nil }   // Dismissed.  The task above takes it from here.
            }
        )
    }
    
    /// Shows the first queued tuner that still exists.  (It may have been deleted before we got to ask.  Rude, but it happens.)
    private func presentNextTunerIfNeeded() async {
        guard isActive, presentedProviderId == nil else { return }
        let queuedIds = appState.newTunerPromptProviderIds
        guard not(queuedIds.isEmpty) else { return }
        
        let tuners = swiftDataController.channelProviders(providerType: .hdHomeRun)
        let knownIds = Set(tuners.map(\.id))
        let staleIds = queuedIds.filter { not(knownIds.contains($0)) }
        if not(staleIds.isEmpty) {
            appState.newTunerPromptProviderIds.removeAll(where: { staleIds.contains($0) })
        }
        guard let nextId = queuedIds.first(where: { knownIds.contains($0) }) else { return }
        
        // Give the previous alert a moment to finish leaving, or the next one won't make its entrance.
        try? await Task.sleep(for: .milliseconds(400))
        guard not(Task.isCancelled) else { return }
        presentedProviderId = nextId
    }
    
    private func dequeue(_ providerId: ChannelProviderId) {
        appState.newTunerPromptProviderIds.removeAll(where: { $0 == providerId })
    }
}

extension View {
    
    /// Pops the one-time new tuner prompt while `isActive` is true.  (See `NewTunerPromptModifier`)
    func newTunerPrompt(isActive: Bool) -> some View {
        modifier(NewTunerPromptModifier(isActive: isActive))
    }
}

/// Reference-type box for a `CheckedContinuation`, allowing it to be held in a SwiftUI `@State`
/// property and mutated from within an immutable struct. Only ever accessed on the main actor.
@MainActor
private final class TunerPromptContinuationBox {
    var continuation: CheckedContinuation<Bool, Never>?
}

extension Heck_Yeah_TVApp {
    
#if DEBUG
    //EJH - Do not include in release compilation.
    //EJH - Rough code for developer only - Not production code.
    func writeMockFiles() {
        let programsDescriptor: FetchDescriptor<ChannelProgram> = ChannelProgramPredicate().fetchDescriptor(sortBy: [SortDescriptor(\.channelId),
                                                                                                                     SortDescriptor(\.startTime)])
        
        let viewContext = InjectedValues[\.swiftDataController].viewContext
        
        let iptvProviderIds = (try? ChannelProvider.providerIds(of: .iptv, in: viewContext)) ?? []
        let channelsDescriptor = ChannelPredicate(providerIds: iptvProviderIds).fetchDescriptorDefaultSort()
        
        let fetchedChannels: [Channel]? = try? viewContext.fetch(channelsDescriptor)
        let fetchedPrograms: [ChannelProgram]? = try? viewContext.fetch(programsDescriptor)
        
        let channelsJSON = try? fetchedChannels?.toJSONString()
        let programsJSON = try? fetchedPrograms?.toJSONString()
        
        let rootURL = AppKeys.Application.appFileStoreRootURL
        let channelsURL = rootURL.appendingPathComponent("MockChannels", isDirectory: false).appendingPathExtension("json")
        let channelProgramsURL = rootURL.appendingPathComponent("MockChannelPrograms", isDirectory: false).appendingPathExtension("json")
        
        try? channelsJSON?.write(to: channelsURL, atomically: true, encoding: .utf8)
        try? programsJSON?.write(to: channelProgramsURL, atomically: true, encoding: .utf8)
    }
    
    func writeDefaultChannelsFile() {
        let viewContext = InjectedValues[\.swiftDataController].viewContext
        //Note to future Ed: Assumes only one ChannelBundle of BundleEntries.
        let fetchDescriptor: FetchDescriptor<BundleEntry> = BundleEntryPredicate(hasChannel: true).fetchDescriptorDefaultSort()
        let bundleEntries: [BundleEntry] = try! viewContext.fetch(fetchDescriptor)
        let channelIds = bundleEntries.filter({ $0.channel?.isIPTV == true }).map { $0.channel!.id }
        
        let jsonData = try! JSONEncoder().encode(channelIds)
        
        let rootURL = AppKeys.Application.appFileStoreRootURL
        let channelsURL = rootURL.appendingPathComponent("DefaultChannels", isDirectory: false).appendingPathExtension("json")
        logDebug(channelsURL.path(percentEncoded: false))
        
        try? jsonData.write(to: channelsURL)
    }
#endif
}
