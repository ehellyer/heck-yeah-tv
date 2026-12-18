//
//  RootView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/22/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//


import SwiftUI

/// The top of the view tree: the boot gate until the first import finishes, then the main screen with SwiftData's
/// context attached.
struct RootView: View {
    @Binding var isBootComplete: Bool
    
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
#if os(macOS)
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]

    /// Settings needs a wider window than the guide and player (see `SettingsStyle.macMinWindowWidth`), so the window
    /// stops shrinking there while it's showing, and goes back to the usual minimum when it closes.
    private var minWindowWidth: CGFloat {
        appState.showAppMenu && appState.selectedTab == .settings ? SettingsStyle.macMinWindowWidth : 900
    }
#endif

    var body: some View {
        BootGateView(isBootComplete: $isBootComplete) {
            MainAppContentView()
                .modelContext(swiftDataController.viewContext)
#if os(macOS)
                .frame(minWidth: minWindowWidth, minHeight: 507)
#endif
        }
    }
}
