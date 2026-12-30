//
//  ChannelFilterable.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/10/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import Foundation

/// A filter criteria used on a ChannelBundle to produce the ChannelBundleMap.
/// In other words: the bouncer at the velvet rope of your channel collection.
///
/// The guide has two filters, and they're mutually exclusive: turning one on turns the other off.  Switching bundles
/// turns both off.
///
/// The Search, Country and Category filters used to find channels for a bundle aren't here.  They only help the user
/// pick channels, don't affect the guide, and aren't saved (see `ChannelBundleFilterViewModel`).
@MainActor
protocol ChannelFilterable {

    /// When `true`, only shows channels you've explicitly marked as worthy of your time.  Saved between launches.
    ///
    /// It's the VIP filter for channels. If you toggle this on, you're basically saying
    /// "I only want to see the channels I actually care about, not the 847 other ones
    /// I'll never watch but can't bring myself to delete." Very relatable.
    var showFavoritesOnly: Bool { get set }

    /// Only channels with something in this category on now: the channel's own categories, or its current program's.
    /// `nil` for every category.  Not saved: each launch starts with every category.
    var guideCategory: ProgramCategory? { get set }
}

extension ChannelFilterable {

    /// `true` while either guide filter applies.  The app menu button turns the accent color.
    var isGuideFiltered: Bool {
        showFavoritesOnly || guideCategory != nil
    }
}
