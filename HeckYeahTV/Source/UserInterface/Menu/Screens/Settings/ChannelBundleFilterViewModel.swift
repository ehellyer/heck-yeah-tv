//
//  ChannelBundleFilterViewModel.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 3/14/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import Observation

/// The filters used to find channels to add to a bundle.
///
/// They only help the user pick channels.  They don't affect the guide and aren't saved: each time the user starts
/// picking channels they get a fresh set, with the country defaulted to the device's region.
@MainActor
@Observable
final class ChannelBundleFilterViewModel {
    
    // MARK: - Properties
    
    /// Limited to 35 characters, which is plenty for a channel name.
    var searchTerm: String = "" {
        didSet {
            if searchTerm.count > 35 {
                searchTerm = String(searchTerm.prefix(35))
            }
        }
    }
    
    /// Required, so a search never returns the whole world's channels at once.
    var selectedCountry: CountryCodeId
    
    /// `nil` for every category.
    var selectedCategory: CategoryId?
    
    // MARK: - Lifecycle
    
    init(defaultCountry: CountryCodeId? = nil) {
        self.selectedCountry = defaultCountry ?? Self.deviceCountry
        self.selectedCategory = nil
    }
    
    // MARK: - Methods
    
    func resetToDefaults() {
        searchTerm = ""
        selectedCategory = nil
        selectedCountry = Self.deviceCountry
    }
    
    /// Returns the trimmed search term, or nil if empty
    var trimmedSearchTerm: String? {
        let trimmed = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
    
    // MARK: - Private API
    
    /// The device's country, or the US when the region isn't a country (for example "world" or "Latin America").
    private static var deviceCountry: CountryCodeId {
        if let region = Locale.current.region, region.isISORegion, region.subRegions.isEmpty {
            return region.identifier
        }
        return "US"
    }
}
