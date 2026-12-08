//
//  AddBundleView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 2/23/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

/// New Bundle: name it, and it opens in the bundle editor.  The name follows `BundleNameRule`.
struct AddBundleView: View {

    @Binding var navigationPath: [SettingsDestination]
    let onAdd: (ChannelBundle) -> Void

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @Injected(\.analytics) private var analytics

    @Query private var channelBundles: [ChannelBundle]

    @State private var bundleName = ""
    /// Why the last name typed was refused, shown under the field.
    @State private var rejection: String?
    @FocusState private var isNameFieldFocused: Bool

    var body: some View {
        SettingsList {
            Section {
                TextField("Bundle Name", text: $bundleName)
                    .focused($isNameFieldFocused)
                    .submitLabel(.done)
                    .onSubmit(addBundle)
            } header: {
                Text("New Channel Bundle")
            } footer: {
                Text(rejection ?? "Give the bundle a name, then choose its sources and channels.")
            }
        }
        .settingsFocusRoom()
        .settingsNavigationTitle("New Bundle")
        .trackScreen(.bundleAdd)
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .onChange(of: bundleName) { _, newValue in
            rejection = nil
            if newValue.count > BundleNameRule.maxLength {
                bundleName = String(newValue.prefix(BundleNameRule.maxLength))
            }
        }
        .onAppear {
            isNameFieldFocused = true
        }
    }

    private func addBundle() {
        if let problem = BundleNameRule.problem(with: bundleName, among: channelBundles) {
            rejection = problem
            return
        }
        let name = bundleName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let newBundle = swiftDataController.addChannelBundle(name: name) {
            analytics.log(.bundleCreated(bundleName: newBundle.name, channelCount: newBundle.bundleChannelCount))
            onAdd(newBundle)
        }
    }
}

// MARK: - Preview

#Preview {
    @Previewable @State var navigationPath: [SettingsDestination] = []
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    InjectedValues[\.sharedAppState] = appState
    
    // Override the injected SwiftDataController
    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    
    return TVPreviewView() {
        NavigationStack {
            AddBundleView(navigationPath: $navigationPath) { bundle in
                logDebug(bundle.name)
            }
            .modelContext(swiftDataController.viewContext)
        }
        .background(SettingsStyle.background)
    }
}
