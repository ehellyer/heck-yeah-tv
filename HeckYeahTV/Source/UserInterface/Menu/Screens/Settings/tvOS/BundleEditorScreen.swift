//
//  BundleEditorScreen.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/7/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

#if os(tvOS)
import SwiftUI

/// The tvOS bundle editor: the bundle's summary on the left, its settings on the right.
///
/// The summary is just information, so focus starts on the right, on the bundle's name.
struct BundleEditorScreen: View {

    @Binding var navigationPath: [SettingsDestination]
    @Bindable var bundle: ChannelBundle

    var body: some View {
        SettingsSplitLayout {
            BundleSummaryView(bundle: bundle)
                .padding(.top, 60)
        } trailing: {
            List {
                BundleNameSection(bundle: bundle)
                BundleSourcesSection(bundle: bundle)
                BundleChannelsSection(bundle: bundle)
                DeleteBundleSection(bundle: bundle, navigationPath: $navigationPath)
            }
        }
        .trackScreen(.bundleEdit)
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
#endif
