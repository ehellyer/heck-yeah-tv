//
//  ProgramCategoryMapper.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/29/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation

/// Turns each source's category names into the app's fixed `ProgramCategory` list.
///
/// Every function returns categories without repeats, in source order.  Names we don't know are dropped, and an empty list means "no category".
enum ProgramCategoryMapper {
    
    // MARK: - iptv-org channels
    
    /// iptv-org channel category ids (`IPChannel.categories`, e.g. `["news", "general"]`) to `ProgramCategory`.
    ///
    /// Ids that say nothing about what's airing ("general", "entertainment", "public", "interactive", "series", "relax") map to nothing, and "xxx" stays out.
    static func fromIPTVOrg(_ categoryIds: [String]?) -> [ProgramCategory] {
        let categories = (categoryIds ?? []).compactMap { iptvOrgCategories[$0.lowercased()] }
        return ProgramCategory.unique(categories)
    }
    
    /// iptv-org category id -> `ProgramCategory`.  Ids not listed here aren't mapped.
    private static let iptvOrgCategories: [String: ProgramCategory] = [
        "animation": .animation,
        "auto": .auto,
        "business": .business,
        "classic": .movies,
        "comedy": .comedy,
        "cooking": .cooking,
        "culture": .arts,
        "documentary": .documentary,
        "education": .education,
        "family": .family,
        "kids": .kids,
        "legislative": .legislative,
        "lifestyle": .lifestyle,
        "movies": .movies,
        "music": .music,
        "news": .news,
        "outdoor": .outdoor,
        "religious": .religious,
        "science": .science,
        "shop": .shop,
        "sports": .sports,
        "travel": .travel,
        "weather": .weather
    ]
    
    // MARK: - HDHomeRun programs
    
    /// HDHomeRun program `Filter` values (e.g. `["Movies", "Drama", "Drama"]`) to `ProgramCategory`.  Case doesn't matter.
    static func fromHDHomeRun(_ filter: [String]?) -> [ProgramCategory] {
        let categories = (filter ?? []).compactMap(hdHomeRunCategory(for:))
        return ProgramCategory.unique(categories)
    }
    
    /// The `Filter` values that `fromHDHomeRun(_:)` drops, so the importer can log them and the table can grow.
    static func unmappedHDHomeRun(_ filter: [String]?) -> [String] {
        (filter ?? []).filter { hdHomeRunCategory(for: $0) == nil }
    }
    
    /// One HDHomeRun `Filter` value.  Every value seen so far (Comedy, Drama, Kids, Movies, News, Sports) matches a raw value.
    /// Dev note: if the log shows a value that doesn't, map it here.
    private static func hdHomeRunCategory(for value: String) -> ProgramCategory? {
        ProgramCategory(rawValue: value.trimmingCharacters(in: .whitespaces).lowercased())
    }
    
    // MARK: - Guide service programs
    
    /// Guide service program categories, which are already `ProgramCategory` raw values.  Values this app version doesn't know are dropped.
    static func fromGuideService(_ rawValues: [String]?) -> [ProgramCategory] {
        let categories = (rawValues ?? []).compactMap(ProgramCategory.init(rawValue:))
        return ProgramCategory.unique(categories)
    }
}
