//
//  AppMenuControls.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The app menu's section picker (plus the Favorites Only toggle on the Guide).  Used in MenuPickerView's toolbar,
/// and in the guide's hero band in iPhone landscape, where the navigation bar is hidden to save height.
///
/// `AppSectionMenu()` shows the toolbar's "Menu" label; pass a label to draw it differently (the hero's round button).
struct AppSectionMenu<MenuLabel: View>: View {
    
    private let label: MenuLabel
    
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    
    init(@ViewBuilder label: () -> MenuLabel) {
        self.label = label()
    }
    
    var body: some View {
        Menu {
            Picker("", selection: $appState.selectedTab) {
                ForEach(AppSection.allCases) { tabSection in
                    Text(tabSection.title).tag(tabSection)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            
            // Add Show Favorites for Guide selection.
            if appState.selectedTab == .guide {
                Toggle(isOn:
                        Binding(
                            get: { swiftDataController.showFavoritesOnly },
                            set: {
                                swiftDataController.showFavoritesOnly = $0
                            })
                ) {
                    Label("Favorites Only", systemImage: "star.fill")
                        .tint(Color.favoriteStar)
                        .labelStyle(.titleAndIcon)
                }
            }
        } label: {
            label
                // Toolbars show a Label icon-only by default; the toolbar's "Menu" label shows both.
                .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.automatic)
        .tint(.lightContent)
        .accessibilityLabel("Menu")
    }
}

extension AppSectionMenu where MenuLabel == Label<Text, Image> {
    
    /// The toolbar's "Menu" label (title and icon; see `.labelStyle` in `body`).
    init() {
        self.init {
            Label("Menu", systemImage: "slider.horizontal.3")
        }
    }
}

/// Closes the app menu.
///
/// `AppMenuDoneButton()` shows the toolbar's "Done" text; pass a label to draw it differently (the hero's round button).
struct AppMenuDoneButton<ButtonLabel: View>: View {
    
    private let label: ButtonLabel
    
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    
    init(@ViewBuilder label: () -> ButtonLabel) {
        self.label = label()
    }
    
    var body: some View {
        Button {
            withAnimation {
                appState.showAppMenu = false
            }
        } label: {
            label
        }
        .buttonStyle(.automatic)
        .tint(.lightContent)
        .accessibilityLabel("Done")
    }
}

extension AppMenuDoneButton where ButtonLabel == Text {
    
    /// The toolbar's "Done" text.
    init() {
        self.init {
            Text("Done")
        }
    }
}
