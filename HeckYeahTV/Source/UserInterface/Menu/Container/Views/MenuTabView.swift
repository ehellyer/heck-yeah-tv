//
//  MenuTabView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/30/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

#if os(tvOS)
import SwiftUI
import SwiftData
import UIKit

/// The tvOS app menu: the active section's content, with a custom sidebar that floats over it.
///
/// This is a custom sidebar, not `TabView` with `.sidebarAdaptable`, because the system sidebar always opens expanded
/// and code can't move focus out of it.  This one starts hidden, with focus in the content.
///
/// Siri Remote behavior:
/// - Back in the content, or Left when focus can't move any further left, expands the sidebar and focuses the current section.
///   Both only on a section's root view; on a pushed screen (Settings) Back pops and Left does nothing.
/// - Select on a sidebar item switches to that section, hides the sidebar, and focuses the content.  Now Playing closes the menu.
/// - Right in the sidebar hides it and returns focus to the content, without switching sections.
/// - Back in the sidebar exits to the Home Screen.  There's deliberately no exit handler on the sidebar, so tvOS does its default.
///   The one exception is the Guide's category page inside the sidebar, where Back returns to the menu page.
struct MenuTabView: View {

    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var sidebar = MenuSidebarModel()
    @Injected(\.analytics) private var analytics
    /// The pill only becomes focusable once focus has settled in the content, so it never takes the initial focus.
    @State private var isPillEnabled = false
    @FocusState private var focusedSidebarItem: SidebarFocus?

    var body: some View {
        ZStack(alignment: .leading) {

            VStack(alignment: .leading, spacing: 20) {
                // The collapsed sidebar.  Select or Back on it opens the sidebar.
                // Keeps its row while the sidebar is open so the content doesn't shift.
                HStack {
                    MenuSidebarPill(item: .section(appState.selectedTab), action: expandSidebar)
                        // Also hidden while the program carousel is open, so it doesn't show through behind the carousel title,
                        // and on screens below a section's root, where its chevron looks like a Back button but it opens
                        // the sidebar.  (Back on the remote goes back there.)
                        .opacity(isPillHidden ? 0 : 1)
                        .animation(.easeOut(duration: 0.2), value: isPillHidden)
                        .disabled(not(isPillEnabled) || isPillHidden)
                        .accessibilityHidden(isPillHidden)
                    Spacer()
                }
                // Full-width focus section, so Up from anywhere below (for example a program cell to the right of the pill)
                // lands on the pill.
                .focusSection()

                sectionContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // While the sidebar is open the content can't take focus, so Right comes to the sidebar's move handler.
            .disabled(sidebar.isContentDisabled)

            if sidebar.isExpanded {
                Color.menuSidebarScrim
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)

                MenuSidebar(focusedItem: $focusedSidebarItem,
                            selectedSection: appState.selectedTab,
                            onSelect: select(_:),
                            onDismiss: collapseSidebar)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .background(Color.clear)
        .task {
            await expandSidebarWhenLeftMovementFails()
        }
        .task(id: sidebar.isExpanded) {
            // Runs when the menu opens and whenever the sidebar opens or closes.  While focus moves into the content,
            // keep the pill unfocusable, because as the top-left item the focus engine could pick it instead.
            isPillEnabled = false
            guard not(sidebar.isExpanded) else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            isPillEnabled = true
        }
        .transition(
            .move(edge: .bottom)
            .combined(with: .opacity)
        )
    }

    private var isPillHidden: Bool {
        sidebar.isExpanded
            || appState.showProgramDetailCarousel != nil
            || not(sidebar.isAtRoot(appState.selectedTab))
    }

    /// The content for the active section.
    ///
    /// Back in a section's root view expands the sidebar.  Settings attaches the handler to its root screen itself
    /// (it reads `MenuSidebarModel` from the environment), so Back on a pushed Settings screen pops instead.
    @ViewBuilder
    private var sectionContent: some View {
        switch appState.selectedTab {
            case .guide:
                ChannelsContainer()
                    .onExitCommand(perform: expandSidebar)
            case .playerControls:
                PlayerOverlay()
                    .onExitCommand(perform: expandSidebar)
            case .recents:
                RecentsView()
                    .onExitCommand(perform: expandSidebar)
            case .settings:
                SettingsContainerView()
                    .environment(sidebar)
        }
    }

    // MARK: - Sidebar actions

    private func expandSidebar() {
        sidebar.expand()
    }

    private func collapseSidebar() {
        // Focus state belongs to the view, so it's cleared here.  The model handles the rest.
        focusedSidebarItem = nil
        sidebar.collapse()
    }

    private func select(_ item: SidebarItem) {
        switch item {
            case .nowPlaying:
                // Now Playing closes the menu.  The current section is kept, so MenuActivationView's reopen rule still applies.
                analytics.log(.screenViewed(screenName: ScreenName.nowPlaying.rawValue))
                collapseSidebar()
                withAnimation {
                    appState.showAppMenu = false
                }
            case .section(let section):
                appState.selectedTab = section
                collapseSidebar()
        }
    }

    /// Expands the sidebar when the user presses Left and focus can't move any further left in the content
    /// (for example from the channel cell at the start of a guide row).
    ///
    /// Only from a section's root view.  Below the root (for example a pushed Settings screen) Left does nothing,
    /// and Back pops back toward the root.
    ///
    /// Runs for the life of the menu.  The task is cancelled when the menu closes.
    private func expandSidebarWhenLeftMovementFails() async {
        for await notification in NotificationCenter.default.notifications(named: UIFocusSystem.movementDidFailNotification) {
            guard not(sidebar.isExpanded),
                  sidebar.isAtRoot(appState.selectedTab),
                  appState.showProgramDetailCarousel == nil, // The carousel has its own focus handling.
                  let context = notification.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext,
                  context.focusHeading.contains(.left) else {
                continue
            }
            expandSidebar()
        }
    }
}

// MARK: - Sidebar model

/// Whether the app menu sidebar is open, and the actions that open and close it.
///
/// Owned by MenuTabView.  Settings reads it from the environment so Back on its root screen can open the sidebar.
/// (A model instead of a closure in the environment: SwiftUI compares it by identity, so readers don't update for nothing.)
@MainActor
@Observable
final class MenuSidebarModel {

    private(set) var isExpanded = false

    /// Tracked apart from `isExpanded` so the content can be re-enabled one update before the sidebar is removed.
    private(set) var isContentDisabled = false

    /// Sections showing a screen below their root view.  The sidebar is only reachable by moving Left from a section's
    /// root, so a section with pushed screens (Settings) reports when its root view disappears and reappears.
    /// Kept per section, so a section left below its root can't block Left in the others.
    /// Observed, so the pill hides on screens below the root.
    private var sectionsBelowRoot: Set<AppSection> = []

    /// A section reports whether its root view is showing (Settings does, as screens push and pop).
    func setIsAtRoot(_ isAtRoot: Bool, for section: AppSection) {
        if isAtRoot {
            sectionsBelowRoot.remove(section)
        } else {
            sectionsBelowRoot.insert(section)
        }
    }

    /// True unless the section said it's on a pushed screen.
    func isAtRoot(_ section: AppSection) -> Bool {
        not(sectionsBelowRoot.contains(section))
    }

    /// Slides the sidebar in, disabling the content first so focus has nowhere to go but the sidebar.
    func expand() {
        guard not(isExpanded) else { return }
        isContentDisabled = true
        withAnimation(.easeOut(duration: 0.25)) {
            isExpanded = true
        }
    }

    /// Re-enables the content first, then removes the sidebar on the next runloop, which moves focus back into the content.
    /// Doing both in one update gave focus to the first Recents row without drawing its focus style.
    /// (The Guide redirects that focus to the selected channel, see GuideViewController.didUpdateFocus.)
    func collapse() {
        isContentDisabled = false
        DispatchQueue.main.async { [weak self] in
            withAnimation(.easeOut(duration: 0.25)) {
                self?.isExpanded = false
            }
        }
    }
}

// MARK: - Sidebar

/// A sidebar menu item: Now Playing, which closes the menu, or a section of the menu.
private enum SidebarItem: Hashable, Identifiable {
    case nowPlaying
    case section(AppSection)

    var id: Self { self }

    var title: String {
        switch self {
            case .nowPlaying: return "Now Playing"
            case .section(let section): return section.title
        }
    }

    var systemImage: String {
        switch self {
            case .nowPlaying: return "play.fill"
            // The Player section shares AppSection's "play.fill" with Now Playing, so it gets its own icon here.
            case .section(.playerControls): return "slider.horizontal.3"
            case .section(let section): return section.systemImage
        }
    }
}

/// What can have focus in the sidebar: a menu item, one of the contextual options below the divider, or a choice on
/// the category page (`nil` is All Categories).
private enum SidebarFocus: Hashable {
    case item(SidebarItem)
    case favoritesOnly
    case category
    case categoryChoice(ProgramCategory?)
}

/// The sidebar's pages: the menu, or the Guide's category list.
private enum SidebarPage {
    case main
    case category
}

/// The sidebar that floats over the menu content.
///
/// Two parts, split by a glass bar: the menu items on top, and below it contextual options for the *selected*
/// section (not the focused one).  Contextual options act in place; they don't close the sidebar or the menu.
/// The exception is Category, which opens the category page.  Picking a category there applies it and returns to
/// the guide; Back returns to the menu page.
private struct MenuSidebar: View {

    @FocusState.Binding var focusedItem: SidebarFocus?

    /// The section the content is showing.  Gets default focus, a subtle highlight, and decides the contextual options.
    let selectedSection: AppSection
    let onSelect: (SidebarItem) -> Void
    let onDismiss: () -> Void

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    /// Always starts on the menu page: the sidebar is removed when it closes.
    @State private var page: SidebarPage = .main

    /// Now Playing first, then the sections.
    private let items: [SidebarItem] = [.nowPlaying,
                                        .section(.playerControls),
                                        .section(.guide),
                                        .section(.recents),
                                        .section(.settings)]

    var body: some View {
        Group {
            switch page {
                case .main:
                    mainPage
                case .category:
                    categoryPage
            }
        }
        .padding(30)
        .frame(width: 520) // Wide enough for "★ Favorites Only   Off" on one line.
        .frame(maxHeight: .infinity, alignment: .top)
        .glassEffect(.regular, in: .rect(cornerRadius: 40))
        .focusSection()
        .defaultFocus($focusedItem, .item(.section(selectedSection)))
        .onMoveCommand { direction in
            if direction == .right {
                onDismiss()
            }
        }
        .onAppear {
            // Take focus from the content behind (disabling the UIKit guide doesn't move its focus).
            // Wait a runloop so the buttons are in the hierarchy before focusing one.
            DispatchQueue.main.async {
                focusedItem = .item(.section(selectedSection))
            }
        }
    }

    // MARK: Pages

    /// The title, the menu items, and the selected section's options.
    private var mainPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            SidebarTitle(title: "Heck Yeah TV")

            ForEach(items) { item in
                Button {
                    onSelect(item)
                } label: {
                    Label(item.title, systemImage: item.systemImage)
                }
                .buttonStyle(SidebarItemButtonStyle(isFocused: focusedItem == .item(item),
                                                    isSelected: item == .section(selectedSection)))
                .focused($focusedItem, equals: .item(item))
            }

            contextualOptions

            Spacer()
        }
    }

    /// "‹ Category", then All Categories and the categories A–Z.  The current one is highlighted and checked.
    /// Back returns to the menu page (the main page has no Back handler, so Back there still exits to the Home Screen).
    private var categoryPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            SidebarTitle(title: "Category", showsBackChevron: true)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    categoryChoice(nil)
                    ForEach(ProgramCategory.sortedByName) { category in
                        categoryChoice(category)
                    }
                }
                // Room inside the scroll view's clip for the focused row's scale effect.
                .padding(12)
            }
            // The scroll view clips its rows (so they don't show past the sidebar while scrolling).  It reaches into
            // the sidebar's padding by the room added above, so the rows stay as wide as on the menu page.
            .padding(.horizontal, -12)
        }
        .onExitCommand(perform: showMainPage)
    }

    /// One row on the category page.  Picking it applies it and returns to the guide.  Picking the current category
    /// again clears the filter (All Categories).
    private func categoryChoice(_ category: ProgramCategory?) -> some View {
        let isCurrent = swiftDataController.guideCategory == category
        let isFocused = focusedItem == .categoryChoice(category)
        return Button {
            swiftDataController.guideCategory = isCurrent ? nil : category
            onDismiss()
        } label: {
            HStack {
                Text(category?.localizedName ?? "All Categories")
                    .lineLimit(1)
                Spacer(minLength: 12)
                if isCurrent {
                    Image(systemName: "checkmark")
                }
            }
        }
        .buttonStyle(SidebarItemButtonStyle(isFocused: isFocused, isSelected: isCurrent))
        .focused($focusedItem, equals: .categoryChoice(category))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    /// Opens the category page with focus on the current category.  Waits a runloop so its rows exist first.
    private func showCategoryPage() {
        page = .category
        DispatchQueue.main.async {
            focusedItem = .categoryChoice(swiftDataController.guideCategory)
        }
    }

    /// Back on the category page: the menu page, with focus back on Category.
    private func showMainPage() {
        page = .main
        DispatchQueue.main.async {
            focusedItem = .category
        }
    }

    /// The divider and options for the selected section.  Sections without options show neither.
    @ViewBuilder
    private var contextualOptions: some View {
        switch selectedSection {
            case .guide:
                SidebarDivider()

                Button {
                    // Stays open, with focus on this button, while the guide updates behind the sidebar.
                    swiftDataController.showFavoritesOnly.toggle()
                } label: {
                    FavoritesOnlyLabel(isOn: swiftDataController.showFavoritesOnly,
                                       isFocused: focusedItem == .favoritesOnly)
                }
                .buttonStyle(SidebarItemButtonStyle(isFocused: focusedItem == .favoritesOnly, isSelected: false))
                .focused($focusedItem, equals: .favoritesOnly)

                Button(action: showCategoryPage) {
                    CategoryLabel(category: swiftDataController.guideCategory)
                }
                .buttonStyle(SidebarItemButtonStyle(isFocused: focusedItem == .category, isSelected: false))
                .focused($focusedItem, equals: .category)

            case .playerControls, .recents, .settings:
                EmptyView()
        }
    }
}

/// The sidebar's heading: the app name on the menu page, "‹ Category" on the category page.  Not focusable.
private struct SidebarTitle: View {

    let title: String
    var showsBackChevron = false

    var body: some View {
        HStack(spacing: 14) {
            if showsBackChevron {
                Image(systemName: "chevron.left")
                    .font(.callout.weight(.bold))
            }
            Text(title)
                .bold()
        }
        .font(.title3)
        .foregroundStyle(.lightContent)
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }
}

/// "⧩ Category" with the current choice and a chevron on the trailing edge.
private struct CategoryLabel: View {

    /// `nil` is All Categories.
    let category: ProgramCategory?

    var body: some View {
        HStack {
            Label {
                Text("Category")
                    .lineLimit(1)
            } icon: {
                Image(systemName: "line.3.horizontal.decrease")
            }
            Spacer(minLength: 12)
            // "All" fits beside the title; the full name is on the category page.
            Text(category?.localizedName ?? "All")
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Image(systemName: "chevron.right")
                .font(.callout.weight(.bold))
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(category?.localizedName ?? "All Categories"))
    }
}

/// The glass bar between the menu items and the contextual options.
private struct SidebarDivider: View {

    var body: some View {
        Capsule()
            .fill(Color.menuSidebarHandle)
            .frame(height: 4)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .accessibilityHidden(true)
    }
}

/// "★ Favorites Only" with On/Off on the trailing edge.  The star is filled when on.
private struct FavoritesOnlyLabel: View {

    let isOn: Bool
    let isFocused: Bool

    var body: some View {
        HStack {
            Label {
                Text("Favorites Only")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } icon: {
                Image(systemName: isOn ? "star.fill" : "star")
                    // Yellow, except on the white focused row, where yellow is hard to read.
                    .foregroundStyle(isFocused ? Color.menuFocusedContent : Color.favoriteStar)
            }
            Spacer(minLength: 12)
            Text(isOn ? "On" : "Off")
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// The collapsed sidebar: a floating pill with a back chevron and the current section.
/// Selecting it, or pressing Back on it, opens the sidebar.
private struct MenuSidebarPill: View {

    let item: SidebarItem
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "chevron.left")
                    .font(.callout.weight(.bold))
                Label(item.title, systemImage: item.systemImage)
                    .labelStyle(.titleAndIcon)
                    .font(.callout.weight(.semibold))
            }
        }
        .buttonStyle(MenuSidebarPillButtonStyle(isFocused: isFocused))
        .focused($isFocused)
        .onExitCommand(perform: action)
        .accessibilityLabel("\(item.title) menu")
    }
}

/// Pill style: glass when idle, white with dark text when focused (like the sidebar rows).
private struct MenuSidebarPillButtonStyle: ButtonStyle {

    let isFocused: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isFocused ? Color.menuFocusedContent : Color.lightContent)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .modifier(PillBackground(isFocused: isFocused))
            .scaleEffect(isFocused ? 1.06 : (configuration.isPressed ? 0.97 : 1.0))
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

/// Solid white capsule when focused, glass otherwise.  (A modifier, because the two backgrounds are different kinds.)
private struct PillBackground: ViewModifier {

    let isFocused: Bool

    func body(content: Content) -> some View {
        if isFocused {
            content.background(Capsule().fill(Color.focusedBackground))
        } else {
            content.glassEffect(.regular, in: .capsule)
        }
    }
}

/// Sidebar row style.  A custom style also turns off the default tvOS button focus effect.
private struct SidebarItemButtonStyle: ButtonStyle {

    let isFocused: Bool
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.titleAndIcon)
            .font(.headline)
            .foregroundStyle(isFocused ? Color.menuFocusedContent : Color.lightContent)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                Capsule()
                    .fill(isFocused ? Color.focusedBackground : (isSelected ? Color.menuTabSelected : Color.clear))
            }
            .scaleEffect(isFocused ? 1.04 : (configuration.isPressed ? 0.97 : 1.0))
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

#Preview {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()

//    let swiftDataController = InjectedValues[\.swiftDataController]

    return TVPreviewView() {
        MenuTabView()
    }
}
#endif
