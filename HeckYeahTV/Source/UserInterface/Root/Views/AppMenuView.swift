//
//  AppMenuView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 2/10/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The app menu, whichever platform you're on: MenuTabView's sidebar on tvOS, MenuPickerView on iOS and macOS.  Adds
/// the solid backdrop for sections that cover the video.
struct AppMenuView: View {

    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]

    var body: some View {
        menu
            // Settings (and the tvOS guide) hide the video behind a solid background.  The player keeps playing, so the
            // audio carries on.
            .background(isOpaque ? SettingsStyle.background : .clear)
    }

    /// Whether the active section covers the video.  The iOS/macOS guide paints its own opaque background.
    private var isOpaque: Bool {
        switch appState.selectedTab {
            case .settings:
                return true
#if os(tvOS)
            case .guide:
                return true
#endif
            default:
                return false
        }
    }

    @ViewBuilder
    private var menu: some View {
#if os(tvOS)
        // App Menu for tvOS
        MenuTabView()
            .background(.clear)
#elseif os(macOS)
        // App Menu for iOS/macOS
        MenuPickerView()
            .background(.clear)
#elseif os(iOS)
        MenuPickerView()
            .background(.clear)
            .overlay {
                CarouselOverlay()
            }
#endif
    }
}

#if os(iOS)
/// Renders the ChannelProgramsCarousel on top of the AppMenuView on iOS.
/// On tvOS and macOS the carousel is rendered as an overlay of MainAppContentView instead,
/// because the app menu is a subview of the main content rather than a fullScreenCover.
private struct CarouselOverlay: View {
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]

    var body: some View {
        if let channelProgram = appState.showProgramDetailCarousel {
            ChannelProgramsCarousel(channelProgram: channelProgram)
                .zIndex(10)
        }
    }
}
#endif
