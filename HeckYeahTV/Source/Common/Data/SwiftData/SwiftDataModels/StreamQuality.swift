//
//  StreamQuality.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/30/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData
import Hellfire

extension SchemaV1 {
    
    /// A stream's video resolution tier, in buckets broad enough that nobody argues over pixels.
    ///
    /// Providers report resolution in creative ways ("1080p", "1080i", "720", shrug), so
    /// `convertToStreamQuality(_:)` sorts them by vertical line count. The `name` extension
    /// turns a tier into a badge label ("SD", "HD", "4K", "8K").
    enum StreamQuality: JSONSerializable {
        
        /// **Standard Definition**: anything under 720 lines, e.g. 480p.
        /// Fine for the news. Your grandparents' TV called and wants its pixels back.
        case sd
        
        /// **High Definition**: 720 up to (but not including) 2160 lines, so 720p and 1080p both land here.
        /// The everyday workhorse. Badged as "HD" because "FHD" sounds like a sneeze.
        case fhd
        
        /// **Ultra HD 4K**: 2160 up to (but not including) 4320 lines, roughly 3840×2160.
        /// Sharp enough to count the referee's nose hairs, if you have the bandwidth.
        case uhd4k
        
        /// **Ultra HD 8K**: 4320 lines and up, roughly 7680×4320.
        /// Rarely seen in the wild. Assume it will eat your bandwidth and your decoder.
        case uhd8k
        
        /// The provider didn't say, or said something we couldn't parse.
        /// Shows no badge. We'd rather say nothing than guess wrong.
        case unknown
        
    }
}
