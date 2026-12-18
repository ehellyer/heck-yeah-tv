//
//  MenuActivationView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/26/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// An invisible full-screen layer over the video that opens the app menu: tap, click, Select, or Back on the Siri
/// Remote.  The world's largest, least visible button.
struct MenuActivationView: View {

    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    
    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity) // fill parent
            .accessibilityHidden(true)
            .focusable(true, interactions: .activate)
            .contentShape(Rectangle())
            .onTapGesture {
                showAppMenu()
            }
#if os(tvOS)
            // Back while watching TV opens the menu instead of exiting the app.
            .onExitCommand {
                showAppMenu()
            }
#endif
    }

    private func showAppMenu() {
        // Reopen on Recents if that was the last section, otherwise on the Guide.  (Every platform.)
        if appState.selectedTab != .recents {
            appState.selectedTab = .guide
        }
        withAnimation {
            appState.showAppMenu = true
        }
    }
}
