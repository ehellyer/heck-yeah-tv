//
//  ChannelProviderType.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/25/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import Hellfire

extension SchemaV1 {
    
    /// The kind of source a `ChannelProvider` represents.
    ///
    /// Each case has a matching 1:1 detail model on `ChannelProvider` that holds the type specific attributes.
    /// New kind of provider (say, another brand of tuner)?  Add a case here and a detail model to match.
    enum ChannelProviderType: String, JSONSerializable {
        
        /// Channels streamed from an internet source.  Detail model: `IPTVSource`.
        case iptv
        
        /// Channels from a network attached HDHomeRun tuner.  Detail model: `HomeRunDevice`.
        case hdHomeRun
        
        /// True when the provider's full channel lineup is synchronized into every associated `ChannelBundle`.
        ///
        /// Tuners have their own channel on/off switches, and people want the whole lineup, so it all goes in.
        /// IPTV offers thousands of channels from all over the world, so those are hand picked per bundle.
        /// Nobody wants 10,000 surprise channels.
        var syncsFullLineup: Bool {
            switch self {
                case .iptv: return false
                case .hdHomeRun: return true
            }
        }
    }
}
