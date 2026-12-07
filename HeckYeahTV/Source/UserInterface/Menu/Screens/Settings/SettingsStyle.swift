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
    /// underneath, so the audio carries on.  (The app is always dark, see Heck_Yeah_TVApp.)
    static var background: Color {
#if os(tvOS)
        Color(red: 0.05, green: 0.06, blue: 0.08)
#elseif os(iOS)
        Color(uiColor: .systemGroupedBackground)
#else
        Color(nsColor: .windowBackgroundColor)
#endif
    }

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
}

// MARK: - Tint

/// The colors used for icons and status text in Settings rows.
///
/// On tvOS a focused row turns white, where the bright green and red are hard to read, so focused rows use darker shades.
enum SettingsTint {
    /// Blue, for most icons.
    case accent
    /// Green: a tuner that's online.
    case online
    /// Red: a tuner that's offline.
    case offline
    /// Red: delete and remove.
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
            case .accent: return .blue
            case .online: return .green
            case .offline, .destructive: return .red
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

/// "Online" in green or "Offline" in red, darker on a focused tvOS row.
struct TunerStatusText: View {

    let isOffline: Bool

    @Environment(\.isFocused) private var isFocused

    var body: some View {
        Text(isOffline ? "Offline" : "Online")
            .foregroundStyle((isOffline ? SettingsTint.offline : .online).color(isFocused: isFocused))
    }
}
