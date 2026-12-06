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
}
