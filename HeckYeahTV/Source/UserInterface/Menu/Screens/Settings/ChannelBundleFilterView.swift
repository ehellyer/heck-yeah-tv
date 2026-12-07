//
//  ChannelBundleFilterView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 3/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

struct ChannelBundleFilterView: View {
    
    @Binding var navigationPath: [SettingsDestination]
    @Bindable var bundle: ChannelBundle
    
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @Injected(\.analytics) private var analytics
    
    /// Fresh every time the bundle editor opens.  The filters aren't saved.
    @State private var filter = ChannelBundleFilterViewModel()
    @State private var showingDeleteConfirmation = false
    @State private var bundleNameBuffer: String = ""
    @State private var matchingChannelCount: Int = 0
    @State private var categories: [ProgramCategory] = []
    @State private var countries: [Country] = []
    @State private var allProviders: [ChannelProvider] = []
    
    var body: some View {
        List {
            // MARK: - Bundle Name & Delete Section
            Section {
#if os(tvOS)
                // tvOS: Navigate to dedicated text edit screen
                NavigationLink {
                    BundleNameEditView(bundleName: $bundleNameBuffer)
                } label: {
                    HStack {
                        Text("Edit Bundle Name")
                        Spacer()
                        VStack(alignment: .leading, spacing: 4) {
                            Text(bundleNameBuffer)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .font(.body)
                            
                            Text("\(bundle.bundleChannelCount) channels in bundle.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        
                        
                    }
                    .foregroundStyle(.primary)
                }
#else
                // iOS/macOS: Inline text field
                HStack {
                    Text("Bundle Name")
                        .foregroundStyle(.primary)
                    TextField("Bundle Name", text: $bundleNameBuffer)
                        .multilineTextAlignment(.trailing)
                        .onSubmit { commitBundleName() }
                }
#endif
                
                if canDelete {
                    HStack {
                        Button(role: .destructive) {
                            showingDeleteConfirmation = true
                        } label: {
                            Label("Delete Bundle", systemImage: "trash")
                        }
                        .buttonStyle(.glass)
                        Spacer()
                    }
                }
                
            } header: {
                Text("Channel Bundle")
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
                    .padding(.top, 20)
            }
            
            // MARK: - Filter Section
            Section {
                // Search Term
                HStack {
                    Text("Search Term")
                    Spacer()
                    TextField("Channel name contains...", text: $filter.searchTerm)
#if os(tvOS)
                    // The count updates once typing is done.  See the searchTerm onChange below.
                    .onSubmit { Task { await updateMatchingCount() } }
#endif
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
                }
                .foregroundStyle(.primary)
                
                // Country Picker
                NavigationLink {
                    CountryPickerView(selectedCountry: $filter.selectedCountry, countries: countries)
                } label: {
                    HStack {
                        Text("Country")
                        Spacer()
                        Text(selectedCountryName)
                    }
                }

                // Category Picker
                NavigationLink {
                    CategoryPickerView(selectedCategory: $filter.selectedCategory, categories: categories)
                } label: {
                    HStack {
                        Text("Category")
                        Spacer()
                        Text(selectedCategoryName)
                    }
                }
                
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Channel Filters")
                        .fontWeight(.bold)
                        .foregroundStyle(.white)
                        .padding(.top, 20)
                    Text("Set filters to narrow down which IPTV channels to add to this bundle.")
                        .fontWeight(.regular)
                        .font(.caption2)
                        .foregroundStyle(.white)
                        .padding(.bottom, 20)
                }
            }

            
            // MARK: - Manage Channels Section
            Section {
                
                NavigationLink {
                    ChannelManagementView(bundle: bundle, filter: filter, providerIds: associatedIPTVProviderIds)
                } label: {
                    HStack {
                        Text("Select IPTV Channels")
                        Spacer()
                        if matchingChannelCount > 0 {
                            Text("\(matchingChannelCount) channels matching filter")
                                .foregroundStyle(.secondary)
                                .font(.caption)
                        }
                    }
                    .foregroundStyle(.primary)
                }

                
                if allProviders.isEmpty {
                    Text("There are no channel providers available")
                        .foregroundStyle(.secondary)
                } else if enabledProviders.isEmpty {
                    Text("There are no channel providers enabled")
                        .foregroundStyle(.secondary)
                } else {
                    NavigationLink {
                        DeviceSelectionView(bundle: bundle)
                    } label: {
                        HStack {
                            Text("Select channel providers")
                            Spacer()
                            Text("\(associatedProviderCount) provider(s) selected")
                                .foregroundStyle(.secondary)
                                .font(.caption)
                        }
                        .foregroundStyle(.primary)
                    }
                }
                
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Manage Channel Bundle Channels")
                        .fontWeight(.bold)
                        .foregroundStyle(.white)
                        .padding(.top, 20)
                    Text("Add/Remove channels from this channel bundle.")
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
        .settingsNavigationTitle("Channel Bundle")
        .trackScreen(.bundleEdit)
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: {
                    commitBundleName()
                    navigationPath.removeAll()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Settings")
                    }
                }
            }
        }
#endif
        .confirmationDialog(
            "Delete '\(bundle.name)'?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Bundle", role: .destructive) {
                deleteBundle()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This action cannot be undone. All channel assignments in this bundle will be removed.")
        }
        .task {
            bundleNameBuffer = bundle.name
            await loadData()
        }
        .onChange(of: bundleNameBuffer) { _, _ in
            commitBundleName()
        }
        .onChange(of: filter.searchTerm) { _, _ in
#if !os(tvOS)
            // Not on tvOS: updating the count row while the full screen keyboard is up rebuilds the list rows,
            // which ends editing and closes the keyboard after every letter.
            Task { await updateMatchingCount() }
#endif
        }
        .onChange(of: filter.selectedCountry) { _, _ in
            Task { await updateMatchingCount() }
        }
        .onChange(of: filter.selectedCategory) { _, _ in
            Task { await updateMatchingCount() }
        }
    }
    
    // MARK: - Computed Properties
    
    private var selectedCategoryName: String {
        guard let categoryId = filter.selectedCategory else {
            return "All Categories"
        }
        return categories.first(where: { $0.categoryId == categoryId })?.name ?? "Unknown"
    }
    
    private var selectedCountryName: String {
        let countryCode = filter.selectedCountry
        let country = countries.first(where: { $0.code == countryCode })
        if let country {
            return "\(country.flag) \(country.name)"
        }
        return "Unknown"
    }
    
    private var canDelete: Bool {
        let totalBundles = swiftDataController.channelBundles().count
        return totalBundles > 1
    }
    
    /// Linked providers that are activated, so the count matches the selection list (which only lists activated providers).
    /// A deactivated tuner keeps its link, so reactivating it brings everything back, but it's not in the list, so it doesn't count here.
    private var associatedProviderCount: Int {
        bundle.providerAssociations.filter { $0.provider.isEnabled }.count
    }
    
    private var enabledProviders: [ChannelProvider] {
        allProviders.filter { $0.isEnabled }
    }
    
    /// The IPTV providers associated with this bundle.  Only their channels can be picked for the bundle.
    private var associatedIPTVProviderIds: [ChannelProviderId] {
        bundle.providerAssociations
            .map { $0.provider }
            .filter { $0.providerType == .iptv }
            .map { $0.id }
    }
    
    // MARK: - Actions
    
    private func commitBundleName() {
        let trimmed = bundleNameBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && trimmed != bundle.name {
            bundle.name = trimmed
            bundleNameBuffer = trimmed
            try? swiftDataController.viewContext.saveChangesIfNeeded()
        }
    }
    
    private func deleteBundle() {
        guard canDelete else { return }
        
        // Log analytics before deleting
        analytics.log(.bundleDeleted(bundleName: bundle.name, channelCount: bundle.bundleChannelCount))
        
        swiftDataController.viewContext.delete(bundle)
        let channelBundles = swiftDataController.channelBundles()
        try? swiftDataController.viewContext.saveChangesIfNeeded()
        
        // Select first remaining bundle
        if let bundleId = channelBundles.first?.id {
            appState.selectedChannelBundleId = bundleId
        }
        
        navigationPath.removeAll()
    }
    
    private func loadData() async {
        categories = swiftDataController.programCategories()
        countries = swiftDataController.countries()
        allProviders = swiftDataController.channelProviders()
        
        await updateMatchingCount()
    }
    
    private func updateMatchingCount() async {
        let channels = swiftDataController.channels(searchTerm: filter.trimmedSearchTerm,
                                                    countryCode: filter.selectedCountry,
                                                    categoryId: filter.selectedCategory,
                                                    providerIds: associatedIPTVProviderIds)
        matchingChannelCount = channels.count
    }
}

// MARK: - Previews

#Preview("Light Mode") {
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    @Previewable @State var navigationPath: [SettingsDestination] = []
    @Previewable @FocusState var focusedField: Field?
    
    enum Field: Hashable {
        case bundleName
        case deleteButton
        case countryPicker
        case categoryPicker
        case clearCategory
        case manageChannels
    }
    
    InjectedValues[\.sharedAppState] = appState
    
    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    
    let channelBundle = swiftDataController.channelBundles().first!
    
    return TVPreviewView {
        NavigationStack(path: $navigationPath) {
            ChannelBundleFilterView(navigationPath: $navigationPath, bundle: channelBundle)
                .onAppear {
                    // Set initial focus to see focus styling in preview
                    focusedField = .countryPicker
                }
        }
    }
    .environment(\.colorScheme, .light)
}

#Preview("Dark Mode") {
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    @Previewable @State var navigationPath: [SettingsDestination] = []
    
    InjectedValues[\.sharedAppState] = appState
    
    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    
    let channelBundle = swiftDataController.channelBundles().first!
    
    return TVPreviewView {
        NavigationStack(path: $navigationPath) {
            ChannelBundleFilterView(navigationPath: $navigationPath, bundle: channelBundle)
        }.background(.gray)
    }
    
    .environment(\.colorScheme, .dark)
}
