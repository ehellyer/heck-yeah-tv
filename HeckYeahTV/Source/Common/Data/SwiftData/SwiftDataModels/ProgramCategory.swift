//
//  ProgramCategory.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/29/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import Hellfire

extension SchemaV1 {
    
    /// The app's fixed list of program categories (News, Sports, Movies...).  Stored on `Channel.categories` and `ChannelProgram.categories`.
    ///
    /// Everything coming in is mapped onto this list (see `ProgramCategoryMapper`), so the guide filters on a short,
    /// stable list instead of free text in whatever language the source used.
    ///
    /// Raw values are a contract with the guide service, which maps IPTV programs onto them.  Never rename one, only add new ones.
    enum ProgramCategory: String, JSONSerializable, CaseIterable, Identifiable, Sendable {
        case animation
        case arts
        case auto
        case business
        case comedy
        case cooking
        case documentary
        case drama
        case education
        case family
        case legislative
        case kids
        case lifestyle
        case movies
        case music
        case news
        case outdoor
        case reality
        case religious
        case science
        case shop
        case sports
        case talk
        case travel
        case weather
        
        var id: String { rawValue }
        
        /// The name shown to the user, in the user's language.
        var localizedName: LocalizedStringResource {
            switch self {
                case .animation: LocalizedStringResource("Animation", comment: "Program category: animated programs.")
                case .arts: LocalizedStringResource("Arts & Culture", comment: "Program category: art, theater and culture.")
                case .auto: LocalizedStringResource("Auto", comment: "Program category: cars, motorcycles and motor sports shows.")
                case .business: LocalizedStringResource("Business", comment: "Program category: business, finance and markets.")
                case .comedy: LocalizedStringResource("Comedy", comment: "Program category: comedy and sitcoms.")
                case .cooking: LocalizedStringResource("Cooking", comment: "Program category: cooking and food.")
                case .documentary: LocalizedStringResource("Documentary", comment: "Program category: real people and real events.")
                case .drama: LocalizedStringResource("Drama", comment: "Program category: scripted drama.")
                case .education: LocalizedStringResource("Education", comment: "Program category: educational programs.")
                case .family: LocalizedStringResource("Family", comment: "Program category: suitable for the whole family.")
                case .legislative: LocalizedStringResource("Government", comment: "Program category: government and legislative proceedings.")
                case .kids: LocalizedStringResource("Kids", comment: "Program category: programs for children.")
                case .lifestyle: LocalizedStringResource("Lifestyle", comment: "Program category: health, fitness, fashion, home and garden.")
                case .movies: LocalizedStringResource("Movies", comment: "Program category: feature films.")
                case .music: LocalizedStringResource("Music", comment: "Program category: music and music videos.")
                case .news: LocalizedStringResource("News", comment: "Program category: news and current affairs.")
                case .outdoor: LocalizedStringResource("Outdoor", comment: "Program category: fishing, hunting and outdoor activities.")
                case .reality: LocalizedStringResource("Reality", comment: "Program category: reality and competition shows.")
                case .religious: LocalizedStringResource("Religious", comment: "Program category: religious programs.")
                case .science: LocalizedStringResource("Science & Tech", comment: "Program category: science and technology.")
                case .shop: LocalizedStringResource("Shopping", comment: "Program category: home shopping.")
                case .sports: LocalizedStringResource("Sports", comment: "Program category: live sports and sports talk.")
                case .talk: LocalizedStringResource("Talk", comment: "Program category: talk shows.")
                case .travel: LocalizedStringResource("Travel", comment: "Program category: travel programs.")
                case .weather: LocalizedStringResource("Weather", comment: "Program category: weather.")
            }
        }
        
        /// `localizedName` as a `String`, for sorting and joining.
        var displayName: String {
            String(localized: localizedName)
        }

        /// Every category, A–Z by `displayName` in the user's language.  The order every category list uses.
        static var sortedByName: [ProgramCategory] {
            allCases.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        }
        
        /// `categories` without repeats, in their original order (the first one wins).  Category lists are always stored this way.
        static func unique(_ categories: [ProgramCategory]) -> [ProgramCategory] {
            var seen: Set<ProgramCategory> = []
            return categories.filter { seen.insert($0).inserted }
        }
    }
}
