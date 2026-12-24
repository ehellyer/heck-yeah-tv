//
//  EPGProgramQuery.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/24/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import Hellfire

/// Request body for the guide service's `POST /v1/programs/query`.  Asks for every program airing on `guideIds` between `from` and `to`.
///
/// e.g.
/// ```json
/// { "guideIds": ["TopGear.uk"], "from": "2026-12-23T18:00:00Z", "to": "2026-12-24T06:00:00Z" }
/// ```
struct EPGProgramQuery: JSONSerializable, Sendable {
    
    /// Channel guide ids (`Channel.guideId`), e.g. "TopGear.uk".
    let guideIds: [String]
    
    /// Start of the time window, UTC.
    let from: Date
    
    /// End of the time window, UTC.
    let to: Date
    
    /// Plain ISO 8601 ("2026-12-23T18:00:00Z").  Hellfire's default date format writes "+0000" instead of "Z".
    static var coderConfiguration: JSONCoderConfiguration {
        JSONCoderConfiguration(dateStrategy: .iso8601)
    }
}
