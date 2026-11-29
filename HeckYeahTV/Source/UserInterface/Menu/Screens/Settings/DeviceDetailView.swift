//
//  DeviceDetailView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 2/20/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

fileprivate let leadingPadding: CGFloat = 8

struct DeviceDetailView: View {
    
    let provider: ChannelProvider
    
    /// The HDHomeRun specific attributes of the provider.
    private var device: HomeRunDevice? {
        provider.homeRunDevice
    }
    
    @Environment(\.dismiss) private var dismiss
    @State private var showingDeleteConfirmation = false
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]

    var body: some View {
        ScrollView {

            VStack(alignment: .leading, spacing: 8) {
                
                // MARK: - Settings Section
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        if provider.isOffline {
                            Button(role: .destructive, action: {
                                showingDeleteConfirmation = true
                            }) {
                                HStack(spacing: 10) {
                                    Image(systemName: "trash")
                                        .foregroundStyle(.red)
                                    Text("Delete Tuner")
                                }
                                .foregroundStyle(.primary)
                            }
                            .buttonStyle(.glass)
                        }
                        
                        Button(action: {
                            provider.isEnabled.toggle()
                        }) {
                            
                            if provider.isEnabled {
                                HStack(spacing: 10) {
                                    Image(systemName: "power")
                                        .foregroundStyle(.blue)
                                    Text("Deactivate")
                                }
                            } else {
                                HStack(spacing: 10) {
                                    Image(systemName: "power")
                                        .foregroundStyle(.gray)
                                    Text("Activate")
                                }
                            }
                            
                        }
                        .buttonStyle(.glass)
                    }
                    .foregroundStyle(.primary)

                } header: {
                    SectionHeader("Settings")
                } footer: {
                    Text("Activated tuners can have their channels included in any channel bundle.  Edit a channel bundle to include/exclude this tuner's channels.")
                        .font(.caption)
                        .foregroundStyle(.white)
                }
#if os(tvOS)
                .padding(.leading, leadingPadding)
#endif
                
                // MARK: - Tuner Info Section
                FocusableSection {
                    SectionHeader("Tuner Information")
                } content: {
                    DetailRow(label: "Name", value: provider.displayName)
                    DetailRow(label: "Model", value: device?.modelNumber ?? "")
                    DetailRow(label: "Device ID", value: device?.deviceId ?? "")
                    VStack(alignment: .leading, spacing: 20) {
                        StatusRow(label: "Status", isOffline: provider.isOffline)
                        
                    }
                }
                
                // MARK: - Firmware Section
                FocusableSection {
                    SectionHeader("Firmware")
                } content: {
                    DetailRow(label: "Firmware Name", value: device?.firmwareName ?? "")
                    DetailRow(label: "Version", value: device?.firmwareVersion ?? "")
                }
                
                // MARK: - Network Section
                FocusableSection {
                    SectionHeader("Network")
                } content: {
                    DetailRow(label: "Base URL", value: provider.sourceURL.absoluteString)
                }
                
                // MARK: - Tuners Section
                FocusableSection {
                    SectionHeader("Tuners")
                } content: {
                    DetailRow(label: "Tuner Count", value: "\(device?.tunerCount ?? 0)")
                    let channelCount = swiftDataController.channelCountFor(providerId: provider.id)
                    DetailRow(label: "Channel Count", value: "\(channelCount)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            
        }
        .contentMargins(10, for: .scrollContent)
#if os(tvOS)
        .clipped()
        .focusSection()
#endif
        .navigationTitle("Tuner Details")
#if !os(tvOS)
        .scrollContentBackground(.hidden)
#endif

#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .background(.clear)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button(action: refreshDevice) {
                    if appState.isReloadingHomeRun {
                        ProgressView()
                            .frame(width: 20, height: 20)
                            .foregroundStyle(Color.gray)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .foregroundStyle(.blue)
                    }
                }
                .buttonStyle(.glass)
                .disabled(appState.isReloadingHomeRun)
            }
        }
        .onChange(of: provider.isEnabled) {
            swiftDataController.invalidateTunerLineUp()
        }
        .confirmationDialog(
            "Delete '\(provider.displayName)'?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Tuner", role: .destructive) {
                deleteHomeRunDevice()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This action cannot be undone. This tuner and its channels will be removed from your channel bundles. If it's found on your network again, it will be treated as a new tuner.")
        }
    }

    
    // MARK: - Actions
    
    private func refreshDevice() {
        guard not(appState.isReloadingHomeRun) else { return }
        
        Task {
            let container = swiftDataController.container
            let importer = HomeRunImporter(modelContainer: container)
            guard let target = device?.homeRunDiscovery else { return }
            let _ = try? await importer.load(targetDevice: target, shouldFetchGuideData: true)
        }
    }
    
    private func deleteHomeRunDevice() {
        // Deleting the provider takes its HomeRunDevice detail and bundle associations with it.  Its channels are only linked by providerId,
        // so they stay (hidden, since the bundle links are gone) until the next tuner import's orphan cleanup deletes channels with no provider.
        // (Bundle entries stay behind.)
        swiftDataController.viewContext.delete(provider)
        dismiss()
    }
}

// MARK: - Section Header Component

fileprivate struct SectionHeader: View {
    let title: String

    static let topPadding: CGFloat = 30
    
    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.headline)
            .fontWeight(.bold)
            .foregroundStyle(.white)
            .padding(.top, SectionHeader.topPadding)
    }
}

// MARK: - Detail Row Component

fileprivate struct DetailRow: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.body)
                .foregroundStyle(.primary)
        }
    }
}

// MARK: - Status Row Component

fileprivate struct StatusRow: View {
    let label: String
    let isOffline: Bool
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Image(systemName: isOffline ? "antenna.radiowaves.left.and.right.slash" : "antenna.radiowaves.left.and.right")
                    .foregroundStyle(isOffline ? .red : .green)
                Text(isOffline ? "Offline" : "Online")
                    .font(.body)
                    .foregroundStyle(isOffline ? .red : .green)
            }
        }
    }
}

// MARK: - Focusable Section Wrapper (tvOS focus indicator bar effect for section)

fileprivate struct FocusableSection<Header: View, Content: View, Footer: View>: View {
    @FocusState private var isFocused: Bool
    
    let header: Header
    let content: Content
    let footer: Footer
    
    init(@ViewBuilder header: () -> Header,
         @ViewBuilder content: () -> Content,
         @ViewBuilder footer: () -> Footer = { EmptyView() }) {
        self.header = header()
        self.content = content()
        self.footer = footer()
    }
    
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
#if os(tvOS)
            // Focus indicator bar
            Rectangle()
                .fill(isFocused ? Color.primary : Color.clear)
                .padding(.top, SectionHeader.topPadding)
                .frame(width: 10)
#endif
            VStack(alignment: .leading, spacing: 4) {
                header
                content
                footer
            }
#if os(tvOS)
            .padding(.leading, leadingPadding)
#endif
        }
#if os(tvOS)
        .focusable()
        .focused($isFocused)
#endif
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
    
    let provider = swiftDataController.channelProviders(providerType: .hdHomeRun)[1]
    
    return TVPreviewView() {
        NavigationStack {
            DeviceDetailView(provider: provider)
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
    
    let provider = swiftDataController.channelProviders(providerType: .hdHomeRun)[0]
    
    return TVPreviewView() {
        NavigationStack {
            DeviceDetailView(provider: provider)
        }
        .background(.clear)
#if os(iOS)
        .toolbarBackground(.hidden, for: .navigationBar)
        .containerBackground(.clear, for: .navigation)
#endif
    }
    .environment(\.colorScheme, .dark)
}
