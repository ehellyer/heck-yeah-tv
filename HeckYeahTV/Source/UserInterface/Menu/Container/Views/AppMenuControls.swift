//
//  AppMenuControls.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The app menu's section picker, plus the guide filters on the Guide: the Favorites Only toggle and the Category
/// submenu (mutually exclusive, see `ChannelFilterable`).  Used in MenuPickerView's toolbar, and in the guide's hero
/// band in iPhone landscape, where the navigation bar is hidden to save height.
///
/// `AppSectionMenu()` shows the toolbar's "Menu" label; pass a label to draw it differently (the hero's round button).
/// The label is told whether a guide filter applies, and draws itself in the accent color then.
struct AppSectionMenu<MenuLabel: View>: View {

    private let label: (_ isGuideFiltered: Bool) -> MenuLabel

    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    init(@ViewBuilder label: @escaping (_ isGuideFiltered: Bool) -> MenuLabel) {
        self.label = label
    }

    var body: some View {
        let isGuideFiltered = swiftDataController.isGuideFiltered

        Menu {
            Picker("", selection: $appState.selectedTab) {
                ForEach(AppSection.allCases) { tabSection in
                    Text(tabSection.title).tag(tabSection)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()

            // The guide filters, for the Guide only.
            if appState.selectedTab == .guide {
                Toggle(isOn:
                        Binding(
                            get: { swiftDataController.showFavoritesOnly },
                            set: {
                                swiftDataController.showFavoritesOnly = $0
                            })
                ) {
                    // Filled when on, hollow when off, as in the tvOS sidebar.
                    Label("Favorites Only", systemImage: swiftDataController.showFavoritesOnly ? "star.fill" : "star")
                        .tint(Color.favoriteStar)
                        .labelStyle(.titleAndIcon)
                }

                // A submenu of buttons rather than a Picker: a Picker doesn't report picking the current choice
                // again, which clears the filter here, as on tvOS.
                Menu {
                    categoryChoice(nil)
                    ForEach(ProgramCategory.sortedByName) { category in
                        categoryChoice(category)
                    }
                } label: {
                    // The second Text is the current choice, shown under the title.
                    Label {
                        Text("Category")
                        Text(swiftDataController.guideCategory?.localizedName ?? "All Categories")
                    } icon: {
                        Image(systemName: "line.3.horizontal.decrease")
                    }
                }
            }
        } label: {
            label(isGuideFiltered)
                // Toolbars show a Label icon-only by default; the toolbar's "Menu" label shows both.
                .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.automatic)
        // macOS draws the toolbar's "Menu" label in the tint.
        .tint(isGuideFiltered ? GuideColors.accent : Color.lightContent)
        .accessibilityLabel("Menu")
        .accessibilityValue(isGuideFiltered ? "Guide filter on" : "")
    }

    /// One category in the submenu, with a checkmark on the current one.  Picking the current category again clears
    /// the filter (All Categories), as on tvOS.
    private func categoryChoice(_ category: ProgramCategory?) -> some View {
        let isCurrent = swiftDataController.guideCategory == category
        return Button {
            swiftDataController.guideCategory = isCurrent ? nil : category
        } label: {
            if isCurrent {
                Label(category?.localizedName ?? "All Categories", systemImage: "checkmark")
            } else {
                Text(category?.localizedName ?? "All Categories")
            }
        }
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

extension AppSectionMenu where MenuLabel == Label<Text, Image> {

    /// The toolbar's "Menu" label (title and icon; see `.labelStyle` in `body`).  The menu's tint colors it.
    init() {
        self.init { _ in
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
