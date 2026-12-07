//
//  BundleEditorScreen.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/7/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The bundle editor: name, sources, channels, delete.
///
/// tvOS shows the bundle's summary on the left and the settings on the right.  The summary is just information, so focus
/// starts on the right, on the name.  iOS and macOS show the settings as one list.
struct BundleEditorScreen: View {

    @Binding var navigationPath: [SettingsDestination]
    @Bindable var bundle: ChannelBundle

    var body: some View {
        Group {
#if os(tvOS)
            SettingsSplitLayout {
                BundleSummaryView(bundle: bundle)
                    .padding(.top, 60)
            } trailing: {
                sections
            }
#elseif os(macOS)
            // The Mac has room to choose channels right here, in a table, instead of on a screen of their own.
            Form {
                BundleNameSection(bundle: bundle)
                BundleSourcesSection(bundle: bundle)
                BundleChannelsInlineSection(bundle: bundle)
                DeleteBundleSection(bundle: bundle, navigationPath: $navigationPath)
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .settingsNavigationTitle(bundle.name)
#else
            sections
                .scrollContentBackground(.hidden)
                .settingsNavigationTitle(bundle.name)
                .navigationBarTitleDisplayMode(.inline)
#endif
        }
        .trackScreen(.bundleEdit)
    }

    private var sections: some View {
        List {
            BundleNameSection(bundle: bundle)
            BundleSourcesSection(bundle: bundle)
            BundleChannelsSection(bundle: bundle)
            DeleteBundleSection(bundle: bundle, navigationPath: $navigationPath)
        }
    }
}

// MARK: - Previews

#Preview {
    @Previewable @State var navigationPath: [SettingsDestination] = []
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    InjectedValues[\.sharedAppState] = appState

    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    let bundle = swiftDataController.channelBundles().first!

    return TVPreviewView {
        NavigationStack {
            BundleEditorScreen(navigationPath: $navigationPath, bundle: bundle)
                .modelContext(swiftDataController.viewContext)
        }
        .background(SettingsStyle.background)
    }
}
