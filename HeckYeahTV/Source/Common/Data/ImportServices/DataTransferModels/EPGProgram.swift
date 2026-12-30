//
//  EPGProgram.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/24/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import Hellfire

/// One scheduled showing on a channel, as returned by the guide service's `POST /v1/programs/query` (`[EPGProgram]`).
///
/// Mirrors the service's `ChannelProgram` record, and maps to the SwiftData `ChannelProgram` via `channelProgram(channelId:)`.
/// Programs are matched to channels by `guideId` (`Channel.guideId`), not by `Channel.id`.
struct EPGProgram: JSONSerializable, Equatable, Sendable {
    
    /// Service id: hash of `guideId` and `startTime`.  Not used as the app's `ChannelProgram.id` (see `channelProgram(channelId:)`).
    let id: String
    
    /// Guide id of the channel the program airs on, e.g. "TopGear.uk".  Matches `Channel.guideId`.
    let guideId: String
    
    /// Start time, UTC.
    let startTime: Date
    
    /// End time, UTC.
    let endTime: Date
    
    /// True for a first-run showing.
    let isNew: Bool
    
    /// Series or movie title.
    let title: String
    
    /// Episode code as the source formats it, e.g. "S03E12".
    let episodeNumber: String?
    
    /// Episode title, for episodic programs.
    let episodeTitle: String?
    
    /// Description of the program.
    let synopsis: String?
    
    /// First air date (midnight UTC), if known.
    let originalAirDate: Date?
    
    /// Program artwork URL as sent by the service.  Kept as a string so one bad URL doesn't fail the whole response.
    let programImageURL: String?
    
    /// Recording rule, if the source provides one.
    let recordingRule: Int?
    
    /// Program categories as `ProgramCategory` raw values, e.g. ["movies", "drama"].  The service maps them; zero, one or many.
    /// Optional so a response without it (an older service) still decodes.
    let categories: [String]?
    
    /// Service hash of everything except the time slot.  Changes when the program's details change.
    let contentHash: String?
}
