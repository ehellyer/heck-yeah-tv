//
//  ChannelPickerComponents.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/7/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

// The pieces of Choose Channels, shared by every platform.  Both go in a List: on tvOS side by side, the filters on the
// left and the channels on the right.

// MARK: - Filters and bulk actions

/// Search, Country, Category, and All / In Bundle, then Add All and Remove for whatever is listed.
struct ChannelFilterSections: View {

    let model: ChannelPickerModel

    @State private var isConfirmingRemove = false

    var body: some View {
        @Bindable var filter = model.filter

        Section {
            HStack(spacing: SettingsStyle.iconSpacing) {
                SettingsRowLabel("Search", systemImage: "magnifyingglass")
                Spacer()
                TextField("Channel name", text: $filter.searchTerm)
                    .multilineTextAlignment(.trailing)
                    .submitLabel(.search)
                    .onSubmit(model.reload)
            }

            NavigationLink {
                CountryPickerView(selectedCountry: $filter.selectedCountry, countries: model.countries)
            } label: {
                valueRow("Country", value: model.selectedCountryName)
            }
            .disabled(model.scope == .inBundle)

            NavigationLink {
                CategoryPickerView(selectedCategory: $filter.selectedCategory, categories: model.categories)
            } label: {
                valueRow("Category", value: model.selectedCategoryName)
            }
            .disabled(model.scope == .inBundle)

            Button {
                model.setScope(model.scope == .all ? .inBundle : .all)
            } label: {
                HStack {
                    Text("Show")
                    Spacer()
                    Text(model.scope == .all ? "All Matches" : "In Bundle (\(model.inBundleCount))")
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.up.chevron.down")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Filters")
        } footer: {
            Text(model.scope == .all
                 ? "Filters start fresh each time. Country is required and starts at this device's region."
                 : "Showing every chosen channel, from any country or category.")
        }

        Section {
            Button(action: model.addAll) {
                SettingsRowLabel("Add All \(model.addableCount)", systemImage: "plus.circle.fill")
            }
            .disabled(model.addableCount == 0)

            Button(role: .destructive) {
                isConfirmingRemove = true
            } label: {
                SettingsRowLabel("Remove \(model.removableCount)", systemImage: "minus.circle.fill", tint: .destructive)
            }
            .disabled(model.removableCount == 0)
        } footer: {
            Text("Add All and Remove act on the channels listed.")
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

    private func valueRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

// MARK: - Channels

/// The listed channels, each with a check for whether it's in the bundle.  Select adds or removes it.
struct ChannelPickerSection: View {

    let model: ChannelPickerModel

    /// Shows `ChannelPickerEmptyState` as a row when there's nothing listed.  Off when the screen centers it over the list instead.
    var showsEmptyState = true

    var body: some View {
        Section {
            if showsEmptyState && model.channels.isEmpty {
                ChannelPickerEmptyState(model: model)
                    // A list row only gives it the width it needs, so it sat off to one side.
                    .frame(maxWidth: .infinity)
            }
            ForEach(model.channels) { channel in
                ChannelRow(channel: channel, isInBundle: model.isInBundle(channel)) {
                    model.toggle(channel)
                }
            }
        } header: {
            Text("\(model.channels.count) channels")
        }
    }
}

#if !os(tvOS)
// MARK: - Filter analytics

extension View {

    /// Logs `country_filter_applied` and `category_filter_applied` when the picker's filters change.
    /// (On tvOS the pushed Country and Category lists log them.)
    func logsChannelFilterChanges(_ model: ChannelPickerModel) -> some View {
        modifier(ChannelFilterAnalytics(model: model))
    }
}

private struct ChannelFilterAnalytics: ViewModifier {

    let model: ChannelPickerModel

    @Injected(\.analytics) private var analytics

    func body(content: Content) -> some View {
        content
            .onChange(of: model.filter.selectedCountry) { _, code in
                if let country = model.countries.first(where: { $0.code == code }) {
                    analytics.log(.countryFilterApplied(countryCode: country.code, countryName: country.name))
                }
            }
            .onChange(of: model.filter.selectedCategory) { _, categoryId in
                let name = model.categories.first(where: { $0.categoryId == categoryId })?.name ?? "All Categories"
                analytics.log(.categoryFilterApplied(categoryId: categoryId ?? "all", categoryName: name))
            }
    }
}
#endif

#if os(macOS)
// MARK: - macOS inline Choose Channels

/// Choose Channels inside the macOS bundle editor: a filter bar and a table of channels with checkboxes.
///
/// Owns its own `ChannelPickerModel`, so the filters start fresh for each bundle.
struct BundleChannelsInlineSection: View {

    let bundle: ChannelBundle

    @State private var model: ChannelPickerModel
    @State private var isConfirmingRemove = false

    // Read so the section refreshes when sources change.
    @Query private var providerAssociations: [ChannelBundleProvider]

    init(bundle: ChannelBundle) {
        self.bundle = bundle
        _model = State(initialValue: ChannelPickerModel(bundle: bundle))
    }

    private var hasInternetTV: Bool {
        bundle.providerAssociations.contains(where: { $0.provider.providerType == .iptv })
    }

    var body: some View {
        @Bindable var filter = model.filter

        Section {
            if hasInternetTV {
                filterBar(filter: filter)
                channelTable
                    .frame(minHeight: 360)
            } else {
                Text("Turn on Internet TV in Sources to choose its channels.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Internet TV Channels · \(model.inBundleCount) chosen")
        } footer: {
            if hasInternetTV {
                Text(model.scope == .all
                     ? "Filters start fresh each time. Country is required and starts at this device's region. Add All and Remove act on the channels listed."
                     : "Showing every chosen channel, from any country or category.")
            }
        }
        .onAppear(perform: model.load)
        .onChange(of: model.filter.selectedCountry) { _, _ in model.reload() }
        .onChange(of: model.filter.selectedCategory) { _, _ in model.reload() }
        .onChange(of: hasInternetTV) { _, _ in model.reload() }
        .logsChannelFilterChanges(model)
        .confirmationDialog("Remove \(model.removableCount) channels from \"\(bundle.name)\"?",
                            isPresented: $isConfirmingRemove,
                            titleVisibility: .visible) {
            Button("Remove \(model.removableCount) Channels", role: .destructive, action: model.removeAll)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Their favorites in this bundle are removed too.")
        }
    }

    private func filterBar(filter: ChannelBundleFilterViewModel) -> some View {
        @Bindable var filter = filter

        return HStack(spacing: 12) {
            TextField("Search", text: $filter.searchTerm, prompt: Text("Search channels"))
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 160, maxWidth: 220)
                .onSubmit(model.reload)
                .onChange(of: filter.searchTerm) { _, newValue in
                    // Clearing the field doesn't submit, so reload here to show everything again.
                    if newValue.isEmpty { model.reload() }
                }

            Picker("Country", selection: $filter.selectedCountry) {
                ForEach(model.countries, id: \.code) { country in
                    Text("\(country.flag) \(country.name)").tag(country.code)
                }
            }
            .labelsHidden()
            .frame(minWidth: 180, maxWidth: 220)
            .disabled(model.scope == .inBundle)

            Picker("Category", selection: $filter.selectedCategory) {
                Text("All Categories").tag(CategoryId?.none)
                ForEach(model.categories, id: \.categoryId) { category in
                    Text(category.name).tag(CategoryId?.some(category.categoryId))
                }
            }
            .labelsHidden()
            .frame(minWidth: 150, maxWidth: 180)
            .disabled(model.scope == .inBundle)

            Picker("Show", selection: Binding(get: { model.scope }, set: { model.setScope($0) })) {
                Text("All Matches").tag(ChannelPickerModel.Scope.all)
                Text("In Bundle (\(model.inBundleCount))").tag(ChannelPickerModel.Scope.inBundle)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Spacer()

            Button("Add All \(model.addableCount)", action: model.addAll)
                .disabled(model.addableCount == 0)
                .fixedSize()

            Button("Remove \(model.removableCount)", role: .destructive) {
                isConfirmingRemove = true
            }
            .disabled(model.removableCount == 0)
            .fixedSize()
        }
        // Toolbar buttons, not the whole-row buttons of the cards around them.
        .buttonStyle(.bordered)
    }

    private var channelTable: some View {
        Table(model.channels) {
            TableColumn("") { channel in
                Toggle("In bundle", isOn: Binding(
                    get: { model.isInBundle(channel) },
                    set: { _ in model.toggle(channel) }
                ))
                .toggleStyle(.checkbox)
                .labelsHidden()
            }
            .width(24)

            TableColumn("Channel") { channel in
                HStack(spacing: 8) {
                    LoadImageAsync(url: channel.logoURL,
                                   defaultImage: Image(systemName: "tv"),
                                   showProgressView: false)
                        .frame(width: 24, height: 24)
                    Text(channel.title)
                }
            }

            TableColumn("Category") { channel in
                Text(channel.categories.map(\.name).joined(separator: ", "))
                    .foregroundStyle(.secondary)
            }

            TableColumn("Quality") { channel in
                Text(channel.quality.name ?? "")
                    .foregroundStyle(.secondary)
            }
            .width(60)

            TableColumn("Country") { channel in
                Text(channel.country ?? "")
                    .foregroundStyle(.secondary)
            }
            .width(60)
        }
        .overlay {
            if model.channels.isEmpty {
                ChannelPickerEmptyState(model: model)
            }
        }
    }
}
#endif

/// "No Channels Found" / "No Channels Chosen", when nothing is listed.
struct ChannelPickerEmptyState: View {

    let model: ChannelPickerModel

    var body: some View {
        ContentUnavailableView(model.scope == .all ? "No Channels Found" : "No Channels Chosen",
                               systemImage: "tv.slash",
                               description: Text(model.scope == .all ? "Try a different country, category or search." : "Add channels from All Matches."))
    }
}
