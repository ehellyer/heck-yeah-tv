//
//  ChannelPickerScreen.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/7/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Choose Channels: pick a bundle's Internet TV channels, with unsaved filters and bulk Add All / Remove.
///
/// - tvOS: the filters and bulk actions on the left, so they stay in view while the channel list on the right scrolls.
/// - iOS and macOS: the standard search field, Country / Category / All–In Bundle above the list, and the bulk actions
///   in the toolbar.
struct ChannelPickerScreen: View {

    @State private var model: ChannelPickerModel

    init(bundle: ChannelBundle) {
        _model = State(initialValue: ChannelPickerModel(bundle: bundle))
    }

    var body: some View {
        content
            .trackScreen(.channelPicker)
            .onAppear(perform: model.load)
            .onChange(of: model.filter.selectedCountry) { _, _ in model.reload() }
            .onChange(of: model.filter.selectedCategory) { _, _ in model.reload() }
    }

#if os(tvOS)
    private var content: some View {
        SettingsSplitLayout {
            List {
                ChannelFilterSections(model: model)
            }
        } trailing: {
            List {
                ChannelPickerSection(model: model, showsEmptyState: false)
            }
            // Centered in the whole column, both ways.  (As a list row it could only center across the row.)
            .overlay {
                if model.channels.isEmpty {
                    ChannelPickerEmptyState(model: model)
                }
            }
        }
        // Search reloads when the keyboard's Search is pressed (see ChannelFilterSections), not on every letter.
    }
#else
    @State private var isConfirmingRemove = false
    @Injected(\.analytics) private var analytics

    private var content: some View {
        @Bindable var filter = model.filter

        return List {
            Section {
                Picker("Show", selection: Binding(get: { model.scope }, set: { model.setScope($0) })) {
                    Text("All Matches").tag(ChannelPickerModel.Scope.all)
                    Text("In Bundle (\(model.inBundleCount))").tag(ChannelPickerModel.Scope.inBundle)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                // Larger, so the two choices read easily.  (A segmented control ignores .font.)
                .controlSize(.large)

                if model.scope == .all {
                    Picker("Country", selection: $filter.selectedCountry) {
                        ForEach(model.countries, id: \.code) { country in
                            Text("\(country.flag) \(country.name)").tag(country.code)
                        }
                    }
                    Picker("Category", selection: $filter.selectedCategory) {
                        Text("All Categories").tag(CategoryId?.none)
                        ForEach(model.categories, id: \.categoryId) { category in
                            Text(category.name).tag(CategoryId?.some(category.categoryId))
                        }
                    }
                }
            } footer: {
                Text(model.scope == .all
                     ? "Filters start fresh each time. Country is required and starts at this device's region."
                     : "Showing every chosen channel, from any country or category.")
            }

            ChannelPickerSection(model: model)
        }
        .scrollContentBackground(.hidden)
        .searchable(text: $filter.searchTerm, prompt: "Search channels")
        .onSubmit(of: .search, model.reload)
        .onChange(of: filter.searchTerm) { _, newValue in
            // Clearing the field (the ⓧ button) doesn't submit, so reload here to show everything again.
            if newValue.isEmpty { model.reload() }
        }
        .onChange(of: filter.selectedCountry) { _, code in
            if let country = model.countries.first(where: { $0.code == code }) {
                analytics.log(.countryFilterApplied(countryCode: country.code, countryName: country.name))
            }
        }
        .onChange(of: filter.selectedCategory) { _, categoryId in
            let name = model.categories.first(where: { $0.categoryId == categoryId })?.name ?? "All Categories"
            analytics.log(.categoryFilterApplied(categoryId: categoryId ?? "all", categoryName: name))
        }
        .settingsNavigationTitle("Choose Channels")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            ToolbarItemGroup(placement: bulkActionsPlacement) {
                // Text, not an icon, so the count shows.  (The toolbar shows a labelled button's icon only.)
                Button("Add All \(model.addableCount)", action: model.addAll)
                    .disabled(model.addableCount == 0)
#if os(iOS)
                Spacer()
#endif
                Button("Remove \(model.removableCount)", role: .destructive) {
                    isConfirmingRemove = true
                }
                .disabled(model.removableCount == 0)
            }
        }
        .confirmationDialog("Remove \(model.removableCount) channels from \"\(model.bundle.name)\"?",
                            isPresented: $isConfirmingRemove,
                            titleVisibility: .visible) {
            Button("Remove \(model.removableCount) Channels", role: .destructive, action: model.removeAll)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Their favorites in this bundle are removed too.")
        }
    }

    private var bulkActionsPlacement: ToolbarItemPlacement {
#if os(iOS)
        .bottomBar
#else
        .primaryAction
#endif
    }
#endif
}

// MARK: - Previews

#Preview {
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    InjectedValues[\.sharedAppState] = appState

    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    let bundle = swiftDataController.channelBundles().first!

    return TVPreviewView {
        NavigationStack {
            ChannelPickerScreen(bundle: bundle)
                .modelContext(swiftDataController.viewContext)
        }
        .background(SettingsStyle.background)
    }
}
