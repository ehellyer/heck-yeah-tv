//
//  TunerDetailScreen.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/7/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Tuner Details: status, Use This Tuner, Refresh, details, and Forget Tuner (offline only).
///
/// tvOS shows the summary and Refresh on the left, the rest on the right, with focus starting on Use This Tuner, never on
/// Forget Tuner (B8).  iOS and macOS show it all as one list, status first.
struct TunerDetailScreen: View {

    let provider: ChannelProvider

    @FocusState private var isUseTunerFocused: Bool

    var body: some View {
        Group {
#if os(tvOS)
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
#else
            SettingsList {
                Section {
                    TunerStatusHeader(provider: provider)
                }
                UseTunerSection(provider: provider, isFocused: $isUseTunerFocused)
                Section {
                    TunerRefreshButton(provider: provider)
                }
                TunerDetailsSection(provider: provider)
                ForgetTunerSection(provider: provider)
            }
            .scrollContentBackground(.hidden)
            .settingsNavigationTitle("Tuner")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
#endif
        }
        .trackScreen(.tunerDetails)
    }
}

// MARK: - Previews

#Preview {
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()

    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    let provider = swiftDataController.channelProviders(providerType: .hdHomeRun)[0]

    return TVPreviewView {
        NavigationStack {
            TunerDetailScreen(provider: provider)
                .modelContext(swiftDataController.viewContext)
        }
        .background(SettingsStyle.background)
    }
}
