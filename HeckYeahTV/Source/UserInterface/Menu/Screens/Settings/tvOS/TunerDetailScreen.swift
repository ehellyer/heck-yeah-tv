//
//  TunerDetailScreen.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/7/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

#if os(tvOS)
import SwiftUI

/// tvOS Tuner Details: the tuner's summary and Refresh on the left, its settings and details on the right.
///
/// Focus starts on Use This Tuner, never on Forget Tuner (B8).
struct TunerDetailScreen: View {

    let provider: ChannelProvider

    @FocusState private var isUseTunerFocused: Bool

    var body: some View {
        SettingsSplitLayout {
            TunerSummaryView(provider: provider)
                .padding(.top, 60)
        } trailing: {
            List {
                UseTunerSection(provider: provider, isFocused: $isUseTunerFocused)
                TunerDetailsSection(provider: provider)
                ForgetTunerSection(provider: provider)
            }
        }
        .defaultFocus($isUseTunerFocused, true)
        .trackScreen(.tunerDetails)
    }
}

// MARK: - Previews

#Preview {
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    InjectedValues[\.sharedAppState] = appState

    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    let provider = swiftDataController.channelProviders(providerType: .hdHomeRun)[0]

    return TVPreviewView {
        NavigationStack {
            TunerDetailScreen(provider: provider)
                .modelContext(swiftDataController.viewContext)
        }
        .background(SettingsStyle.background)
    }
}
#endif
