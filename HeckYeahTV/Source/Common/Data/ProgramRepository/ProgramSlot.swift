//
//  ProgramSlot.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation

/// A read-only copy of one `ChannelProgram`, safe to pass between actors.
///
/// The program repository fetches on a background `ModelContext`.  `@Model` objects can't leave the context that
/// fetched them, so the repository hands the guide these value snapshots instead.  When a view needs the real model
/// (for example the program details carousel), it looks it up by `id` on the main context.
struct ProgramSlot: Identifiable, Hashable, Sendable {
    let id: ChannelProgramId
    let channelId: ChannelId
    let startTime: Date
    let endTime: Date
    let title: String
    /// Season and episode as the guide data gives it (e.g. "S03E12").
    let episodeNumber: String?
    let episodeTitle: String?
    let synopsis: String?
    
    /// The program's categories, most important first (e.g. `[.movies, .comedy]`).  Empty when unknown.
    let categories: [ProgramCategory]
    
    /// The program's artwork, if the guide data has any.
    let imageURL: URL?
    
    init(id: ChannelProgramId,
         channelId: ChannelId,
         startTime: Date,
         endTime: Date,
         title: String,
         episodeNumber: String? = nil,
         episodeTitle: String? = nil,
         synopsis: String? = nil,
         categories: [ProgramCategory] = [],
         imageURL: URL? = nil) {
        self.id = id
        self.channelId = channelId
        self.startTime = startTime
        self.endTime = endTime
        self.title = title
        self.episodeNumber = episodeNumber
        self.episodeTitle = episodeTitle
        self.synopsis = synopsis
        self.categories = categories
        self.imageURL = imageURL
    }
    
    /// Copies a program.  Call this on the actor that owns the program's context.
    init(program: ChannelProgram) {
        self.init(id: program.id,
                  channelId: program.channelId,
                  startTime: program.startTime,
                  endTime: program.endTime,
                  title: program.title,
                  episodeNumber: program.episodeNumber,
                  episodeTitle: program.episodeTitle,
                  synopsis: program.synopsis,
                  categories: program.categories,
                  imageURL: program.programImageURL)
    }
    
    /// True when the program is on the air at `date`.
    func isAiring(at date: Date) -> Bool {
        return startTime <= date && date < endTime
    }
}
