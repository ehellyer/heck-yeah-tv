//
//  ChannelsContainer.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 9/10/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

/// Hosts the UIKit guide.  The favorites-only toggle lives in the app menu sidebar's contextual options (see MenuTabView).
struct ChannelsContainer: View {

    @FocusState private var isGuideFocused: Bool

    var body: some View {
        GuideViewRepresentable(isFocused: $isGuideFocused)
            .focused($isGuideFocused)
            // When focus enters the Guide (menu opens, or Select from the sidebar), land on the guide, which focuses the selected channel.
            .defaultFocus($isGuideFocused, true)
            .onAppear {
                isGuideFocused = true
            }
            .background(Color.clear)
            // The grid scrolls out to the screen's right and bottom edges.  The guide keeps the hero and focused items
            // inside the safe area itself (GuideViewController.overscanInsets).
            .ignoresSafeArea(edges: [.trailing, .bottom])
            // The tvOS guide is UIKit, so the screen view is logged here, on its SwiftUI host.
            .trackScreen(.guide)
    }
}

#Preview {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()

    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()

    return TVPreviewView() {
        ChannelsContainer()
    }
}
