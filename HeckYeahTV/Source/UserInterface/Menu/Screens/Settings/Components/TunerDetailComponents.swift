//
//  TunerDetailComponents.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/7/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

// The pieces of Tuner Details, shared by every platform.  The sections go in a List; the summary sits beside it on tvOS.

// MARK: - Summary

/// The tuner at a glance: name, Online/Offline, model and counts, and the Refresh button.
struct TunerSummaryView: View {

    let provider: ChannelProvider

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    var body: some View {
        let device = provider.homeRunDevice
        let tint: SettingsTint = provider.isOffline ? .offline : .online

        VStack(spacing: 16) {
            Image(systemName: provider.isOffline ? "antenna.radiowaves.left.and.right.slash" : "antenna.radiowaves.left.and.right")
                .font(.system(size: 80))
                .foregroundStyle(tint.color(isFocused: false))
                .frame(width: 200, height: 200)
                .background(RoundedRectangle(cornerRadius: 40).fill(.white.opacity(0.08)))

            Text(provider.displayName)
                .font(.title2)
                .bold()
                .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                TunerStatusText(isOffline: provider.isOffline)
                if not(provider.isEnabled) {
                    Text("·")
                    Text("Turned Off")
                        .foregroundStyle(.secondary)
                }
            }

            VStack(spacing: 4) {
                if let model = device?.modelNumber, not(model.isEmpty) {
                    Text(model)
                }
                Text("\(device?.tunerCount ?? 0) tuners · \(swiftDataController.channelCountFor(providerId: provider.id)) channels")
            }
            .font(.callout)
            .foregroundStyle(.secondary)

            TunerRefreshButton(provider: provider)
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
    }
}

/// The tuner at a glance in one row: icon, name, Online/Offline, model and counts.  The top of Tuner Details on iOS
/// and macOS, where there's no room for `TunerSummaryView`.
struct TunerStatusHeader: View {

    let provider: ChannelProvider

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    var body: some View {
        let device = provider.homeRunDevice
        HStack(spacing: 16) {
            Image(systemName: provider.isOffline ? "antenna.radiowaves.left.and.right.slash" : "antenna.radiowaves.left.and.right")
                .font(.largeTitle)
                .foregroundStyle((provider.isOffline ? SettingsTint.offline : .online).color(isFocused: false))

            VStack(alignment: .leading, spacing: 4) {
                Text(provider.displayName)
                    .font(.headline)
                HStack(spacing: 6) {
                    TunerStatusText(isOffline: provider.isOffline)
                    if let model = device?.modelNumber, not(model.isEmpty) {
                        Text("· \(model)")
                            .foregroundStyle(.secondary)
                    }
                    if not(provider.isEnabled) {
                        Text("· Turned Off")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
                Text("\(device?.tunerCount ?? 0) tuners · \(swiftDataController.channelCountFor(providerId: provider.id)) channels")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Refresh: reloads this tuner's lineup and guide.  Shows a spinner while any tuner refresh is running.
struct TunerRefreshButton: View {

    let provider: ChannelProvider

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]

    var body: some View {
        Button(action: refresh) {
            HStack(spacing: 12) {
                if appState.isReloadingHomeRun {
                    ProgressView()
                } else {
                    Image(systemName: "arrow.clockwise")
                }
                Text(appState.isReloadingHomeRun ? "Refreshing…" : "Refresh")
            }
        }
        .disabled(appState.isReloadingHomeRun)
    }

    private func refresh() {
        guard not(appState.isReloadingHomeRun), let target = provider.homeRunDevice?.homeRunDiscovery else { return }
        let container = swiftDataController.container
        Task {
            let importer = HomeRunImporter(modelContainer: container)
            _ = try? await importer.load(targetDevice: target, shouldFetchGuideData: true)
        }
    }
}

// MARK: - Use This Tuner

/// Use This Tuner, for every bundle.  For a tuner that duplicates another one's channels.
struct UseTunerSection: View {

    let provider: ChannelProvider

    /// Lets the screen give the switch the initial focus.
    var isFocused: FocusState<Bool>.Binding

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    var body: some View {
        Section {
            Toggle(isOn: Binding(
                get: { provider.isEnabled },
                // Through the controller, so the save and the tuner_toggled analytics happen in one place.
                set: { _ in swiftDataController.toggleProviderChannelLineupInclusion(provider: provider) }
            )) {
                SettingsRowLabel("Use This Tuner", systemImage: "power")
            }
            .focused(isFocused)
        } header: {
            Text("Tuner")
        } footer: {
            Text("Turn off a tuner whose channels duplicate another tuner. It stays known, so it isn't offered as a new tuner again.")
        }
        .onChange(of: provider.isEnabled) {
            swiftDataController.invalidateTunerLineUp()
        }
    }
}

// MARK: - Details

/// Model, ID, firmware and address.  Read only.
struct TunerDetailsSection: View {

    let provider: ChannelProvider

    var body: some View {
        let device = provider.homeRunDevice
        Section("Details") {
            LabeledContent("Model", value: device?.modelNumber ?? "")
            LabeledContent("Device ID", value: device?.deviceId ?? "")
            LabeledContent("Firmware", value: device?.firmwareName ?? "")
            LabeledContent("Firmware Version", value: device?.firmwareVersion ?? "")
            LabeledContent("Address", value: provider.sourceURL.absoluteString)
        }
    }
}

// MARK: - Forget

/// Forget Tuner, only while it's offline.  Asks first.  If it's found again it's treated as a new tuner.
struct ForgetTunerSection: View {

    let provider: ChannelProvider

    @Environment(\.dismiss) private var dismiss
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var isConfirming = false

    var body: some View {
        if provider.isOffline {
            Section {
                Button(role: .destructive) {
                    isConfirming = true
                } label: {
                    SettingsRowLabel("Forget Tuner", systemImage: "trash", tint: .destructive)
                }
            }
            .confirmationDialog("Forget \"\(provider.displayName)\"?", isPresented: $isConfirming, titleVisibility: .visible) {
                Button("Forget Tuner", role: .destructive, action: forget)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This can't be undone. This tuner and its channels will be removed from your channel bundles. If it's found on your network again, it will be treated as a new tuner.")
            }
        }
    }

    private func forget() {
        // Leave first, then delete, so the departing view doesn't read a provider that's already gone.
        dismiss()
        swiftDataController.delete(channelProvider: provider)
    }
}
