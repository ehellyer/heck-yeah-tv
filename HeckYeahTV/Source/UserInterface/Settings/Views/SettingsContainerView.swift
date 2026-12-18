//
//  SettingsContainerView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/31/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

/// The screens Settings can push onto its navigation path.
enum SettingsDestination: Hashable {
    /// New Bundle.
    case addBundle
    /// The bundle editor for one bundle.
    case bundleDetail(bundleId: String)
    /// Choose Channels for one bundle.
    case channelPicker(bundleId: String)
}

/// The Settings section, in each platform's own shape: one list on iOS, a left/right split on tvOS, and a sidebar
/// window on macOS.  Also owns the navigation path for pushed screens.
struct SettingsContainerView: View {
    
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var navigationPath: [SettingsDestination] = []
#if os(tvOS)
    /// Set by the tvOS app menu (MenuTabView).  Optional, so Settings also works without it, for example in previews.
    @Environment(MenuSidebarModel.self) private var menuSidebar: MenuSidebarModel?
#endif

    var body: some View {
#if os(tvOS)
        // No tint on tvOS: it colors the focusable menu and button backgrounds, which get their look from focus.
        settings
#else
        settings
            // The guide's sky blue for switches, links and checkmarks.
            .tint(GuideColors.accent)
#endif
    }

    @ViewBuilder
    private var settings: some View {
#if os(macOS)
        MacSettingsView()
#elseif os(tvOS)
        NavigationStack(path: $navigationPath) {
            SettingsSplitView(navigationPath: $navigationPath, onBackFromSections: menuSidebar?.expand)
                .settingsDestinations(navigationPath: $navigationPath)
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

#if os(macOS)
// MARK: - macOS sidebar

/// What the macOS Settings sidebar can show on the right.
private enum MacSettingsItem: Hashable {
    case bundle(ChannelBundleId)
    case newBundle
    case internetTV
    case tuner(ChannelProviderId)
    case about
}

/// The macOS Settings window: every bundle and source in a sidebar, the chosen one's screen on the right.
///
/// The sidebar replaces the iOS Settings list, so there's no root screen to go back to.  Screens pushed from the right
/// side (Country, Category) still use a NavigationStack.
private struct MacSettingsView: View {

    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var selection: MacSettingsItem?
    @State private var navigationPath: [SettingsDestination] = []

    @Query(sort: \ChannelBundle.name)
    private var channelBundles: [ChannelBundle]

    @Query(sort: \ChannelProvider.name)
    private var channelProviders: [ChannelProvider]

    private var tuners: [ChannelProvider] {
        channelProviders.filter { $0.providerType == .hdHomeRun }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: SettingsStyle.macSidebarWidth)
                .background(SettingsStyle.sidebarBackground)

            Rectangle()
                .fill(SettingsStyle.separator)
                .frame(width: 1)

            NavigationStack(path: $navigationPath) {
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .settingsScreenBackground()
                    .settingsDestinations(navigationPath: $navigationPath)
            }
            // A fresh stack (and fresh screen state, like the channel filters) for each sidebar item.
            .id(selection)
        }
        .trackScreen(.settings)
        .onAppear {
            if selection == nil {
                selection = .bundle(appState.selectedChannelBundleId)
            }
        }
        // A deleted bundle or forgotten tuner can't stay selected.
        .onChange(of: channelBundles.map(\.id)) { _, _ in validateSelection() }
        .onChange(of: tuners.map(\.id)) { _, _ in validateSelection() }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            GuideBundleSection()

            Section("Bundles") {
                ForEach(channelBundles) { bundle in
                    Label(bundle.name, systemImage: SettingsSection.bundles.systemImage)
                        .tag(MacSettingsItem.bundle(bundle.id))
                }
                Label("New Bundle", systemImage: "plus.circle.fill")
                    .tag(MacSettingsItem.newBundle)
            }

            Section("Sources") {
                Label(SettingsSection.internetTV.title, systemImage: SettingsSection.internetTV.systemImage)
                    .tag(MacSettingsItem.internetTV)
                ForEach(tuners) { tuner in
                    HStack {
                        Label(tuner.displayName, systemImage: tuner.tunerStatusSystemImage)
                        Spacer()
                        Circle()
                            .fill(tuner.tunerStatusTint.color(isFocused: false))
                            .frame(width: 8, height: 8)
                    }
                    .tag(MacSettingsItem.tuner(tuner.id))
                }
                ScanForTunersButton()
                    .buttonStyle(.plain)
            }

            Section("App") {
                Label(SettingsSection.about.title, systemImage: SettingsSection.about.systemImage)
                    .tag(MacSettingsItem.about)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
            case .bundle(let bundleId):
                if let bundle = channelBundles.first(where: { $0.id == bundleId }) {
                    BundleEditorScreen(navigationPath: $navigationPath, bundle: bundle)
                }
            case .newBundle:
                AddBundleView(navigationPath: $navigationPath) { bundle in
                    selection = .bundle(bundle.id)
                }
            case .internetTV:
                SettingsList {
                    InternetTVSettingsContent()
                }
                .settingsNavigationTitle(SettingsSection.internetTV.title)
                .trackScreen(.internetTV)
            case .tuner(let providerId):
                if let tuner = tuners.first(where: { $0.id == providerId }) {
                    TunerDetailScreen(provider: tuner)
                }
            case .about:
                SettingsList {
                    AboutSettingsContent()
                }
                .settingsNavigationTitle(SettingsSection.about.title)
                .trackScreen(.about)
            case nil:
                ContentUnavailableView("Choose a Setting", systemImage: "gearshape")
        }
    }

    /// Falls back to the watched bundle when the selected bundle or tuner is gone.
    private func validateSelection() {
        switch selection {
            case .bundle(let bundleId) where not(channelBundles.contains(where: { $0.id == bundleId })):
                selection = .bundle(appState.selectedChannelBundleId)
            case .tuner(let providerId) where not(tuners.contains(where: { $0.id == providerId })):
                selection = .bundle(appState.selectedChannelBundleId)
            default:
                break
        }
    }
}
#endif

#if os(tvOS)
// MARK: - tvOS split layout

/// The tvOS Settings layout: a fixed width column on the left, a divider, and the rest on the right.
///
/// Used by the Settings root (sections | contents) and the screens pushed from it (summary or filters | rows).
/// Each side is a focus section, so Left and Right move between them.
struct SettingsSplitLayout<Leading: View, Trailing: View>: View {

    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // Each side fills its column before the focus room's mask goes on, so the mask clips at the column's edges,
            // not at the edges of short content (like the tuner summary, whose Refresh button was cut off below).
            leading
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .settingsFocusRoom()
                .frame(width: 600)
                .focusSection()

            Rectangle()
                .fill(.separator)
                .frame(width: 1)
                .padding(.vertical, 40)

            trailing
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .settingsFocusRoom()
                .focusSection()
        }
        // No SwiftUI animations in here.  The menu opens inside an animation (MenuTabView's transition), which made
        // the lists slide in sideways as they were sized.  Now Settings just appears, laid out.
        .transaction { transaction in
            transaction.animation = nil
            transaction.disablesAnimations = true
        }
    }
}

// MARK: - tvOS Settings root

/// The tvOS Settings root: the sections on the left, the focused section's contents on the right.
///
/// Siri Remote:
/// - Moving through the sections shows each one's contents right away.  Right goes into the contents.
/// - Left in the contents goes back to the sections.  Back does too, landing on the current section.
/// - Back in the sections opens the app menu sidebar, and so does Left (MenuTabView's handler, since nothing is further left).
/// - Screens pushed from the contents (bundle editor, tuner details) are below the root, so there Back pops and Left stays put.
private struct SettingsSplitView: View {

    @Binding var navigationPath: [SettingsDestination]

    /// Back in the section list.  `nil` without the app menu (previews), so tvOS does its default.
    let onBackFromSections: (() -> Void)?

    @State private var selectedSection: SettingsSection = .bundles
    @FocusState private var focusedSection: SettingsSection?

    var body: some View {
        SettingsSplitLayout {
            sectionList
                .onExitCommand(perform: onBackFromSections)
        } trailing: {
            sectionContent
                .onExitCommand {
                    focusedSection = selectedSection
                }
        }
        .defaultFocus($focusedSection, selectedSection)
        .onChange(of: focusedSection) { _, section in
            // Focus follows: the right side shows whichever section has focus.
            if let section {
                selectedSection = section
            }
        }
        .trackScreen(.settings)
    }

    private var sectionList: some View {
        List {
            ForEach(SettingsSection.allCases) { section in
                // A button only so the row can take focus.  Focus alone picks the section; Right goes into its contents.
                Button {
                } label: {
                    HStack {
                        SettingsRowLabel(section.title, systemImage: section.systemImage, tint: section == .tuners ? .online : .accent)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(.secondary)
                    }
                }
                .focused($focusedSection, equals: section)
                // The chosen section keeps a highlight while focus is over in the contents.
                .listRowBackground(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(section == selectedSection && focusedSection == nil ? Color.settingsSidebarSelection : .clear)
                )
            }
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch selectedSection {
            case .bundles:
                List {
                    GuideBundleSection()
                    BundleListSection(navigationPath: $navigationPath)
                }
            case .internetTV:
                List {
                    InternetTVSettingsContent()
                }
                .trackScreen(.internetTV)
            case .tuners:
                List {
                    Section("Network Tuners") {
                        TunerRows()
                    }
                }
            case .about:
                List {
                    AboutSettingsContent()
                }
                .trackScreen(.about)
        }
    }
}
#endif

// MARK: - Navigation title

extension View {

    /// Sets the title of a Settings screen.
    ///
    /// On tvOS the system navigation title is drawn dim grey, so the title is drawn in the toolbar's principal slot instead.
    /// Other platforms use `navigationTitle`.
    func settingsNavigationTitle(_ title: String) -> some View {
#if os(tvOS)
        toolbar {
            ToolbarItem(placement: .principal) {
                Text(title)
                    .font(.title2)
                    .bold()
                    .foregroundStyle(.primary)
            }
        }
#else
        navigationTitle(title)
#endif
    }
}

// MARK: - Previews

#Preview("Settings") {
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    return TVPreviewView() {
        SettingsContainerView()
            .modelContext(swiftDataController.viewContext)
            .background(SettingsStyle.background)
    }
}
