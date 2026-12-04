//
//  SettingsContainerView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/31/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

enum SettingsDestination: Hashable {
    case addBundle
    case bundleDetail(bundleId: String)
}

struct SettingsContainerView: View {
    
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var navigationPath: [SettingsDestination] = []
#if os(tvOS)
    /// Set by the tvOS app menu (MenuTabView).  Optional, so Settings also works without it, for example in previews.
    @Environment(MenuSidebarModel.self) private var menuSidebar: MenuSidebarModel?
#endif

    var body: some View {
#if os(macOS)
        NavigationStack(path: $navigationPath) {
            SettingsView(navigationPath: $navigationPath)
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.clear)
        }
#elseif os(tvOS)
        NavigationStack(path: $navigationPath) {
            SettingsView(navigationPath: $navigationPath)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Text("Settings")
                            .font(.title2)
                            .bold()
                            .foregroundStyle(.white)
                    }
                }
                // Back on the Settings root opens the app menu sidebar.  Only the root gets this handler,
                // so Back on a pushed screen still pops the navigation stack.
                // Without the model there's no handler, so tvOS does its default.
                .onExitCommand(perform: menuSidebar?.expand)
                // Left from a pushed screen mustn't open the sidebar.  The root disappears on every push (path-based
                // or destination NavigationLink, e.g. Tuner Details) and reappears on pop.
                .onAppear { menuSidebar?.setIsAtRoot(true, for: .settings) }
                .onDisappear { menuSidebar?.setIsAtRoot(false, for: .settings) }
        }
#elseif os(iOS)
        NavigationStack(path: $navigationPath) {
            SettingsView(navigationPath: $navigationPath)
        }
#endif
        
    }
}

// MARK: - Previews

#Preview("Light Mode") {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    InjectedValues[\.sharedAppState] = appState
    
    // Override the injected SwiftDataController
    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    
    return TVPreviewView() {
        SettingsContainerView()
            .environment(\.colorScheme, .light)
    }
}

#Preview("Dark Mode") {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    InjectedValues[\.sharedAppState] = appState
    
    // Override the injected SwiftDataController
    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    
    return TVPreviewView() {
        SettingsContainerView()
            .environment(\.colorScheme, .dark)
    }
}

