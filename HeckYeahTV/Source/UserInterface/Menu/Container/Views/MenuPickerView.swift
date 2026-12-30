//
//  MenuPickerView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 1/19/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The app menu on iOS and macOS: a navigation stack showing the selected `AppSection`, with the section menu on
/// the left and Done on the right.  (tvOS uses MenuTabView's sidebar instead.)
struct MenuPickerView: View {
    
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
#if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
#endif

    var body: some View {
        NavigationStack {
            
            VStack(spacing: 0) {
                
                // Present the selected Menu content
                Group {
                    switch appState.selectedTab {
                        case .playerControls:
                            PlayerOverlay()
                        case .guide:
                            GuideView()
                        case .recents:
                            RecentsView()
                        case .settings:
                            SettingsContainerView()
                    }
                }
                .background(Color.clear)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
#if os(macOS)
                // The guide runs edge to edge, on its own opaque backdrop.
                .padding(isGuide ? 0 : AppStyle.macMenuPadding)
#endif
            }
            .navigationTitle(appState.selectedTab.title)
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            // iPhone landscape: the guide's hero band carries the Menu and Done buttons, so the navigation bar's height goes to the grid.
            .toolbar(hidesNavigationBar ? .hidden : .automatic, for: .navigationBar)
#endif
            .toolbar {
#if os(iOS)
                // iPhone and iPad: the round icon buttons the guide's hero uses, without the toolbar's own glass behind them.
                ToolbarItem(placement: .cancellationAction) {
                    AppSectionMenu { isGuideFiltered in
                        GuideCircleIcon(systemName: "slider.horizontal.3",
                                        color: isGuideFiltered ? GuideColors.accent : GuideColors.text)
                    }
                }
                .sharedBackgroundVisibility(.hidden)
#else
                ToolbarItem(placement: .cancellationAction) {
                    AppSectionMenu()
                }
#endif

#if os(iOS)
                ToolbarItem(placement: .confirmationAction) {
                    AppMenuDoneButton {
                        GuideCircleIcon(systemName: "xmark")
                    }
                }
                .sharedBackgroundVisibility(.hidden)
#else
                ToolbarItem(placement: .confirmationAction) {
                    AppMenuDoneButton()
                }
#endif
            }
        }
#if !os(macOS)
        .toolbarBackground(.hidden, for: .navigationBar)
#endif
        .background(.clear)
        .scrollContentBackground(.hidden)
    }
    
    private var isGuide: Bool {
        return appState.selectedTab == .guide
    }
    
#if os(iOS)
    /// The guide's hero carries the menu and close buttons in iPhone landscape, but an empty guide has no hero, so the
    /// navigation bar stays then.
    private var hidesNavigationBar: Bool {
        return isGuide && verticalSizeClass == .compact && swiftDataController.channelBundleMap.mapCount > 0
    }
#endif
}

#Preview {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()

    appState.selectedTab = .guide
    return TVPreviewView() {
        MenuPickerView()
    }
}
