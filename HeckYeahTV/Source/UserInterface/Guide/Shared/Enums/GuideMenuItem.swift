//
//  GuideMenuItem.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

/// The guide's Hold Select (tvOS), long-press (iOS) and right-click (macOS) menu items, in menu order.  Both guides
/// build their menus from these, so the titles and symbols match.
enum GuideMenuItem {
    case watch(channelTitle: String?)
    case favorite(isFavorite: Bool)
    /// Only for a program block.
    case programDetails
    /// After a divider.
    case jumpToNow
    
    /// The menu item's text, e.g. "Watch KQED".
    var title: String {
        switch self {
            case .watch(let channelTitle):
                return "Watch \(channelTitle ?? "Channel")"
            case .favorite(let isFavorite):
                return isFavorite ? "Remove from Favorites" : "Add to Favorites"
            case .programDetails:
                return "Program Details…"
            case .jumpToNow:
                return "Jump to Now"
        }
    }
    
    /// The menu item's SF Symbol.
    var systemImage: String {
        switch self {
            case .watch:
                return "play.fill"
            case .favorite(let isFavorite):
                return isFavorite ? "star.slash" : "star"
            case .programDetails:
                return "info.circle"
            case .jumpToNow:
                return "clock"
        }
    }
}
