//
//  StreamQuality+Extension.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 9/4/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import Hellfire

/// Display labels and parsing for `StreamQuality`: the bridge between what providers say and what the badge shows.
extension StreamQuality {
    
    /// Short badge label for the quality tier ("SD", "HD", "4K", "8K").
    ///
    /// Returns `nil` for `.unknown`, so callers can skip the badge entirely
    /// instead of proudly announcing "???" to the viewer.
    var name: String? {
        switch self {
            case .sd:
                return "SD"
            case .fhd:
                return "HD"
            case .uhd4k:
                return "4K"
            case .uhd8k:
                return "8K"
            case .unknown:
                return nil
        }
    }
    
    /// Turns a provider's resolution string (e.g. "1080p", "720i", "2160") into a `StreamQuality` tier.
    ///
    /// Reads the leading digits and buckets them by vertical line count:
    /// under 720 is SD, under 2160 is HD, under 4320 is 4K, and anything bigger is 8K.
    ///
    /// - Note: Only the leading digits count, so "1080p60" is 1080, not a very ambitious 108060.
    ///   "4K" and "8K" are recognized by name, since their digits alone would sell them short.
    /// - Parameter format: The raw resolution string, or `nil` if the provider kept it a secret.
    /// - Returns: The matching tier, or `.unknown` when there's nothing to go on.
    static func convertToStreamQuality(_ format: String?) -> StreamQuality {
        
        guard let format else {
            return .unknown
        }
        
        let normalized = format.trim().uppercased()
        
        // Marketing names first: "4K" has fewer digits than ambition.
        if normalized.hasPrefix("8K") { return .uhd8k }
        if normalized.hasPrefix("4K") { return .uhd4k }
        
        // Only the leading digits count (e.g., "1080p60" -> 1080), so frame rates don't sneak in.
        // Yes, we are still ignoring interlaced vs. progressive scans.
        guard let resolution = Int(normalized.prefix(while: \.isNumber)) else {
            return .unknown
        }
        
        switch resolution {
            case 0..<720:
                return .sd
            case 720..<2160:
                return .fhd
            case 2160..<4320:
                return .uhd4k
            default:
                return .uhd8k
        }
    }
}
