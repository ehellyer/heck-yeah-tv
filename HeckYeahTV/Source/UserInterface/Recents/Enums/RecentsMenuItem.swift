//
//  RecentsMenuItem.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

/// The Recents card's long-press (iOS), right-click (macOS) and Hold Select (tvOS) menu items, in menu order.  The items
/// it shares with the guide take their titles and symbols from `GuideMenuItem`, so the two menus match.
enum RecentsMenuItem {
    case watch(channelTitle: String?)
    case favorite(isFavorite: Bool)
    /// Only when the channel has guide information.
    case programDetails
    /// After a divider; never on the playing card.
    case removeFromRecents
    
    /// The menu item's text, e.g. "Watch KQED".
    var title: String {
        switch self {
            case .watch(let channelTitle):
                return GuideMenuItem.watch(channelTitle: channelTitle).title
            case .favorite(let isFavorite):
                return GuideMenuItem.favorite(isFavorite: isFavorite).title
            case .programDetails:
                return GuideMenuItem.programDetails.title
            case .removeFromRecents:
                return "Remove from Recents"
        }
    }
    
    /// The menu item's SF Symbol.
    var systemImage: String {
        switch self {
            case .watch(let channelTitle):
                return GuideMenuItem.watch(channelTitle: channelTitle).systemImage
            case .favorite(let isFavorite):
                return GuideMenuItem.favorite(isFavorite: isFavorite).systemImage
            case .programDetails:
                return GuideMenuItem.programDetails.systemImage
            case .removeFromRecents:
                return "clock.badge.xmark"
        }
    }
}
