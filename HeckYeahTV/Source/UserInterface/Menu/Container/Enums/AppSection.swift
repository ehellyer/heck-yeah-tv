//
//  AppSection.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/29/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import Hellfire

/// The app menu's sections, in menu order.  The raw value is what gets saved, so renaming a case forgets the
/// user's last section.
enum AppSection: String, CaseIterable, Identifiable, JSONSerializable {

    /// The Player screen (PlayerOverlay): audio and subtitle tracks everywhere; play/pause and volume on iOS and
    /// macOS; Picture in Picture on iOS; the debug ladybug in DEBUG builds.
    case playerControls

    /// The 10 most recently watched channels.
    case recents

    /// The program guide for the selected bundle.  Favorites Only lives in the menu, not on the guide.
    case guide

    /// Settings and things.
    case settings
}

extension AppSection {
    
    /// Identifiable id
    var id: String { rawValue }
    
    /// Tab name title string
    var title: String {
        switch self {
            case .playerControls: return "Player"
            case .recents: return "Recents"
            case .guide: return "Guide"
            case .settings: return "Settings"
        }
    }
    
    /// Tab name icon.
    var systemImage: String {
        switch self {
            case .playerControls: return "play.fill"
            case .recents: return "clock.fill"
            case .guide: return "list.bullet.rectangle.fill"
            case .settings: return "gearshape.fill"
        }
    }
}
