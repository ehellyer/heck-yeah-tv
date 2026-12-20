//
//  GuideRowView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// One channel row: the pinned channel cell, then the channel's programs laid out on the timeline.
///
/// The row owns its data.  It loads its channel and asks the program repository for the channel's programs over the
/// timeline's range.  Results are tagged with the request key, and a result whose key no longer matches (the row now
/// shows another channel or range) is ignored.
struct GuideRowView: View {
    
    let channelId: ChannelId
    let metrics: GuideMetrics
    let model: GuideModel
    
    @StateObject private var channelLoader = ChannelRowLoader()
    @State private var loadedPrograms: LoadedPrograms?
    @State private var isFavorite = false
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    
    private let repository: any ChannelProgramRepository = InjectedValues[\.channelProgramRepository]
    
    /// What a program request was for.
    private struct ProgramsKey: Hashable {
        let channelId: ChannelId
        let range: DateInterval
    }
    
    /// Programs, with a receipt saying which request they answer.
    private struct LoadedPrograms {
        let key: ProgramsKey
        let programs: [ProgramSlot]
    }
    
    var body: some View {
        let timeline = model.timeline
        let key = ProgramsKey(channelId: channelId, range: timeline.range)
        let channel = channelLoader.channelResult?.channelId == channelId ? channelLoader.channelResult?.channel : nil
        let isPlaying = swiftDataController.selectedChannel?.id == channelId
        // Ignore results meant for another channel or range.
        let programs = loadedPrograms?.key == key ? loadedPrograms?.programs : nil
        
        ZStack(alignment: .topLeading) {
            programStrip(programs: programs, channel: channel, timeline: timeline)
                .padding(.leading, metrics.channelColumnWidth)
            
            Button {
                model.watch(channel)
            } label: {
                GuideChannelCell(channel: channel, isFavorite: isFavorite, isPlaying: isPlaying, metrics: metrics)
                    .padding(.trailing, metrics.blockInset * 2)
                    .frame(width: metrics.channelColumnWidth, height: metrics.rowHeight)
                    // Opaque, so program blocks scrolling under the pinned column don't show through.
                    .background(isPlaying ? GuideColors.playingRow : GuideColors.surface)
                    .contentShape(Rectangle())
                    // Also covers the gap below the row, where the now line runs on to the next row.  Otherwise the
                    // line shows between the cells once it scrolls under the column.
                    .background(alignment: .top) {
                        GuideColors.surface
                            .frame(height: metrics.rowHeight + metrics.rowGap)
                            .allowsHitTesting(false)
                    }
            }
            .buttonStyle(.plain)
            .contextMenu {
                GuideContextMenu(channel: channel, isFavorite: isFavorite, program: nil, model: model)
            }
            .pinnedToLeadingEdge()
            .zIndex(1)
        }
        .frame(width: metrics.channelColumnWidth + timeline.contentWidth, height: metrics.rowHeight, alignment: .topLeading)
        .background(isPlaying ? GuideColors.playingRow : Color.clear)
        .onAppear {
            channelLoader.load(channelId: channelId)
        }
        .onDisappear {
            channelLoader.cancel()
        }
        .task(id: key) {
            for await programs in repository.programs(for: key.channelId, in: key.range) {
                guard not(Task.isCancelled) else { return }
                loadedPrograms = LoadedPrograms(key: key, programs: programs)
            }
        }
        .task(id: FavoriteKey(channelId: channelId, revision: model.favoritesRevision)) {
            isFavorite = model.isFavorite(channelId)
        }
    }
    
    /// Re-reads the star when the channel or `GuideModel.favoritesRevision` changes.
    private struct FavoriteKey: Hashable {
        let channelId: ChannelId
        let revision: Int
    }
    
    /// The scrolling part of the row: program blocks (or one "No guide information" block) plus the now line.
    @ViewBuilder
    private func programStrip(programs: [ProgramSlot]?, channel: Channel?, timeline: GuideTimeline) -> some View {
        let visible = model.visibleRange
        let nowX = timeline.x(for: model.now)
        // What the hero band shows, if it's on this row.
        let selection = model.heroSelection?.channelId == channelId ? model.heroSelection : nil
        
        ZStack(alignment: .topLeading) {
            if let programs {
                if programs.isEmpty {
                    GuideNoProgramsBlock(width: timeline.contentWidth - metrics.blockInset * 2,
                                         metrics: metrics,
                                         timeline: timeline,
                                         channel: channel,
                                         isFavorite: isFavorite,
                                         isSelected: selection != nil && selection?.program == nil,
                                         model: model)
                    .frame(width: timeline.contentWidth - metrics.blockInset * 2, height: metrics.rowHeight)
                    .offset(x: metrics.blockInset)
                } else {
                    // Only blocks near the screen are drawn (see GuideModel.visibleRange).
                    ForEach(programs.filter { $0.endTime > visible.start && $0.startTime < visible.end }) { program in
                        let startX = timeline.x(for: program.startTime)
                        let width = timeline.x(for: program.endTime) - startX - metrics.blockInset * 2
                        GuideProgramBlock(program: program,
                                          width: width,
                                          metrics: metrics,
                                          timeline: timeline,
                                          now: model.now,
                                          channel: channel,
                                          isFavorite: isFavorite,
                                          isSelected: selection?.program?.id == program.id,
                                          model: model)
                        .frame(width: max(width, 1), height: metrics.rowHeight)
                        .offset(x: startX + metrics.blockInset)
                    }
                }
            }
            
            // Now line.  It extends through the gap below the row so the rows read as one line.
            if nowX >= 0 {
                Rectangle()
                    .fill(GuideColors.nowLine)
                    .frame(width: 2, height: metrics.rowHeight + metrics.rowGap)
                    .offset(x: nowX - 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: timeline.contentWidth, height: metrics.rowHeight, alignment: .topLeading)
    }
}
