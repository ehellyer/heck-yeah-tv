//
//  BundleEditorComponents.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/7/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

// The pieces of the bundle editor, shared by every platform.  The sections go in a List; the summary sits beside it
// on tvOS.  Top to bottom in the order you'd use them: name, sources, channels, delete.

// MARK: - Name rules

/// The rules for a bundle name, shared by New Bundle and the bundle editor.
enum BundleNameRule {

    /// Long enough for any sensible name, short enough to fit on a guide row.
    static let maxLength = 40

    /// Why `name` can't be used, or `nil` if it can.  Names are compared trimmed and ignoring case.
    ///
    /// - Parameters:
    ///   - name: The name as typed.
    ///   - bundleId: The bundle being renamed, so keeping its own name isn't a duplicate.  `nil` for a new bundle.
    ///   - bundles: Every bundle.
    static func problem(with name: String, renaming bundleId: ChannelBundleId? = nil, among bundles: [ChannelBundle]) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "A bundle needs a name."
        }
        let isTaken = bundles.contains { bundle in
            bundle.id != bundleId && bundle.name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(trimmed) == .orderedSame
        }
        if isTaken {
            return "There's already a bundle called \"\(trimmed)\"."
        }
        return nil
    }
}

// MARK: - Summary

/// The bundle at a glance: its name, whether it's being watched, and how many channels it has from each kind of source.
struct BundleSummaryView: View {

    let bundle: ChannelBundle

    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]

    // Read so the counts refresh when the bundle's sources change.
    @Query private var providerAssociations: [ChannelBundleProvider]

    var body: some View {
        let isWatching = bundle.id == appState.selectedChannelBundleId
        let internet = bundle.visibleChannelCount(providerType: .iptv)
        let antenna = bundle.visibleChannelCount(providerType: .hdHomeRun)

        VStack(spacing: 16) {
            Image(systemName: SettingsSection.bundles.systemImage)
                .font(.system(size: 80))
                .foregroundStyle(.blue)
                .frame(width: 200, height: 200)
                .background(RoundedRectangle(cornerRadius: 40).fill(.white.opacity(0.08)))

            Text(bundle.name)
                .font(.title2)
                .bold()
                .multilineTextAlignment(.center)

            Text(isWatching ? "Watching · \(bundle.bundleChannelCount) channels" : "\(bundle.bundleChannelCount) channels")
                .foregroundStyle(isWatching ? SettingsTint.online.color(isFocused: false) : .secondary)

            VStack(spacing: 4) {
                if internet > 0 { Text("\(internet) Internet TV channels") }
                if antenna > 0 { Text("\(antenna) Antenna channels") }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Bundle (name, watch)

/// The bundle's name, edited in place, and the button to watch it.
struct BundleNameSection: View {

    @Bindable var bundle: ChannelBundle

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @Injected(\.analytics) private var analytics

    @Query private var channelBundles: [ChannelBundle]

    @State private var nameBuffer = ""
    /// Why the last name typed was refused, shown under the field.
    @State private var rejection: String?

    var body: some View {
        Section {
            HStack(spacing: SettingsStyle.iconSpacing) {
                SettingsRowLabel("Name", systemImage: "character.cursor.ibeam")
                Spacer()
                TextField("Bundle Name", text: $nameBuffer)
                    // The row already says Name.  (A macOS form would show the field's own label too.)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .submitLabel(.done)
                    .onSubmit(commitName)
            }

            let isWatching = bundle.id == appState.selectedChannelBundleId
            Button {
                appState.selectedChannelBundleId = bundle.id
                analytics.log(.bundleSwitched(bundleName: bundle.name, channelCount: bundle.bundleChannelCount))
            } label: {
                HStack {
                    SettingsRowLabel("Watch This Bundle", systemImage: "play.fill")
                    Spacer()
                    if isWatching {
                        Text("Watching")
                            .foregroundStyle(SettingsTint.online.color(isFocused: false))
                    }
                }
            }
            .disabled(isWatching)
        } header: {
            Text("Bundle")
        } footer: {
            if let rejection {
                Text("\(rejection) The old name was kept.")
            }
        }
        .onAppear {
            nameBuffer = bundle.name
        }
        .onChange(of: nameBuffer) { _, newValue in
            if newValue.count > BundleNameRule.maxLength {
                nameBuffer = String(newValue.prefix(BundleNameRule.maxLength))
            }
        }
        // Done isn't the only way out of editing (Back, or tapping elsewhere on iOS), so save on the way out too.
        .onDisappear(perform: commitName)
    }

    /// Saves the name if it's allowed (see `BundleNameRule`).  Otherwise the old one is put back and the reason shown.
    private func commitName() {
        let trimmed = nameBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = BundleNameRule.problem(with: trimmed, renaming: bundle.id, among: channelBundles) {
            nameBuffer = bundle.name
            rejection = problem
            return
        }
        rejection = nil
        nameBuffer = trimmed
        guard trimmed != bundle.name else { return }
        bundle.name = trimmed
        try? swiftDataController.viewContext.saveChangesIfNeeded()
    }
}

// MARK: - Sources

/// One switch per source, for this bundle only.  A tuner brings its whole lineup; Internet TV brings the channels chosen below.
///
/// Turning a source off only hides its channels in this bundle; the choices and favorites are kept for when it's turned back on.
struct BundleSourcesSection: View {

    let bundle: ChannelBundle

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @Injected(\.analytics) private var analytics

    @Query(sort: \ChannelProvider.name)
    private var channelProviders: [ChannelProvider]

    // Read so the switches refresh when a link changes.
    @Query private var providerAssociations: [ChannelBundleProvider]

    /// Tuners first, then Internet TV.  Turned-off sources aren't offered.
    private var sources: [ChannelProvider] {
        channelProviders
            .filter { $0.isEnabled }
            .sorted { ($0.providerType == .hdHomeRun ? 0 : 1) < ($1.providerType == .hdHomeRun ? 0 : 1) }
    }

    var body: some View {
        Section {
            if sources.isEmpty {
                Text("There are no sources turned on.")
                    .foregroundStyle(.secondary)
            }
            ForEach(sources) { provider in
                Toggle(isOn: Binding(
                    get: { bundle.isAssociated(with: provider) },
                    set: { setSource(provider, isIncluded: $0) }
                )) {
                    SettingsRowLabel(provider.providerType == .iptv ? SettingsSection.internetTV.title : provider.displayName,
                                     systemImage: provider.providerType == .iptv ? SettingsSection.internetTV.systemImage : SettingsSection.tuners.systemImage,
                                     tint: provider.providerType == .iptv ? .accent : .online,
                                     subtitle: subtitle(for: provider))
                }
            }
        } header: {
            Text("Sources")
        } footer: {
            Text("Turned-off tuners and Internet TV aren't listed. Turn them on in Settings.")
        }
    }

    private func subtitle(for provider: ChannelProvider) -> String {
        switch provider.providerType {
            case .hdHomeRun: return "Whole lineup · \(swiftDataController.channelCountFor(providerId: provider.id)) channels"
            case .iptv: return "Channels you choose"
        }
    }

    private func setSource(_ provider: ChannelProvider, isIncluded: Bool) {
        if isIncluded {
            swiftDataController.addProviderToBundle(provider: provider, bundle: bundle)
        } else {
            swiftDataController.removeProviderFromBundle(provider: provider, bundle: bundle)
        }
        // Adds a newly linked tuner's lineup to the bundle.
        swiftDataController.invalidateTunerLineUp()
        analytics.log(.bundleSourceToggled(providerType: provider.providerType, isIncluded: isIncluded))
    }
}

// MARK: - Channels

/// The way into Choose Channels, with how many Internet TV channels are chosen.
struct BundleChannelsSection: View {

    let bundle: ChannelBundle

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    // Read so the row refreshes when sources change or channels are chosen.
    @Query private var providerAssociations: [ChannelBundleProvider]
    @Query private var bundleEntries: [BundleEntry]

    private var hasInternetTV: Bool {
        bundle.providerAssociations.contains(where: { $0.provider.providerType == .iptv })
    }

    var body: some View {
        Section {
            NavigationLink(value: SettingsDestination.channelPicker(bundleId: bundle.id)) {
                HStack {
                    SettingsRowLabel("Choose Internet TV Channels",
                                     systemImage: "tv",
                                     subtitle: "Filter by country, category or name")
                    Spacer()
                    Text("\(swiftDataController.channelCountFor(bundleId: bundle.id)) chosen")
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(not(hasInternetTV))
        } header: {
            Text("Channels")
        } footer: {
            if not(hasInternetTV) {
                Text("Turn on Internet TV in Sources to choose its channels.")
            }
        }
    }
}

// MARK: - Delete

/// Delete Bundle, last and in red, and only when there's another bundle to fall back on.  Asks first.
struct DeleteBundleSection: View {

    let bundle: ChannelBundle
    @Binding var navigationPath: [SettingsDestination]

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @Injected(\.analytics) private var analytics

    @Query private var channelBundles: [ChannelBundle]

    @State private var isConfirming = false

    var body: some View {
        if channelBundles.count > 1 {
            Section {
                Button(role: .destructive) {
                    isConfirming = true
                } label: {
                    SettingsRowLabel("Delete Bundle", systemImage: "trash", tint: .destructive)
                }
            }
            .confirmationDialog("Delete \"\(bundle.name)\"?", isPresented: $isConfirming, titleVisibility: .visible) {
                Button("Delete Bundle", role: .destructive, action: deleteBundle)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This can't be undone. The bundle and its channel choices and favorites will be removed.")
            }
        }
    }

    private func deleteBundle() {
        analytics.log(.bundleDeleted(bundleName: bundle.name, channelCount: bundle.bundleChannelCount))
        let wasWatching = bundle.id == appState.selectedChannelBundleId

        // Leave first, so the departing screens don't read a bundle that's already gone.
        navigationPath.removeAll()
        swiftDataController.viewContext.delete(bundle)
        try? swiftDataController.viewContext.saveChangesIfNeeded()

        // Watching the deleted bundle?  Switch to the first one left.
        if wasWatching, let first = swiftDataController.channelBundles().first {
            appState.selectedChannelBundleId = first.id
        }
    }
}
