//
//  SettingsStyle.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 3/4/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Shared styling for the Settings screens.
@MainActor
enum SettingsStyle {

    /// The solid background behind Settings.
    ///
    /// The rest of the app menu lets the video show through, but Settings covers it.  The player keeps running
    /// underneath, so the audio carries on.  (The app is always dark, see Heck_Yeah_TVApp.)  The same navy as the guide.
    static let background = GuideColors.surface

    /// The fill of a row (iOS) or card (macOS), like a guide program block.
    static let rowBackground = GuideColors.block

    /// The lines between rows, like the outline of a guide program block.
    static let separator = GuideColors.blockStroke

    /// The macOS Settings sidebar, like the guide's channel column.
    static let sidebarBackground = GuideColors.channelCell

    /// Space between a row's icon and its text.
    static var iconSpacing: CGFloat {
#if os(tvOS)
        24
#else
        12
#endif
    }

    /// Room at the sides of a tvOS Settings list for the focused row to grow into.  Lists clip to their frame, so without
    /// it the focus effect is cut off at the edges.
    static let focusRoom: CGFloat = 40

    /// Room above the first row of a tvOS Settings list, so the focused top row isn't cut off by the clip at the top.
    static let focusRoomTop: CGFloat = 30

    /// The width of the macOS Settings sidebar.
    static let macSidebarWidth: CGFloat = 250

    /// The narrowest the macOS Settings detail panel can be.  It's what the bundle editor's channel filter bar needs
    /// (Search, Country and Category at their minimum widths, the Show switch, Add All and Remove), plus the card
    /// padding.  Any narrower and the pickers collapse to blank boxes.  (Measured at about 1,090 with real counts, like
    /// Add All 1,614; the rest leaves room for longer counts.)
    static let macDetailMinWidth: CGFloat = 1120

    /// The window's minimum width while Settings is showing: the sidebar, its divider and the narrowest detail panel,
    /// inside the app menu's padding on both sides.  RootView applies it, so the window stops shrinking there.  (A
    /// minimum set inside Settings doesn't reach the window; the panel just overflowed and squeezed the sidebar.)
    static let macMinWindowWidth: CGFloat = AppStyle.macMenuPadding + macSidebarWidth + 1 + macDetailMinWidth + AppStyle.macMenuPadding

    /// Icons sit in a fixed width column, so the titles line up.
    static var iconWidth: CGFloat {
#if os(tvOS)
        44
#else
        24
#endif
    }
}

extension View {

    /// Leaves room at the sides of a list for the focused row's focus effect (tvOS only).  See `SettingsStyle.focusRoom`.
    ///
    /// The list is inset, and allowed to draw past its sides, so a focused row can grow without being cut off.
    /// Top and bottom are still clipped (by the mask), so scrolled rows don't spill over whatever is above or below.
    /// (`contentMargins` only inset the leading side of a tvOS List, which pushed the trailing edge out of view.)
    func settingsFocusRoom() -> some View {
#if os(tvOS)
        padding(.horizontal, SettingsStyle.focusRoom)
            .contentMargins(.top, SettingsStyle.focusRoomTop, for: .scrollContent)
            .scrollClipDisabled()
            .mask {
                Rectangle()
                    .padding(.horizontal, -SettingsStyle.focusRoom)
            }
#else
        self
#endif
    }

    /// Gives a Settings list's rows the guide's colors (iOS only): block-colored rows with block-outline separators.  Put
    /// it on the list's contents, not on the List.
    ///
    /// tvOS keeps the system rows, whose look comes from focus.  macOS draws cards (see `SettingsList`).
    func settingsRowBackground() -> some View {
#if os(iOS)
        listRowBackground(SettingsStyle.rowBackground)
            .listRowSeparatorTint(SettingsStyle.separator)
#else
        self
#endif
    }

    /// Paints a whole Settings screen with `SettingsStyle.background` (iOS and macOS), and hides a List's own background.
    /// Put it on each screen's root view.
    ///
    /// Needed on every screen: only the root of a NavigationStack shows the app menu's background through, and a pushed
    /// screen otherwise gets the system background (black).  tvOS gets the background from the app menu (AppMenuView).
    func settingsScreenBackground() -> some View {
#if os(tvOS)
        self
#else
        scrollContentBackground(.hidden)
            .background(SettingsStyle.background.ignoresSafeArea())
#endif
    }
}

// MARK: - List

/// The container for a Settings screen's sections: full-width rounded cards on macOS (like the mock-up), a List
/// everywhere else.
///
/// The Mac draws its own cards because a grouped Form keeps its content to about 660 points wide, which leaves the
/// channel table cramped in a wide window.  The cards take the Sections apart (header, rows, footer) and also stand in
/// for the Form's styling: switches and values at the trailing edge, and borderless text fields.
struct SettingsList<Content: View>: View {

    @ViewBuilder let content: Content

    var body: some View {
        list
            .settingsScreenBackground()
    }

    @ViewBuilder
    private var list: some View {
#if os(macOS)
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ForEach(sections: content) { section in
                    SettingsCard(section: section)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .toggleStyle(SettingsSwitchToggleStyle())
            .labeledContentStyle(SettingsLabeledContentStyle())
            .textFieldStyle(.plain)
            .buttonStyle(SettingsRowButtonStyle())
        }
#else
        List {
            content
                .settingsRowBackground()
        }
#endif
    }
}

#if os(macOS)
/// One Section drawn as a card: its header above, its rows in a rounded box with dividers between, its footer below.
private struct SettingsCard: View {

    let section: SectionConfiguration

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if not(section.header.isEmpty) {
                section.header
                    .font(.headline)
                    .padding(.horizontal, 8)
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(section.content) { row in
                    row
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                    if row.id != section.content.last?.id {
                        Rectangle()
                            .fill(SettingsStyle.separator)
                            .frame(height: 1)
                            .padding(.leading, 12)
                    }
                }
            }
            .background(SettingsStyle.rowBackground, in: RoundedRectangle(cornerRadius: 10))

            if not(section.footer.isEmpty) {
                section.footer
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
            }
        }
    }
}

/// A switch at the trailing edge of the row, with the label leading, as in a grouped Form.
private struct SettingsSwitchToggleStyle: ToggleStyle {

    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            Toggle("", isOn: configuration.$isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}

/// The label leading and the value at the trailing edge, in secondary text, as in a grouped Form.
private struct SettingsLabeledContentStyle: LabeledContentStyle {

    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            configuration.content
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }
}

/// A button that is the whole row, as in a grouped Form, rather than a small bordered button.  A link to another
/// screen also shows a chevron (see `settingsLinkRow()`).
struct SettingsRowButtonStyle: ButtonStyle {

    var showsChevron = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
                .foregroundStyle(configuration.role == .destructive ? AnyShapeStyle(SettingsTint.destructive.color(isFocused: false)) : AnyShapeStyle(.primary))
            Spacer()
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
        .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
    }
}
#endif

extension View {

    /// Marks a NavigationLink in a Settings list as a row that opens another screen: on macOS the whole row is the link,
    /// with a chevron, as in a grouped Form.  (Lists on the other platforms do this themselves.)
    func settingsLinkRow() -> some View {
#if os(macOS)
        buttonStyle(SettingsRowButtonStyle(showsChevron: true))
#else
        self
#endif
    }
}

// MARK: - Tint

/// The colors used for icons and status text in Settings rows: the guide's sky blue and red, and green for online (the
/// guide has no green).
///
/// On tvOS a focused row turns white, where the bright green and red are hard to read, so focused rows use darker shades.
enum SettingsTint {
    /// The guide's sky blue, for most icons.
    case accent
    /// Green: a tuner that's online.
    case online
    /// The guide's red: a tuner that's offline.
    case offline
    /// The guide's red: delete and remove.
    case destructive
    /// Grey: nothing to see here.
    case muted

    func color(isFocused: Bool) -> Color {
#if os(tvOS)
        if isFocused {
            switch self {
                case .online: return Color(red: 0.0, green: 0.5, blue: 0.0)
                case .offline, .destructive: return Color(red: 0.75, green: 0.0, blue: 0.0)
                default: break
            }
        }
#endif
        switch self {
            case .accent: return GuideColors.accent
            case .online: return .green
            case .offline, .destructive: return GuideColors.nowLine
            case .muted: return .secondary
        }
    }
}

// MARK: - Row label

/// The label for a Settings row: an icon, a title with an optional badge, and an optional subtitle underneath.
///
/// Used as the label of buttons, navigation links, toggles and menus, so the row keeps the system's look and focus
/// behavior on every platform.
struct SettingsRowLabel<Subtitle: View>: View {

    let title: String
    let systemImage: String?
    let tint: SettingsTint
    let badge: String?
    /// Shows a spinner in place of the icon, for rows that start something slow (refreshes and scans).
    let isBusy: Bool
    let subtitle: Subtitle

    /// Whether the row (the nearest focusable ancestor) has focus.  Only ever true on tvOS.
    @Environment(\.isFocused) private var isFocused

    init(_ title: String,
         systemImage: String? = nil,
         tint: SettingsTint = .accent,
         badge: String? = nil,
         isBusy: Bool = false,
         @ViewBuilder subtitle: () -> Subtitle) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.badge = badge
        self.isBusy = isBusy
        self.subtitle = subtitle()
    }

    var body: some View {
        HStack(spacing: SettingsStyle.iconSpacing) {
            if isBusy {
                ProgressView()
                    .frame(width: SettingsStyle.iconWidth)
            } else if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(tint.color(isFocused: isFocused))
                    .frame(width: SettingsStyle.iconWidth)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    Text(title)
                        .foregroundStyle(tint == .destructive ? tint.color(isFocused: isFocused) : .primary)
                    if let badge {
                        Text(badge)
                            .font(.caption2)
                            .bold()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(SettingsTint.online.color(isFocused: true)))
                    }
                }
                subtitle
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

extension SettingsRowLabel where Subtitle == EmptyView {
    init(_ title: String,
         systemImage: String? = nil,
         tint: SettingsTint = .accent,
         badge: String? = nil,
         isBusy: Bool = false) {
        self.init(title, systemImage: systemImage, tint: tint, badge: badge, isBusy: isBusy) { EmptyView() }
    }
}

extension SettingsRowLabel where Subtitle == Text {
    init(_ title: String,
         systemImage: String? = nil,
         tint: SettingsTint = .accent,
         badge: String? = nil,
         isBusy: Bool = false,
         subtitle: String) {
        self.init(title, systemImage: systemImage, tint: tint, badge: badge, isBusy: isBusy) { Text(subtitle) }
    }
}

// MARK: - Tuner status

/// How a tuner's state looks, in one place.  Every view showing a tuner uses these, so wherever it's shown it tells the truth.
extension ChannelProvider {

    /// The antenna, slashed while the tuner is offline.
    var tunerStatusSystemImage: String {
        isOffline ? "antenna.radiowaves.left.and.right.slash" : "antenna.radiowaves.left.and.right"
    }

    /// Green while online, red while offline.
    var tunerStatusTint: SettingsTint {
        isOffline ? .offline : .online
    }

    /// "Online" or "Offline".
    var tunerStatusTitle: String {
        isOffline ? "Offline" : "Online"
    }
}

/// "Online" in green or "Offline" in red, darker on a focused tvOS row.
struct TunerStatusText: View {

    let provider: ChannelProvider

    @Environment(\.isFocused) private var isFocused

    var body: some View {
        Text(provider.tunerStatusTitle)
            .foregroundStyle(provider.tunerStatusTint.color(isFocused: isFocused))
    }
}

/// A tuner as a Settings row: status icon, name, and underneath, the channel count, Online/Offline, and Turned Off when it is.
///
/// The channel count is left out while offline, since an offline tuner's channels are out of the catalog.
struct TunerRowLabel: View {

    let provider: ChannelProvider
    /// Goes before everything else in the subtitle, e.g. "Whole lineup".
    var detail: String? = nil

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    var body: some View {
        SettingsRowLabel(provider.displayName,
                         systemImage: provider.tunerStatusSystemImage,
                         tint: provider.tunerStatusTint) {
            HStack(spacing: 8) {
                if let detail {
                    Text(detail)
                    Text("·")
                }
                if not(provider.isOffline) {
                    Text("\(swiftDataController.channelCountFor(providerId: provider.id)) channels")
                    Text("·")
                }
                TunerStatusText(provider: provider)
                // Turned off by the user (or 'Not Now' on the new tuner prompt).
                if not(provider.isEnabled) {
                    Text("·")
                    Text("Turned Off")
                }
            }
        }
    }
}
