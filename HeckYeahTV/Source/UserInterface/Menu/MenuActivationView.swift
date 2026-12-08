//
//  MenuActivationView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/26/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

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
#if os(tvOS)
        // Reopen on Recents if that was the last section, otherwise on the Guide.
        if appState.selectedTab != .recents {
            appState.selectedTab = .guide
        }
#endif
        withAnimation {
            appState.showAppMenu = true
        }
    }
}
