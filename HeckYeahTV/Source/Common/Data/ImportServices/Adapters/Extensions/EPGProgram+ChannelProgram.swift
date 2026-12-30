//
//  EPGProgram+ChannelProgram.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/24/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation

extension EPGProgram {
    
    /// This program as a SwiftData `ChannelProgram` for the channel `channelId`.
    ///
    /// The guide looks programs up by `Channel.id`, so the id is rebuilt from `channelId` and `startTime`, the same way
    /// `HomeRunImporter` builds it.  One guide id can match more than one channel, and each gets its own row.
    ///
    /// - Parameter channelId: `Channel.id` of a channel whose `guideId` matches this program's `guideId`.
    func channelProgram(channelId: ChannelId) -> ChannelProgram {
        ChannelProgram(id: String.stableHashHex(channelId, startTime.ISO8601Format()),
                       channelId: channelId,
                       startTime: startTime,
                       endTime: endTime,
                       isNew: isNew,
                       title: title,
                       episodeNumber: episodeNumber,
                       episodeTitle: episodeTitle,
                       synopsis: synopsis,
                       originalAirDate: originalAirDate,
                       programImageURL: programImageURL.flatMap { URL(string: $0) },
                       recordingRule: recordingRule,
                       categories: ProgramCategoryMapper.fromGuideService(categories))
    }
}
